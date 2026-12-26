package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"regexp"
	"strings"
	"sync"
	"time"
)

// rsiClient 访问车机本机 ICAS3 RSI HTTP 服务（IPv6 本机/服务注册表）。
type rsiClient struct {
	http     *http.Client
	rsiSend  string
	registry string
	mu       sync.Mutex
	cache    map[string]string
}

func newRSIClient(rsiSend, registry string) *rsiClient {
	if registry == "" {
		registry = "http://[::1]:80"
	}
	return &rsiClient{
		http: &http.Client{
			Timeout:   4 * time.Second,
			Transport: &http.Transport{Proxy: nil},
		},
		rsiSend:  rsiSend,
		registry: strings.TrimRight(registry, "/"),
		cache:    map[string]string{},
	}
}

func (r *rsiClient) get(ctx context.Context, u string) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Accept", "application/json")
	resp, err := r.http.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil, fmt.Errorf("GET %s => HTTP %d %s", u, resp.StatusCode, trimStr(string(b), 100))
	}
	return b, nil
}

type httpResult struct {
	code int
	body []byte
	loc  string
}

func (r *rsiClient) do(ctx context.Context, method, u string, body []byte) (httpResult, error) {
	var rd io.Reader
	if body != nil {
		rd = bytes.NewReader(body)
	}
	req, err := http.NewRequestWithContext(ctx, method, u, rd)
	if err != nil {
		return httpResult{}, err
	}
	req.Header.Set("Accept", "application/json")
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	resp, err := r.http.Do(req)
	if err != nil {
		return httpResult{}, err
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	return httpResult{code: resp.StatusCode, body: b, loc: resp.Header.Get("Location")}, nil
}

var urlPat = regexp.MustCompile(`https?://\[[^\]]+\]:[0-9]+[^"\s,}\]]*`)

// baseFor 返回某 RSI 服务基址；静态已知服务优先，其余查 80 端口服务注册表。
func (r *rsiClient) baseFor(ctx context.Context, names ...string) (string, error) {
	r.mu.Lock()
	for _, n := range names {
		if b, ok := r.cache[strings.ToLower(n)]; ok {
			r.mu.Unlock()
			return b, nil
		}
	}
	r.mu.Unlock()

	var lastErr error
	for _, name := range names {
		key := strings.ToLower(name)
		if key == "smartphoneintegration" {
			if b, err := r.verifyBase(ctx, "http://[::1]:49533/smartphoneintegration/"); err == nil {
				r.remember(names, b)
				return b, nil
			}
		}
		if key == "audiomanagement" {
			for _, b0 := range []string{"http://[::1]:49252/audiomanagement/", "http://[::1]:49253/audiomanagement/"} {
				if b, err := r.verifyBase(ctx, b0); err == nil {
					r.remember(names, b)
					return b, nil
				}
			}
		}
		// 1) ?name= 查询
		if b, err := r.lookupRegistry(ctx, r.registry+"/?name="+url.QueryEscape(name), name); err == nil {
			r.remember(names, b)
			return b, nil
		} else {
			lastErr = err
		}
		// 2) 全量列表查询
		if b, err := r.lookupRegistry(ctx, r.registry+"/", name); err == nil {
			r.remember(names, b)
			return b, nil
		} else {
			lastErr = err
		}
	}
	if lastErr == nil {
		lastErr = errors.New("service not found")
	}
	return "", fmt.Errorf("rsi service %s: %v", strings.Join(names, "/"), lastErr)
}

func (r *rsiClient) remember(names []string, base string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	for _, n := range names {
		r.cache[strings.ToLower(n)] = base
	}
}

func (r *rsiClient) verifyBase(ctx context.Context, b string) (string, error) {
	resp, err := r.http.Get(b)
	if err != nil {
		return "", err
	}
	io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))
	resp.Body.Close()
	if resp.StatusCode >= 200 && resp.StatusCode < 500 {
		return b, nil
	}
	return "", fmt.Errorf("base %s HTTP %d", b, resp.StatusCode)
}

func (r *rsiClient) lookupRegistry(ctx context.Context, regURL, want string) (string, error) {
	b, err := r.get(ctx, regURL)
	if err != nil {
		return "", err
	}
	var doc struct {
		Data []struct {
			Name string `json:"name"`
			URI  string `json:"uri"`
		} `json:"data"`
	}
	if json.Unmarshal(b, &doc) == nil {
		for _, it := range doc.Data {
			if strings.EqualFold(it.Name, want) && strings.HasPrefix(it.URI, "http") {
				u := it.URI
				if !strings.HasSuffix(u, "/") {
					u += "/"
				}
				return u, nil
			}
		}
	}
	// 兜底：正则找 URI（某些固件返回结构不同）
	if m := urlPat.FindString(string(b)); m != "" {
		if !strings.HasSuffix(m, "/") {
			m += "/"
		}
		return m, nil
	}
	return "", fmt.Errorf("registry miss %s", want)
}

func (r *rsiClient) elementURL(ctx context.Context, uri string) (string, error) {
	if strings.HasPrefix(uri, "http") {
		return uri, nil
	}
	if !strings.HasPrefix(uri, "/") || strings.Contains(uri, "..") {
		return "", fmt.Errorf("bad ref %q", uri)
	}
	u := strings.TrimPrefix(uri, "/")
	i := strings.Index(u, "/")
	if i <= 0 {
		return "", fmt.Errorf("bad ref %q", uri)
	}
	svc, rest := u[:i], u[i+1:]
	base, err := r.baseFor(ctx, svc)
	if err != nil {
		return "", err
	}
	if strings.HasSuffix(base, "/"+svc+"/") && strings.HasPrefix(rest, svc+"/") {
		rest = strings.TrimPrefix(rest, svc+"/")
	}
	return base + rest, nil
}

func (r *rsiClient) writeElement(ctx context.Context, uri string, body any) error {
	u, err := r.elementURL(ctx, uri)
	if err != nil {
		return err
	}
	return r.writeURL(ctx, u, body)
}

func (r *rsiClient) writeElementOnBase(ctx context.Context, base, uri string, body any) error {
	u := uri
	if strings.HasPrefix(u, "http") {
		return r.writeURL(ctx, u, body)
	}
	u = strings.TrimPrefix(u, "/")
	svc := strings.TrimRight(base[strings.LastIndex(strings.TrimRight(base, "/"), "/")+1:], "/")
	if svc != "" && strings.HasPrefix(u, svc+"/") {
		u = strings.TrimPrefix(u, svc+"/")
	}
	return r.writeURL(ctx, base+u, body)
}

func (r *rsiClient) writeURL(ctx context.Context, u string, body any) error {
	b, err := json.Marshal(body)
	if err != nil {
		return err
	}
	res, err := r.do(ctx, http.MethodPost, u, b)
	if err != nil {
		return err
	}
	if res.code == 405 || res.code == 501 {
		res, err = r.do(ctx, http.MethodPut, u, b)
		if err != nil {
			return err
		}
	}
	if res.code >= 200 && res.code < 300 {
		return nil
	}
	return fmt.Errorf("HTTP %d %s", res.code, trimStr(string(res.body), 120))
}

func (r *rsiClient) getMap(ctx context.Context, u string) (map[string]any, error) {
	b, err := r.get(ctx, u)
	if err != nil {
		return nil, err
	}
	var v any
	if err := json.Unmarshal(b, &v); err != nil {
		return nil, err
	}
	return firstMap(v), nil
}

// asMaps 兼容直接数组和 {"data":[...]}。
func asMaps(v any) []map[string]any {
	var out []map[string]any
	switch x := v.(type) {
	case []any:
		for _, it := range x {
			if m, ok := it.(map[string]any); ok {
				out = append(out, m)
			}
		}
	case map[string]any:
		if d, ok := x["data"]; ok {
			return append(out, asMaps(d)...)
		}
		if _, ok := x["id"]; ok {
			out = append(out, x)
		}
	}
	return out
}

func firstMap(v any) map[string]any {
	l := asMaps(v)
	if len(l) == 0 {
		return nil
	}
	return l[0]
}

func (r *rsiClient) getMaps(ctx context.Context, u string) ([]map[string]any, error) {
	b, err := r.get(ctx, u)
	if err != nil {
		return nil, err
	}
	var v any
	if err := json.Unmarshal(b, &v); err != nil {
		return nil, err
	}
	return asMaps(v), nil
}

func refURI(ref any) string {
	switch x := ref.(type) {
	case string:
		return x
	case map[string]any:
		if s, ok := x["uri"].(string); ok {
			return s
		}
	}
	return ""
}

func jstr(v any) string {
	switch x := v.(type) {
	case nil:
		return ""
	case string:
		return x
	case bool:
		if x {
			return "true"
		}
		return "false"
	case float64:
		if x == math.Trunc(x) {
			return fmt.Sprintf("%.0f", x)
		}
		return fmt.Sprintf("%g", x)
	default:
		return fmt.Sprint(x)
	}
}

func jnum(v any) (float64, bool) {
	switch x := v.(type) {
	case float64:
		return x, true
	case int:
		return float64(x), true
	case string:
		var f float64
		if _, err := fmt.Sscanf(strings.TrimSpace(x), "%f", &f); err == nil {
			return f, true
		}
	}
	return 0, false
}

func byURI(cols map[string]map[string]any, uri string) map[string]any {
	if uri == "" {
		return nil
	}
	id := strings.TrimRight(uri, "/")
	if i := strings.LastIndex(id, "/"); i >= 0 {
		id = id[i+1:]
	}
	if m, ok := cols[id]; ok {
		return m
	}
	for _, m := range cols {
		if jstr(m["uri"]) == uri || jstr(m["id"]) == uri {
			return m
		}
	}
	return nil
}

func (r *rsiClient) collection(ctx context.Context, base, res string) map[string]map[string]any {
	out := map[string]map[string]any{}
	rows, err := r.getMaps(ctx, base+res+"/")
	if err != nil {
		return out
	}
	for _, m := range rows {
		id := jstr(m["id"])
		if id != "" {
			out[id] = m
		}
	}
	return out
}

func coerceVal(old any, newVal string) any {
	low := strings.ToLower(newVal)
	bval := low == "true" || low == "on" || low == "1"
	if _, ok := old.(bool); ok {
		return bval
	}
	if _, ok := old.(float64); ok {
		if f, err := parseFloat(newVal); err == nil {
			return f
		}
		return newVal
	}
	if s, ok := old.(string); ok {
		ls := strings.ToLower(s)
		if ls == "true" || ls == "false" {
			return bval
		}
		if ls == "on" || ls == "off" {
			if low == "toggle" {
				if ls == "on" {
					return "off"
				}
				return "on"
			}
			if bval {
				return "on"
			}
			return "off"
		}
	}
	return newVal
}

func parseFloat(s string) (float64, error) {
	var f float64
	_, err := fmt.Sscanf(strings.TrimSpace(s), "%f", &f)
	return f, err
}

func numJSON(v float64) any {
	if v == math.Trunc(v) {
		return int64(v)
	}
	return v
}

// ---------------- HVAC ----------------

var hvacGeneralFields = map[string]string{
	"ac":                  "aC",
	"sync":                "sync",
	"recirc":              "airCirculationManual",
	"recircAuto":          "airCirculationAutomatic",
	"frontWindowHeater":   "frontWindowHeater",
	"rearWindowHeater":    "rearWindowHeater",
	"maxDefrost":          "maxDefrost",
	"steeringWheelHeater": "steeringWheelHeaterCustomerActivation",
	"airCleaning":         "airCleaningState",
	"ecoAuto":             "ecoModeAutomatic",
}

func (r *rsiClient) hvacSet(ctx context.Context, field, value string) error {
	base, err := r.baseFor(ctx, "hvac")
	if err != nil {
		return err
	}
	// 座椅（主/副驾 加热/通风 开关或档位）
	if strings.HasPrefix(field, "seat") {
		which := ""
		if strings.HasPrefix(field, "seatLeft") {
			which = "left"
		} else if strings.HasPrefix(field, "seatRight") {
			which = "right"
		}
		if which == "" {
			return fmt.Errorf("bad seat field %s", field)
		}
		heating := strings.Contains(field, "Heating")
		level := strings.HasSuffix(field, "Level")
		seats := r.collection(ctx, base, "seats")
		sw := r.collection(ctx, base, "switchControls")
		vc := r.collection(ctx, base, "valueControls")
		var seat map[string]any
		for _, s := range seats {
			nm := strings.ToLower(jstr(s["name"]))
			if (which == "left" && strings.Contains(nm, "frontrowleftside")) ||
				(which == "right" && strings.Contains(nm, "frontrowrightside")) {
				seat = s
				break
			}
		}
		if seat == nil {
			return errors.New("seat not found")
		}
		key := "seatHeatingState"
		if heating && level {
			key = "seatHeatingLevel"
		} else if !heating && level {
			key = "seatVentilationLevel"
		} else if !heating {
			key = "seatVentilationState"
		}
		uri := refURI(seat[key])
		if uri == "" {
			return errors.New("seat field not found")
		}
		if level {
			v, err := parseFloat(value)
			if err != nil {
				return err
			}
			el := byURI(vc, uri)
			if el != nil {
				if mn, ok := jnum(el["minValue"]); ok && v < mn {
					v = mn
				}
				if mx, ok := jnum(el["maxValue"]); ok && v > mx {
					v = mx
				}
			}
			return r.writeElement(ctx, uri, map[string]any{"currentValue": numJSON(v)})
		}
		el := byURI(sw, uri)
		if el == nil {
			return errors.New("seat switch not found")
		}
		nv := coerceVal(el["switchValue"], value)
		return r.writeElement(ctx, uri, map[string]any{"switchValue": nv})
	}
	// 主驾分区温度
	if field == "zone.temperature" {
		zones := r.collection(ctx, base, "zones")
		vc := r.collection(ctx, base, "valueControls")
		var zone map[string]any
		for _, z := range zones {
			if jstr(z["name"]) == "frontRowLeftSide" {
				zone = z
				break
			}
		}
		if zone == nil {
			return errors.New("front zone not found")
		}
		uri := refURI(zone["temperature"])
		if uri == "" {
			return errors.New("temperature ref not found")
		}
		v, err := parseFloat(value)
		if err != nil {
			return err
		}
		el := byURI(vc, uri)
		if el != nil {
			if mn, ok := jnum(el["minValue"]); ok && v < mn {
				v = mn
			}
			if mx, ok := jnum(el["maxValue"]); ok && v > mx {
				v = mx
			}
		}
		return r.writeElement(ctx, uri, map[string]any{"currentValue": numJSON(v)})
	}
	gsKey, ok := hvacGeneralFields[field]
	if !ok {
		return fmt.Errorf("unknown hvac field %s", field)
	}
	gsRows, err := r.getMaps(ctx, base+"generalSettings/")
	if err != nil {
		return err
	}
	if len(gsRows) == 0 {
		return errors.New("hvac generalSettings empty")
	}
	gs := gsRows[0]
	uri := refURI(gs[gsKey])
	if uri == "" {
		return fmt.Errorf("hvac field %s not found", field)
	}
	sw := r.collection(ctx, base, "switchControls")
	vc := r.collection(ctx, base, "valueControls")
	el := byURI(sw, uri)
	if el == nil {
		el = byURI(vc, uri)
	}
	if el == nil {
		return fmt.Errorf("hvac element %s not found", field)
	}
	if old, has := el["switchValue"]; has {
		nv := coerceVal(old, value)
		if value == "toggle" {
			cur := strings.ToLower(jstr(old))
			if cur == "on" || cur == "true" {
				nv = coerceVal(old, "off")
			} else {
				nv = coerceVal(old, "on")
			}
		}
		return r.writeElement(ctx, uri, map[string]any{"switchValue": nv})
	}
	if _, has := el["currentValue"]; has {
		v, err := parseFloat(value)
		if err != nil {
			return err
		}
		if mn, ok := jnum(el["minValue"]); ok && v < mn {
			v = mn
		}
		if mx, ok := jnum(el["maxValue"]); ok && v > mx {
			v = mx
		}
		return r.writeElement(ctx, uri, map[string]any{"currentValue": numJSON(v)})
	}
	return fmt.Errorf("hvac element %s has no writable value", field)
}

// ---------------- 遮阳帘 / 天窗帘 ----------------

func (r *rsiClient) sunblind(ctx context.Context, mode string) (string, error) {
	switch mode {
	case "open", "close", "half":
	default:
		return "", fmt.Errorf("bad sunblind mode %s", mode)
	}
	if mode != "half" {
		action := "car_sunblind_open"
		if mode == "close" {
			action = "car_sunblind_close"
		}
		bin := r.rsiSend
		if _, err := os.Stat(bin); err != nil {
			if p, e := exec.LookPath("rsi-send"); e == nil {
				bin = p
			} else {
				bin = ""
			}
		}
		if bin != "" {
			cctx, cancel := context.WithTimeout(ctx, 3*time.Second)
			defer cancel()
			_, err := exec.CommandContext(cctx, bin, "/window/sunblinds", action).CombinedOutput()
			if err == nil {
				return fmt.Sprintf("rsi-send %s", action), nil
			}
		}
	}
	// 走 window/motionControls targetValue：打开 100、关闭 0、一半 50
	base, err := r.baseFor(ctx, "window")
	if err != nil {
		return "", err
	}
	mc := r.collection(ctx, base, "motionControls")
	var roofIDs = map[string]bool{}
	if sb := r.collection(ctx, base, "sunblinds"); len(sb) > 0 {
		for _, sbItem := range sb {
			ref := refURI(sbItem["roofBlindSlide"])
			if ref != "" {
				if i := strings.LastIndex(ref, "/"); i >= 0 {
					roofIDs[ref[i+1:]] = true
				}
			}
		}
	}
	var chosen map[string]any
	var chosenID string
	for id, c := range mc {
		nm := strings.ToLower(jstr(c["name"]) + " " + id)
		if roofIDs[id] || strings.Contains(nm, "blind") || strings.Contains(nm, "roof") || strings.Contains(nm, "sun") || strings.Contains(nm, "shade") {
			chosen = c
			chosenID = id
			break
		}
	}
	if chosen == nil {
		return "", errors.New("roof sunblind control not found")
	}
	target := 100.0
	if mode == "close" {
		target = 0
	} else if mode == "half" {
		target = 50
	}
	uri := "/window/motionControls/" + chosenID
	if err := r.writeElement(ctx, uri, map[string]any{"targetValue": numJSON(target)}); err != nil {
		return "", err
	}
	return fmt.Sprintf("window motionControls %s target=%v", chosenID, target), nil
}

// ---------------- 媒体按键 ----------------

func (r *rsiClient) mediaKey(ctx context.Context, key string) (string, error) {
	keyID := map[string]string{
		"prev": "skipPrevious", "previous": "skipPrevious",
		"next": "skipNext", "playpause": "playPause", "toggle": "playPause",
		"play": "play", "pause": "pause",
	}[key]
	if keyID == "" {
		return "", fmt.Errorf("bad media key %s", key)
	}
	base, err := r.baseFor(ctx, "smartphoneintegration")
	if err != nil {
		return "", err
	}
	rows, _ := r.getMaps(ctx, base+"keyEvents/")
	eid := ""
	for _, m := range rows {
		if jstr(m["keyId"]) == keyID {
			eid = jstr(m["id"])
			break
		}
	}
	press := map[string]any{"state": "pressed"}
	if eid != "" {
		u := base + "keyEvents/" + url.PathEscape(eid)
		res, err := r.do(ctx, http.MethodPost, u, mustJSON(press))
		if err != nil {
			return "", err
		}
		if res.code < 200 || res.code >= 300 {
			return "", fmt.Errorf("key pressed HTTP %d %s", res.code, trimStr(string(res.body), 80))
		}
		select {
		case <-ctx.Done():
			return "", ctx.Err()
		case <-time.After(120 * time.Millisecond):
		}
		res, err = r.do(ctx, http.MethodPost, u, mustJSON(map[string]any{"state": "released"}))
		if err != nil {
			return "", err
		}
		if res.code < 200 || res.code >= 300 {
			return "", fmt.Errorf("key released HTTP %d", res.code)
		}
		return "media " + keyID, nil
	}
	body := map[string]any{"keyId": keyID, "state": "pressed"}
	res, err := r.do(ctx, http.MethodPost, base+"keyEvents/", mustJSON(body))
	if err != nil {
		return "", err
	}
	if res.code < 200 || res.code >= 300 {
		return "", fmt.Errorf("key create HTTP %d %s", res.code, trimStr(string(res.body), 80))
	}
	if res.loc != "" {
		ref, _ := url.Parse(base + "keyEvents/")
		uRef, err := url.Parse(res.loc)
		if err == nil {
			rel := ref.ResolveReference(uRef).String()
			time.Sleep(120 * time.Millisecond)
			res2, err := r.do(ctx, http.MethodPost, rel, mustJSON(map[string]any{"state": "released"}))
			if err == nil && res2.code >= 200 && res2.code < 300 {
				return "media " + keyID, nil
			}
		}
	}
	return "media " + keyID + " (pressed only)", nil
}

// ---------------- 音量 / 静音 ----------------

func (r *rsiClient) audioVolume(ctx context.Context) (string, map[string]any, error) {
	var lastErr error
	var bases []string
	bases = append(bases, "http://[::1]:49252/audiomanagement/", "http://[::1]:49253/audiomanagement/")
	if b, err := r.baseFor(ctx, "audiomanagement"); err == nil {
		bases = append(bases, b)
	}
	for _, b := range bases {
		rows, err := r.getMaps(ctx, b+"volumesettings/")
		if err != nil {
			lastErr = err
			continue
		}
		for _, m := range rows {
			if jstr(m["name"]) == "VolumeEntertainment" {
				return b, m, nil
			}
		}
		lastErr = errors.New("VolumeEntertainment not found")
	}
	if lastErr == nil {
		lastErr = errors.New("audio unavailable")
	}
	return "", nil, lastErr
}

func (r *rsiClient) audioAdjust(ctx context.Context, delta float64) (string, error) {
	base, vol, err := r.audioVolume(ctx)
	if err != nil {
		return "", err
	}
	cur, ok := jnum(vol["value"])
	if !ok {
		return "", errors.New("volume unknown")
	}
	mn, hasMin := jnum(vol["valueMin"])
	mx, hasMax := jnum(vol["valueMax"])
	target := cur + delta
	if hasMin && target < mn {
		target = mn
	}
	if hasMax && target > mx {
		target = mx
	}
	uri := refURI(vol["uri"])
	if uri == "" {
		uri = "/audiomanagement/volumesettings/" + jstr(vol["id"])
	}
	if err := r.writeElementOnBase(ctx, base, uri, map[string]any{"value": numJSON(target)}); err != nil {
		return "", err
	}
	return fmt.Sprintf("volume=%s (from %s)", jstr(numJSON(target)), jstr(numJSON(cur))), nil
}

func (r *rsiClient) audioMute(ctx context.Context, mute bool) (string, error) {
	base, _, err := r.audioVolume(ctx)
	if err != nil {
		return "", err
	}
	rows, err := r.getMaps(ctx, base+"connections/")
	if err == nil {
		for _, c := range rows {
			if jstr(c["name"]) == "FCT_AMP_USER_MUTE" {
				uri := refURI(c["uri"])
				if uri == "" {
					uri = "/audiomanagement/connections/" + jstr(c["id"])
				}
				st := "stopped"
				if mute {
					st = "started"
				}
				if err := r.writeElementOnBase(ctx, base, uri, map[string]any{"status": st}); err != nil {
					return "", err
				}
				return "mute=" + st, nil
			}
		}
	}
	if !mute {
		return "", errors.New("unmute connection not found")
	}
	body := map[string]any{
		"name": "muteButtonId_tbd", "domain": "hmi", "buttonstate": "pressed",
		"time": time.Now().Format("2006-01-02T15:04:05"), "type": "mute", "value": 1,
	}
	res, err := r.do(ctx, http.MethodPost, base+"controls/", mustJSON(body))
	if err != nil {
		return "", err
	}
	if res.code >= 200 && res.code < 300 {
		if res.loc != "" {
			if loc, err := resolveLoc(base, res.loc); err == nil {
				_, _ = r.do(ctx, http.MethodDelete, loc, nil)
			}
		}
		return "mute control", nil
	}
	return "", fmt.Errorf("mute HTTP %d %s", res.code, trimStr(string(res.body), 80))
}

func resolveLoc(base, loc string) (string, error) {
	rb, err := url.Parse(base)
	if err != nil {
		return "", err
	}
	lb, err := url.Parse(loc)
	if err != nil {
		return "", err
	}
	return rb.ResolveReference(lb).String(), nil
}

// ---------------- 氛围灯 ----------------

func (r *rsiClient) ambientOnOff(ctx context.Context, on bool) (string, error) {
	type cand struct {
		base   string
		svcRel string
	}
	cands := []cand{}
	for _, svc := range []string{"AmbientLight", "lighting"} {
		base, err := r.baseFor(ctx, svc)
		if err != nil {
			continue
		}
		rels := []string{"generalSettings/"}
		if svc == "lighting" {
			rels = []string{"AmbientLight/generalSettings/", "generalSettings/"}
		}
		for _, rel := range rels {
			cands = append(cands, cand{base: base, svcRel: rel})
		}
	}
	var lastErr error
	for _, c := range cands {
		rows, err := r.getMaps(ctx, c.base+c.svcRel)
		if err != nil || len(rows) == 0 {
			lastErr = err
			continue
		}
		gs := rows[0]
		uri := refURI(gs["functionalAmbientLightingState"])
		if uri == "" {
			lastErr = errors.New("functionalAmbientLightingState not found")
			continue
		}
		eu, err := r.elementURL(ctx, uri)
		if err != nil {
			lastErr = err
			continue
		}
		var old any
		if oldBody, err := r.get(ctx, eu); err == nil {
			var v any
			if json.Unmarshal(oldBody, &v) == nil {
				if m := firstMap(v); m != nil {
					old = m["switchValue"]
				}
			}
		}
		nv := coerceVal(old, "off")
		if on {
			nv = coerceVal(old, "on")
		}
		if err := r.writeElement(ctx, uri, map[string]any{"switchValue": nv}); err != nil {
			lastErr = err
			continue
		}
		return fmt.Sprintf("ambient=%v", nv), nil
	}
	if lastErr == nil {
		lastErr = errors.New("ambient unavailable")
	}
	return "", lastErr
}

func mustJSON(v any) []byte {
	b, _ := json.Marshal(v)
	return b
}

func trimStr(s string, n int) string {
	s = strings.ReplaceAll(strings.ReplaceAll(s, "\n", " "), "\r", " ")
	if len(s) <= n {
		return s
	}
	return s[:n]
}
