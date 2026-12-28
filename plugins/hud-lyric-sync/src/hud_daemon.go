package main

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"io"
	"math"
	"net/http"
	"os"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const (
	W, H             = 1120, 780
	lineH            = 54
	maxRects         = 4096
	lyricTTL         = 2500 * time.Millisecond
	pollLostMs       = 1500
	lightTTL         = 4000 * time.Millisecond
	tick             = 50 * time.Millisecond
	staticLyricSec   = 15.0
	pollInterval     = 30 * time.Millisecond
	regionX, regionW = 142, 886
	defaultPlayback  = "http://[::1]:49533/smartphoneintegration/playbackItems/"
	defaultSessions  = "http://[::1]:49533/smartphoneintegration/smartphoneIntegrationSessions/"
)

var (
	framePath   = env("HUD_FRAME", "/dev/shm/hud_rect.bin")
	bitmapPath  = env("HUD_BITMAP_FRAME", "/dev/shm/hud_frame.bin")
	bitmapSS    = clampInt(envInt("HUD_SS", 3), 1, 4)
	useBitmap   = env("HUD_BITMAP", "1") == "1"
	glyphPath   = env("HUD_GLYPH", "")
	httpPort    = envInt("HUD_HTTP_PORT", 8100)
	playbackURL = env("HUD_PLAYBACK_URL", defaultPlayback)
	sessionsURL = env("HUD_SESSIONS_URL", defaultSessions)
	disablePoll = env("HUD_DISABLE_PLAYBACK", "0") == "1"
	navLogPath  = env("HUD_NAV_LOG", "/tmp/hud_nav.log")
	prefPath    = env("HUD_PREF", "/data/local/hud/hud_pref.json")
	// 矩形通道坐标是 1120x780 的 top-down 坐标（y=0 在最上）。.so 内部会翻转抵消硬件镜像。
	// 次行（下一句）默认不画：远景带小、灰字发糊，主行独占整行更清楚；HUD_NEXT=1 恢复双行。
	showNext     = env("HUD_NEXT", "0") == "1"
	lyricMainY   = envInt("HUD_LYRIC_MAIN_Y", 375)
	lyricBoxH    = envInt("HUD_LYRIC_BOX_H", 40)
	lyricNextH   = envInt("HUD_LYRIC_NEXT_H", 30)
	lyricNextY   = envInt("HUD_LYRIC_NEXT_Y", 139)
	lightX       = envInt("HUD_LIGHT_X", 165)
	lightY       = envInt("HUD_LIGHT_Y", -1) // -1=自动对齐歌词墨迹中线
	lightSize    = envInt("HUD_LIGHT_SIZE", 68)
	lightStretch = envInt("HUD_LIGHT_STRETCH", 100)
	lightStyle   = envStr("HUD_LIGHT_STYLE", "ring")
	lightTest    = envInt("HUD_LIGHT_TEST", 0)
	noClearBand  = envInt("HUD_NO_CLEARBAND", 1) // 近区纵向压扁补偿百分比，100=不补
	// Bitmap mode capsule position in logical (pre-flip) 1120x780 coords.
	// Default: logical center (935,274) -> final surface center (935,506),
	// i.e. middle visible band right side, above the near-field speed/limit strip.
	bLightCX = envInt("HUD_BLIGHT_CX", 935)
	bLightCY = envInt("HUD_BLIGHT_CY", 274)
	bLightW  = envInt("HUD_BLIGHT_W", 150)
	bLightH  = envInt("HUD_BLIGHT_H", 56)
)

func env(k, d string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return d
}
func clampInt(v, lo, hi int) int {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

func envStr(k, d string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return d
}

func envInt(k string, d int) int {
	if v := os.Getenv(k); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			return n
		}
	}
	return d
}

// ---------------- glyph atlas ----------------
type glyph struct {
	adv       int
	left, top int
	rects     [][4]int
}

var glyphs map[rune]glyph
var fallback rune = ' '

func loadAtlas(path string) error {
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	if len(data) < 8 || string(data[:4]) != "GLY1" {
		return fmt.Errorf("bad glyph magic")
	}
	n := int(binary.LittleEndian.Uint32(data[4:8]))
	p := 8
	glyphs = make(map[rune]glyph, n)
	for i := 0; i < n; i++ {
		if p+14 > len(data) {
			break
		}
		cp := rune(binary.LittleEndian.Uint32(data[p : p+4]))
		adv := int(int16(binary.LittleEndian.Uint16(data[p+4 : p+6])))
		nr := int(binary.LittleEndian.Uint16(data[p+6 : p+8]))
		p += 10 // cp+adv+nr+pad
		left := int(int16(binary.LittleEndian.Uint16(data[p : p+2])))
		top := int(int16(binary.LittleEndian.Uint16(data[p+2 : p+4])))
		p += 4
		g := glyph{adv: adv, left: left, top: top}
		for j := 0; j < nr; j++ {
			if p+8 > len(data) {
				break
			}
			x := int(int16(binary.LittleEndian.Uint16(data[p : p+2])))
			y := int(int16(binary.LittleEndian.Uint16(data[p+2 : p+4])))
			w := int(int16(binary.LittleEndian.Uint16(data[p+4 : p+6])))
			h := int(int16(binary.LittleEndian.Uint16(data[p+6 : p+8])))
			p += 8
			if w > 0 && h > 0 {
				g.rects = append(g.rects, [4]int{x, y, w, h})
			}
		}
		glyphs[cp] = g
	}
	if _, ok := glyphs['?']; ok {
		fallback = '?'
	} else if _, ok := glyphs[' ']; ok {
		fallback = ' '
	}
	return nil
}

func getGlyph(r rune) glyph {
	if g, ok := glyphs[r]; ok {
		return g
	}
	if g, ok := glyphs[fallback]; ok {
		return g
	}
	return glyph{adv: 12, top: 12}
}

type rect struct {
	x, y, w, h int
	r, g, b, a uint8
}

type color [3]uint8

func colorOf(r, g, b uint8) color { return color{r, g, b} }

func textRects(text string, centerX, bottomY int, col color, alpha uint8, maxW int) []rect {
	text = strings.TrimSpace(text)
	if text == "" {
		return nil
	}
	runes := []rune(text)
	ell, hasEll := glyphs[0x2026]
	type item struct {
		r rune
		g glyph
	}
	var out []item
	total := 0
	for _, r := range runes {
		g := getGlyph(r)
		if total+g.adv > maxW {
			break
		}
		out = append(out, item{r, g})
		total += g.adv
	}
	if len(out) < len(runes) && hasEll {
		for len(out) > 0 && total+ell.adv > maxW {
			total -= out[len(out)-1].g.adv
			out = out[:len(out)-1]
		}
		out = append(out, item{0x2026, ell})
		total += ell.adv
	}
	pen := centerX - total/2
	if pen < regionX {
		pen = regionX
	}
	var rects []rect
	for _, it := range out {
		for _, gr := range it.g.rects {
			yTop := it.g.top + gr[1]
			gy := bottomY + (lineH - (yTop + gr[3]))
			rects = append(rects, rect{pen + it.g.left + gr[0], gy, gr[2], gr[3], col[0], col[1], col[2], alpha})
		}
		pen += it.g.adv
	}
	return rects
}

func discRects(cx, cy, radius int, col color, alpha uint8) []rect {
	var out []rect
	r2 := radius * radius
	for dy := -radius; dy <= radius; dy++ {
		v := r2 - dy*dy
		if v < 0 {
			continue
		}
		half := int(math.Sqrt(float64(v)))
		if half > 0 {
			out = append(out, rect{cx - half, cy + dy, half * 2, 1, col[0], col[1], col[2], alpha})
		}
	}
	return out
}

func roundRectRects(cx, cy, w, h, rad int, col color) []rect {
	var out []rect
	y0 := cy - h/2
	y1 := cy + h/2
	hw := float64(w) / 2.0
	hh := float64(h) / 2.0
	rf := float64(rad)
	if rf > hw {
		rf = hw
	}
	if rf > hh {
		rf = hh
	}
	for y := y0; y < y1; y++ {
		dy := math.Abs(float64(y) + 0.5 - float64(cy))
		var half float64
		if dy <= hh-rf {
			half = hw
		} else {
			d := dy - (hh - rf)
			half = (hw - rf) + math.Sqrt(math.Max(0, rf*rf-d*d))
		}
		x0 := int(math.Round(float64(cx) - half))
		x1 := int(math.Round(float64(cx) + half))
		if x1 > x0 {
			out = append(out, rect{x0, y, x1 - x0, 1, col[0], col[1], col[2], 255})
		}
	}
	return out
}

// trafficLightRects 画圆形信号灯徽标：彩色圆环 + 中间大号倒计时。
// 颜色语义：红=红圈暖白字，绿=绿圈冷白字，黄=琥珀圈暖白字；数字居中加粗放大。
func trafficLightRects(colName string, sec int, bx, by int) []rect {
	type pal struct{ glow0, glow1, ring, fill, digit color }
	pals := map[string]pal{
		"red":    {colorOf(70, 6, 5), colorOf(120, 12, 10), colorOf(255, 58, 48), colorOf(34, 7, 7), colorOf(255, 246, 242)},
		"green":  {colorOf(5, 45, 20), colorOf(10, 80, 32), colorOf(44, 232, 120), colorOf(6, 40, 18), colorOf(242, 255, 247)},
		"yellow": {colorOf(55, 36, 6), colorOf(100, 62, 10), colorOf(255, 205, 68), colorOf(42, 28, 5), colorOf(255, 250, 232)},
	}
	colName = strings.ToLower(colName)
	p, ok := pals[colName]
	if !ok {
		p = pals["red"]
	}
	size := lightSize
	if size < 48 {
		size = 48
	}
	if size > 240 {
		size = 240
	}
	R := size / 2
	var out []rect
	if strings.EqualFold(lightStyle, "chip") {
		if sec < 0 {
			sec = 0
		}
		if sec > 999 {
			sec = 999
		}
		w := size + size/2
		out := roundRectRects(bx, by, w, size, size/5, p.ring)
		dg := lineToRects(strconv.Itoa(sec), bx, by, size-22, size-26, p.digit)
		if len(dg) > 0 {
			minX, maxX := dg[0].x, dg[0].x+dg[0].w
			minY, maxY := dg[0].y, dg[0].y+dg[0].h
			for _, r := range dg[1:] {
				if r.x < minX {
					minX = r.x
				}
				if r.x+r.w > maxX {
					maxX = r.x + r.w
				}
				if r.y < minY {
					minY = r.y
				}
				if r.y+r.h > maxY {
					maxY = r.y + r.h
				}
			}
			dx := bx - (minX+maxX)/2
			dy := by - (minY+maxY)/2
			for i := range dg {
				dg[i].x += dx
				dg[i].y += dy
			}
			out = append(out, dg...)
		}
		return out
	}

	out = append(out, discRects(bx, by, R+4, p.glow0, 255)...)
	out = append(out, discRects(bx, by, R+2, p.glow1, 255)...)
	out = append(out, discRects(bx, by, R, p.ring, 255)...)
	out = append(out, discRects(bx, by, R-6, p.fill, 255)...)
	if sec < 0 {
		sec = 0
	}
	if sec > 999 {
		sec = 999
	}
	s := strconv.Itoa(sec)
	// 用内嵌思源黑体粗体直接排数字，笔画连续不裂节，再按实际像素框精确居中。
	digits := lineToRects(s, bx, by, size-12, size-18, p.digit)
	// 按数字实际像素框居中。
	if len(digits) > 0 {
		minX, maxX := digits[0].x, digits[0].x+digits[0].w
		minY, maxY := digits[0].y, digits[0].y+digits[0].h
		for _, r := range digits[1:] {
			if r.x < minX {
				minX = r.x
			}
			if r.x+r.w > maxX {
				maxX = r.x + r.w
			}
			if r.y < minY {
				minY = r.y
			}
			if r.y+r.h > maxY {
				maxY = r.y + r.h
			}
		}
		dx := bx - (minX+maxX)/2
		dy := by - (minY+maxY)/2
		for i := range digits {
			digits[i].x += dx
			digits[i].y += dy
		}
		out = append(out, digits...)
	}
	return out
}

// ---------------- state ----------------
type lyricState struct {
	Text string `json:"text"`
	Next string `json:"next"`
	TS   int64  `json:"ts"`
	Src  string `json:"src"`
}

type lightState struct {
	Color string `json:"color"`
	Sec   int    `json:"sec"`
	TS    int64  `json:"ts"`
	Src   string `json:"src,omitempty"` // capture=抓屏识别 / nav=CarLife 导航接口 / api=外部推送
}

type appState struct {
	Lyric   *lyricState  `json:"lyric"`
	Lights  []lightState `json:"lights"`
	Enabled bool         `json:"enabled"`
	Level   int          `json:"level"` // -2=跟随原厂HUD亮度；-1=按白天/夜间自动；0-255=手动歌词亮度
}

var (
	mu    sync.Mutex
	state = appState{Enabled: true, Level: -1, Lights: []lightState{}}
	seq   uint32

	// 原厂 HUD 屏幕亮度（来自车机 displaycontrol 服务，0-100，-1 表示还没读到）。
	origMu     sync.RWMutex
	origBright = -1
)

func getOrigBright() int {
	origMu.RLock()
	defer origMu.RUnlock()
	return origBright
}

func setOrigBright(v int) {
	origMu.Lock()
	origBright = v
	origMu.Unlock()
}

func nowMs() int64 { return time.Now().UnixNano() / int64(time.Millisecond) }

func osStderr() *os.File { return os.Stderr }

// lyricLevelNow 白天(07:00-18:00 北京时间)全亮255，夜间降到50%(128)；可用 HUD_LYRIC_LEVEL 强制覆盖。
func lyricLevelNow() uint8 {
	if v := os.Getenv("HUD_LYRIC_LEVEL"); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			return uint8(clampInt(n, 0, 255))
		}
	}
	h := time.Now().In(time.FixedZone("CST", 8*3600)).Hour()
	if h >= 7 && h < 18 {
		return 255
	}
	return 128
}

// effectiveLevel：手动覆盖优先；Level=-2 跟随原厂 HUD 亮度；Level=-1 时回到白天/夜间自动。
func effectiveLevel() uint8 {
	if state.Level >= 0 {
		return uint8(clampInt(state.Level, 0, 255))
	}
	if state.Level == -2 {
		if b := getOrigBright(); b >= 0 {
			// 原厂亮度 0-100 线性映射到歌词 0-255
			return uint8(clampInt((b*255+50)/100, 0, 255))
		}
	}
	return lyricLevelNow()
}

// origBrightLoop 每 1.5 秒读一次车机原厂 HUD 亮度（displaycontrol 服务的 hud 显示对象）。
// 用户在车机屏「车辆→内部→抬头显示→亮度」里调原厂亮度时，歌词亮度跟着变。
// 原厂接口失败时保持上一次的值，不打断歌词输出。
func origBrightLoop() {
	cl := &http.Client{
		Timeout:   1500 * time.Millisecond,
		Transport: &http.Transport{Proxy: nil, DisableKeepAlives: true},
	}
	base := ""
	lastOK := time.Time{}
	for {
		if base == "" || time.Since(lastOK) > 60*time.Second {
			if b := resolveDisplaycontrol(cl); b != "" {
				base = b
			}
		}
		if base != "" {
			req, err := http.NewRequest("GET", base+"/displays/", nil)
			if err == nil {
				if resp, err := cl.Do(req); err == nil {
					body, _ := io.ReadAll(io.LimitReader(resp.Body, 64*1024))
					resp.Body.Close()
					var r struct {
						Data []struct {
							Name       string `json:"name"`
							Brightness *int   `json:"brightness"`
						} `json:"data"`
					}
					if json.Unmarshal(body, &r) == nil {
						for _, d := range r.Data {
							if d.Name == "hud" && d.Brightness != nil {
								setOrigBright(clampInt(*d.Brightness, 0, 100))
								lastOK = time.Now()
								break
							}
						}
					}
				}
			}
		}
		time.Sleep(1500 * time.Millisecond)
	}
}

func resolveDisplaycontrol(cl *http.Client) string {
	req, err := http.NewRequest("GET", "http://[::1]:80/?name=displaycontrol", nil)
	if err != nil {
		return ""
	}
	resp, err := cl.Do(req)
	if err != nil {
		return ""
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 16*1024))
	var r struct {
		Data []struct {
			Name string `json:"name"`
			URI  string `json:"uri"`
		} `json:"data"`
	}
	if json.Unmarshal(body, &r) != nil {
		return ""
	}
	for _, d := range r.Data {
		if d.Name == "displaycontrol" && d.URI != "" {
			return strings.TrimRight(d.URI, "/")
		}
	}
	return ""
}

// loadPref 启动时读回开关/亮度偏好；文件缺失或损坏就用默认值，不报错。
func loadPref() {
	b, err := os.ReadFile(prefPath)
	if err != nil {
		return
	}
	var p struct {
		Enabled bool `json:"enabled"`
		Level   int  `json:"level"`
	}
	if json.Unmarshal(b, &p) != nil {
		return
	}
	mu.Lock()
	state.Enabled = p.Enabled
	state.Level = p.Level
	mu.Unlock()
}

// savePref 把开关/亮度偏好落盘，重启车机后保持。
func savePref() {
	mu.Lock()
	p := struct {
		Enabled bool `json:"enabled"`
		Level   int  `json:"level"`
	}{state.Enabled, state.Level}
	mu.Unlock()
	if b, err := json.Marshal(p); err == nil {
		_ = os.WriteFile(prefPath, b, 0644)
	}
}

func compose() []rect {
	now := nowMs()
	mu.Lock()
	if !state.Enabled {
		mu.Unlock()
		return nil
	}
	var ly *lyricState
	if state.Lyric != nil {
		l := *state.Lyric
		ttl := int64(lyricTTL / time.Millisecond)
		if l.Src == "poll" {
			ttl = pollLostMs + 300
		}
		if l.Src == "test" {
			ttl = 60000
		}
		if now-l.TS <= ttl {
			ly = &l
		} else {
			state.Lyric = nil
		}
	}
	live := make([]lightState, 0, len(state.Lights))
	for _, l := range state.Lights {
		if now-l.TS <= int64(lightTTL/time.Millisecond) || l.TS == 0 {
			live = append(live, l)
		}
	}
	state.Lights = live
	ls := append([]lightState(nil), live...)
	mu.Unlock()

	// 歌词位置固定：不再因红绿灯出现/消失而在 560/634 之间横向跳。
	// 红绿灯在 Y=655 独立一行，与 Y=440 的歌词不重叠；light_capture 偶发误判也不影响歌词位置。
	cx, fitW := 560, 1040
	var out []rect
	// 每帧先把整条歌词带透明清一遍：换句时清掉旧字残影，避免两行字叠在一起闪。
	if ly != nil && ly.Text != "" {
		if noClearBand == 0 {
			out = append(out, rect{x: 0, y: lyricMainY - 40, w: 1120, h: lyricBoxH + 80, r: 0, g: 0, b: 0, a: 0})
		}
		main, next := ly.Text, ""
		if showNext {
			next = ly.Next
		}
		lvl := effectiveLevel()
		out = append(out, textToRects(main, next, cx, lyricMainY, lyricBoxH, fitW,
			colorOf(lvl, lvl, lvl), colorOf(lvl, lvl, lvl), 6, lyricNextH)...)
	}
	// 红绿灯只画一个，垂直中心与歌词墨迹中线对齐（字墨迹纵向偏移 +29px），
	// 避免 icon 落在歌词与速表之间或超出可视带。
	lightCY := lyricMainY + 29
	if lightY >= 0 {
		lightCY = lightY
	}
	if lightTest == 1 {
		for i, yy := range []int{540, 580, 620, 660, 700, 740} {
			cc := colorOf(44, 232, 120)
			if i%2 == 1 {
				cc = colorOf(255, 205, 68)
			}
			out = append(out, roundRectRects(lightX, yy, 26, 20, 4, cc)...)
		}
		if len(out) > maxRects {
			out = out[:maxRects]
		}
		return out
	}
	if len(ls) > 0 {
		lr := trafficLightRects(ls[0].Color, ls[0].Sec, lightX, lightCY)
		if lightStretch > 0 && lightStretch != 100 {
			k := float64(lightStretch) / 100.0
			for i := range lr {
				ny := lightCY + int(float64(lr[i].y-lightCY)*k+0.5)
				nh := int(float64(lr[i].h)*k + 0.5)
				if nh < 1 {
					nh = 1
				}
				lr[i].y = ny
				lr[i].h = nh
			}
		}
		out = append(out, lr...)
	}
	if len(out) > maxRects {
		out = out[:maxRects]
	}
	return out
}

func pack(rects []rect) []byte {
	buf := bytes.NewBuffer(make([]byte, 0, 12+20*len(rects)))
	buf.WriteString("HUDR")
	seq++
	if seq == 0 {
		seq = 1
	}
	binary.Write(buf, binary.LittleEndian, seq)
	binary.Write(buf, binary.LittleEndian, uint32(len(rects)))
	for _, r := range rects {
		binary.Write(buf, binary.LittleEndian, int32(r.x))
		binary.Write(buf, binary.LittleEndian, int32(r.y))
		binary.Write(buf, binary.LittleEndian, int32(r.w))
		binary.Write(buf, binary.LittleEndian, int32(r.h))
		buf.Write([]byte{r.r, r.g, r.b, r.a})
	}
	return buf.Bytes()
}

func writeFrame(path string, rects []rect) (int, int, error) {
	data := pack(rects)
	tmp := path + ".tmp"
	f, err := os.OpenFile(tmp, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0644)
	if err != nil {
		return 0, 0, err
	}
	if _, err = f.Write(data); err == nil {
		err = f.Sync()
	}
	f.Close()
	if err != nil {
		os.Remove(tmp)
		return 0, 0, err
	}
	if err = os.Rename(tmp, path); err != nil {
		return 0, 0, err
	}
	return len(rects), len(data), nil
}

func rectsEqual(a, b []rect) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

// ---------------- playback poller (CarPlay + CarLife) ----------------
const normCut = " \t\r\n\u3000,，.。!！?？:：\"'“”‘’()（）[]【】-—_~～"

func norm(s string) string {
	return strings.Map(func(r rune) rune {
		if strings.ContainsRune(normCut, r) {
			return -1
		}
		return r
	}, s)
}

var placeholders = map[string]bool{
	"纯音乐请欣赏": true, "纯音乐请您欣赏": true, "此歌曲为没有填词的纯音乐请您欣赏": true,
	"此歌曲为没有填词的纯音乐请欣赏": true,
	"纯音乐": true, "暂无歌词": true, "无歌词": true, "没有歌词": true, "歌词加载中": true,
}

var creditPrefix = []string{"作词", "作曲", "编曲", "制作人", "混音", "母带", "监制", "出品", "词", "曲"}

func isPlaceholder(s string) bool {
	t := norm(s)
	return t == "" || placeholders[t]
}

func isCredit(s string) bool {
	t := strings.TrimLeft(s, " \t")
	for _, p := range creditPrefix {
		if strings.HasPrefix(t, p) {
			head := t
			if len(head) > 12 {
				head = head[:12]
			}
			if strings.ContainsAny(head, ":：") {
				return true
			}
		}
	}
	return false
}

// CarLife 有的音源把「歌名 — 歌手」整段塞在 artist，title 给的是当前歌词行
// （实测《我想大声告诉你》：title=爱情是让人沉溺的海洋, artist=我想大声告诉你 — 文章, 樊凡）。
// 查 LRC 前把歌名和歌手拆出来，否则每换一句词都查不到。
func splitSongArtist(title, artist string) (string, string) {
	song, who, ok := splitArtistMeta(artist)
	if ok {
		return song, who
	}
	return title, strings.TrimSpace(artist)
}

func splitArtistMeta(artist string) (song, who string, ok bool) {
	a := strings.TrimSpace(artist)
	for _, sep := range []string{" — ", " – ", " - ", "—", "–"} {
		if idx := strings.LastIndex(a, sep); idx > 0 {
			song = strings.TrimSpace(a[:idx])
			who = strings.TrimSpace(a[idx+len(sep):])
			if song != "" {
				return song, who, true
			}
		}
	}
	return "", "", false
}

func songName(artist string) string {
	a := strings.TrimSpace(artist)
	for _, sep := range []string{" — ", "—", " – ", "–", " - ", "－"} {
		if idx := strings.Index(a, sep); idx > 0 {
			left := strings.TrimSpace(a[:idx])
			if left != "" {
				return left
			}
		}
	}
	return ""
}

type poller struct {
	client   *http.Client
	lastOK   time.Time
	lastID   string
	rawTitle string
	lineAt   time.Time
	prevLine string

	sessAt      time.Time
	sessPlaying bool
	sessOK      bool
	sessCarlife bool

	lrcMu sync.Mutex
	lrc   map[string]*lrcEntry

	// CarLife 有的音源 currentPlayPosition 会停在 0 不动，按本机时钟补进度
	posItem    string
	posLastRaw int64
	posBaseMs  int64
	posBaseAt  time.Time
}

type pbItem struct {
	ID                  string `json:"id"`
	Title               string `json:"title"`
	Artist              string `json:"artist"`
	Album               string `json:"album"`
	CurrentPlayPosition int64  `json:"currentPlayPosition"`
	Duration            int64  `json:"duration"`
}
type pbDoc struct {
	Data []pbItem `json:"data"`
}
type siSession struct {
	PlaybackState string `json:"playbackState"`
	Technology    string `json:"technology"`
	GeneralInfo   *struct {
		Name string `json:"name"`
	} `json:"generalInformation"`
	CurrentPlayback *struct {
		ID string `json:"id"`
	} `json:"currentPlayback"`
}
type siSessionsDoc struct {
	Data []siSession `json:"data"`
}

func (p *poller) setLyric(text, prev string) bool {
	now := nowMs()
	mu.Lock()
	defer mu.Unlock()
	if state.Lyric != nil && state.Lyric.Src == "push" && now-state.Lyric.TS < int64(lyricTTL/time.Millisecond) {
		return false
	}
	if text != "" {
		if state.Lyric != nil && state.Lyric.Src == "poll" && state.Lyric.Text == text && state.Lyric.Next == prev {
			state.Lyric.TS = now
			return false
		}
		state.Lyric = &lyricState{Text: text, Next: prev, TS: now, Src: "poll"}
		return true
	}
	if state.Lyric != nil && state.Lyric.Src == "poll" {
		state.Lyric = nil
		return true
	}
	return false
}

func (p *poller) keepAlive() {
	now := nowMs()
	mu.Lock()
	if state.Lyric != nil && state.Lyric.Src == "poll" {
		state.Lyric.TS = now
	}
	mu.Unlock()
}

func (p *poller) fetch() (*pbDoc, error) {
	resp, err := p.client.Get(playbackURL)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("http %d", resp.StatusCode)
	}
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}
	var doc pbDoc
	if err := json.Unmarshal(body, &doc); err != nil {
		return nil, err
	}
	return &doc, nil
}

// anySessionPlaying reports whether any smartphone-integration session (CarLife/CarPlay)
// is actively playing. ok=false means the session API itself failed, so keep last state.
func (p *poller) anySessionPlaying() (playing bool, ok bool, carlife bool) {
	resp, err := p.client.Get(sessionsURL)
	if err != nil {
		return false, false, false
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return false, false, false
	}
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return false, false, false
	}
	var doc siSessionsDoc
	if err := json.Unmarshal(body, &doc); err != nil {
		return false, false, false
	}
	for _, s := range doc.Data {
		if strings.EqualFold(strings.TrimSpace(s.PlaybackState), "playing") {
			if s.CurrentPlayback != nil && strings.TrimSpace(s.CurrentPlayback.ID) != "" {
				tech := strings.ToLower(strings.TrimSpace(s.Technology))
				gn := ""
				if s.GeneralInfo != nil {
					gn = strings.ToLower(strings.TrimSpace(s.GeneralInfo.Name))
				}
				if strings.Contains(tech, "carlife") || strings.Contains(gn, "carlife") {
					return true, true, true
				}
				return true, true, false
			}
		}
	}
	return false, true, false
}

func (p *poller) sessionPlaying() (bool, bool, bool) {
	if time.Since(p.sessAt) < 400*time.Millisecond {
		return p.sessPlaying, p.sessOK, p.sessCarlife
	}
	p.sessPlaying, p.sessOK, p.sessCarlife = p.anySessionPlaying()
	p.sessAt = time.Now()
	return p.sessPlaying, p.sessOK, p.sessCarlife
}

func (p *poller) clearLyric() {
	p.lastID = ""
	p.rawTitle = ""
	p.prevLine = ""
	p.setLyric("", "")
}

func (p *poller) pullOnce() {
	now := time.Now()
	// 暂停/切到别的播放器但 CarLife 会话还挂着时，旧播放项会一直返回上一首；
	// 不播放就清掉歌词，避免旧播放器信息留在 HUD 上。
	playing, sessOK, isCarlife := p.sessionPlaying()
	if sessOK && !playing {
		p.lastOK = time.Time{}
		p.clearLyric()
		return
	}
	doc, err := p.fetch()
	if err != nil || doc == nil {
		if !p.lastOK.IsZero() && now.Sub(p.lastOK) > time.Duration(pollLostMs)*time.Millisecond {
			p.setLyric("", "")
		}
		return
	}
	if len(doc.Data) == 0 {
		if !p.lastOK.IsZero() && now.Sub(p.lastOK) > time.Duration(pollLostMs)*time.Millisecond {
			p.setLyric("", "")
		}
		return
	}
	it := doc.Data[0]
	title := strings.TrimSpace(it.Title)
	artist := strings.TrimSpace(it.Artist)
	itemID := it.ID + "|" + artist
	if itemID != p.lastID {
		p.lastID = itemID
		p.rawTitle = ""
		p.lineAt = now
		p.prevLine = ""
	}
	if title == "" {
		// 切集/切歌瞬间播放接口可能短暂给空标题：保持上一句，别把 HUD 清空
		p.lastOK = now
		p.keepAlive()
		return
	}
	p.lastOK = now
	if title != p.rawTitle {
		if p.rawTitle != "" {
			p.prevLine = p.rawTitle
		}
		p.rawTitle = title
		p.lineAt = now
	}
	// CarLife 自带播放器只给歌名/歌手/进度，不给逐句歌词；
	// 用歌名+歌手拉 LRC，按 currentPlayPosition 同步当前句。
	if isCarlife {
		// 这种音源 artist=「歌名 — 歌手」时，title 本身就是 CarLife 当前同步的歌词行，
		// 直接显示 title 最准；不要再用 QQ 音乐 LRC 的时间轴去推算（版本/偏移不同会不同步）。
		// QQ LRC 只用来补下一句。
		if songTitle, songArtist, lyricMode := splitArtistMeta(artist); lyricMode {
			lines := p.lrcLinesFor(songTitle, songArtist)
			cur := strings.TrimSpace(title)
			if isPlaceholder(cur) {
				cur = ""
			}
			if cur == "" {
				cur = songTitle
			}
			nxt := nextLyricLine(lines, cur)
			p.setLyric(cur, nxt)
			return
		}
		songTitle, songArtist := splitSongArtist(title, artist)
		if lines := p.lrcLinesFor(songTitle, songArtist); len(lines) > 0 {
			raw := it.CurrentPlayPosition
			if itemID != p.posItem || raw != p.posLastRaw {
				p.posItem = itemID
				p.posLastRaw = raw
				p.posBaseMs = raw
				p.posBaseAt = now
			}
			pos := p.posBaseMs + now.Sub(p.posBaseAt).Milliseconds()
			if it.Duration > 0 && pos > it.Duration {
				pos = it.Duration
			}
			if cur, nxt := lrcAt(lines, pos); cur != "" {
				p.setLyric(cur, nxt)
				return
			}
		}
		p.setLyric(title, "")
		return
	}
	p.setLyric(title, p.prevLine)
}

func (p *poller) loop() {
	for {
		func() {
			defer func() { recover() }()
			p.pullOnce()
		}()
		time.Sleep(pollInterval)
	}
}

// visibleLight returns a locally decremented countdown so the HUD ticks
// seconds smoothly between capture updates. The capture script refreshes TS
// every 0.3-0.5s; if it stops, lightTTL clears the badge within 4s.
func visibleLight() (string, int, bool) {
	now := nowMs()
	mu.Lock()
	defer mu.Unlock()
	if !state.Enabled || len(state.Lights) == 0 {
		return "", 0, false
	}
	l := state.Lights[0]
	col := strings.ToLower(strings.TrimSpace(l.Color))
	if col != "red" && col != "green" && col != "yellow" {
		return "", 0, false
	}
	if l.TS > 0 && now-l.TS > int64(lightTTL/time.Millisecond) {
		state.Lights = []lightState{}
		return "", 0, false
	}
	sec := l.Sec
	if l.TS > 0 {
		sec -= int((now - l.TS) / 1000)
	}
	if sec < 0 {
		return "", 0, false
	}
	if sec > 999 {
		sec = 999
	}
	return col, sec, true
}

func writeBitmapNow() (string, error) {
	mainText, nextText := visibleLyric()
	col, sec, hasLight := visibleLight()
	key := fmt.Sprintf("%s\x00%s\x00%s\x00%d\x00%v", mainText, nextText, col, sec, hasLight)
	if mainText == "" && nextText == "" && !hasLight {
		writeEmptyHUDR(framePath)
		data := renderBitmap("", "", "", 0, false)
		return key, writeHUDF(bitmapPath, data)
	}
	writeEmptyHUDR(framePath)
	data := renderBitmap(mainText, nextText, col, sec, hasLight)
	return key, writeHUDF(bitmapPath, data)
}

func renderLoop() {
	var last []rect
	var lastKey string
	// 启动瞬间先发一阵“透明清屏块”，把上一个版本残留在两个交换缓冲里的旧字清掉。
	// 矩形通道只擦上一帧自己画过的区域，布局挪动后旧位置的字不会被自动擦除。
	if env("HUD_START_CLEAR", "0") == "1" {
		clr := []rect{{x: 100, y: 150, w: 940, h: 340, r: 0, g: 0, b: 0, a: 0}}
		for i := 0; i < 24; i++ {
			if _, _, err := writeFrame(framePath, clr); err == nil {
				time.Sleep(tick)
			} else {
				break
			}
		}
	}
	for {
		func() {
			defer func() { recover() }()
			if useBitmap {
				mainText, nextText := visibleLyric()
				col, sec, hasLight := visibleLight()
				key := fmt.Sprintf("%s\x00%s\x00%s\x00%d\x00%v", mainText, nextText, col, sec, hasLight)
				if key != lastKey {
					writeEmptyHUDR(framePath)
					data := renderBitmap(mainText, nextText, col, sec, hasLight)
					if err := writeHUDF(bitmapPath, data); err == nil {
						lastKey = key
					}
				}
				return
			}
			rs := compose()
			if !rectsEqual(rs, last) {
				if _, _, err := writeFrame(framePath, rs); err == nil {
					last = rs
				}
			}
		}()
		time.Sleep(tick)
	}
}

// ---------------- CarLife / CarPlay navigation poller ----------------
func httpGetBody(url string) ([]byte, error) {
	client := &http.Client{Timeout: 2 * time.Second}
	resp, err := client.Get(url)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("http %d", resp.StatusCode)
	}
	return io.ReadAll(resp.Body)
}

var navLast = map[string]string{}

func logNav(name string, body []byte) {
	// 0.2.1：导航日志自带上限，超过 256KB 只留尾部 100 行，绝不让它把 /tmp 或 /data 涨爆。
	const navLogMax = 256 << 10
	if fi, err := os.Stat(navLogPath); err == nil && fi.Size() > navLogMax {
		if b, err := os.ReadFile(navLogPath); err == nil {
			lines := strings.Split(string(b), "\n")
			if len(lines) > 100 {
				lines = lines[len(lines)-100:]
			}
			os.WriteFile(navLogPath, []byte(strings.Join(lines, "\n")), 0644)
		}
	}
	f, err := os.OpenFile(navLogPath, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0644)
	if err != nil {
		return
	}
	defer f.Close()
	f.WriteString(time.Now().Format("15:04:05.000") + " " + name + " " + string(body) + "\n")
}

func normColor(v interface{}) string {
	s := strings.ToLower(fmt.Sprintf("%v", v))
	switch {
	case strings.Contains(s, "red"):
		return "red"
	case strings.Contains(s, "green"):
		return "green"
	case strings.Contains(s, "yellow"):
		return "yellow"
	case strings.Contains(s, "amber"):
		return "yellow"
	}
	return ""
}

func asInt(v interface{}) (int, bool) {
	switch x := v.(type) {
	case float64:
		return int(x), true
	case int:
		return x, true
	case string:
		n, err := strconv.Atoi(strings.TrimSpace(x))
		return n, err == nil
	}
	return 0, false
}

func findLightFields(m map[string]interface{}) []lightState {
	var out []lightState
	var color string
	var sec int
	hasSec := false
	var colorKey, secKey string
	for k, v := range m {
		lk := strings.ToLower(k)
		if strings.Contains(lk, "color") || lk == "state" || strings.Contains(lk, "lightstate") || strings.Contains(lk, "lightstatus") {
			if c := normColor(v); c != "" {
				color = c
				colorKey = k
			}
		}
		if strings.Contains(lk, "count") || strings.Contains(lk, "remain") || strings.Contains(lk, "second") || strings.Contains(lk, "left") || strings.Contains(lk, "time") || lk == "sec" || lk == "duration" {
			if n, ok := asInt(v); ok && n >= 0 && n <= 999 {
				sec = n
				hasSec = true
				secKey = k
			}
		}
		if sub, ok := v.(map[string]interface{}); ok {
			subc := normColor(sub)
			_ = subc
		}
	}
	if color != "" && hasSec && colorKey != secKey {
		out = append(out, lightState{Color: color, Sec: sec})
	}
	// 常见嵌套：{"trafficLight":{"color":"red","countdown":24}}
	for k, v := range m {
		if sub, ok := v.(map[string]interface{}); ok {
			lk := strings.ToLower(k)
			if strings.Contains(lk, "traffic") || strings.Contains(lk, "light") {
				out = append(out, findLightFields(sub)...)
			}
		}
		if arr, ok := v.([]interface{}); ok {
			for _, it := range arr {
				if sub, ok := it.(map[string]interface{}); ok {
					out = append(out, findLightFields(sub)...)
				}
			}
		}
	}
	return out
}

func extractLights(body []byte) []lightState {
	var v interface{}
	if err := json.Unmarshal(body, &v); err != nil {
		return nil
	}
	var out []lightState
	var walk func(interface{})
	walk = func(x interface{}) {
		switch t := x.(type) {
		case map[string]interface{}:
			out = append(out, findLightFields(t)...)
			for _, sub := range t {
				walk(sub)
			}
		case []interface{}:
			for _, it := range t {
				walk(it)
			}
		}
	}
	walk(v)
	// dedupe & max 3
	seen := map[string]bool{}
	var uniq []lightState
	for _, l := range out {
		k := fmt.Sprintf("%s:%d", l.Color, l.Sec)
		if !seen[k] {
			seen[k] = true
			uniq = append(uniq, l)
		}
	}
	if len(uniq) > 3 {
		uniq = uniq[:3]
	}
	return uniq
}

// ---------------- 导航活动探测（0.2.2，借鉴 jackyyc/id-traffic-external-phone） ----------------
// 车机自带两个只读接口能看出"导航是不是在进行"：
//
//	1337   /navinterface/guidanceInformation?$fields=guidanceActive
//	49501  /guidance/drivingContexts?$fields=activeRoute&$expand=0
//
// 只在导航时抓屏，平时完全不抓，避免车机空转一卡一卡。
var (
	navActiveMs  int64 // 最近一次判定"在导航"的时刻（unix ms）
	navProbeOkMs int64 // 最近一次接口有响应（说明这两个接口在本车可用）
)

func navActiveLoop() {
	if env("HUD_NAV_PROBE", "1") != "1" {
		return
	}
	type probe struct{ port, path string }
	probes := []probe{
		{"1337", "/navinterface/guidanceInformation?$fields=guidanceActive"},
		{"49501", "/guidance/drivingContexts?$fields=activeRoute&$expand=0"},
		{"49533", "/smartphoneintegration/smartphoneIntegrationSessions/"},
	}
	for {
		active, ok := false, false
		for _, p := range probes {
			body, err := httpGetBody("http://[::1]:" + p.port + p.path)
			if err != nil {
				continue
			}
			ok = true
			txt := strings.ToLower(string(body))
			if p.port == "1337" && strings.Contains(txt, "\"guidanceactive\":true") {
				active = true
			}
			if p.port == "49501" && strings.Contains(txt, "\"activeroute\":{") {
				active = true
			}
			if p.port == "49533" && (strings.Contains(txt, "baiducarlife") || strings.Contains(txt, "\"smartphonerouteguidanceactive\":true")) {
				active = true
			}
		}
		now := nowMs()
		if ok {
			atomic.StoreInt64(&navProbeOkMs, now)
		}
		if active {
			atomic.StoreInt64(&navActiveMs, now)
		}
		time.Sleep(3 * time.Second)
	}
}

func navLoop() {
	urls := map[string]string{
		"ctx": "http://[::1]:49533/simplenavigation/drivingContexts/",
		"man": "http://[::1]:49533/simplenavigation/maneuvers/",
	}
	for {
		for name, u := range urls {
			body, err := httpGetBody(u)
			if err != nil || len(bytes.TrimSpace(body)) == 0 {
				continue
			}
			var wrap struct {
				Data json.RawMessage `json:"data"`
			}
			if json.Unmarshal(body, &wrap) != nil || len(wrap.Data) == 0 || string(wrap.Data) == "null" || string(wrap.Data) == "[]" {
				continue
			}
			key := string(wrap.Data)
			if navLast[name] == key {
				continue
			}
			navLast[name] = key
			logNav(name, []byte(key))
			if ls := extractLights([]byte(key)); len(ls) > 0 {
				now := nowMs()
				for i := range ls {
					ls[i].TS = now
					ls[i].Src = "nav"
				}
				mu.Lock()
				state.Lights = ls
				mu.Unlock()
			}
		}
		time.Sleep(1 * time.Second)
	}
}

// panelHTML 内嵌控制面板：手机/车机浏览器访问本机 8100 即可一键开关、手动调亮度。
const panelHTML = `<!doctype html>
<html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>HUD 歌词控制</title>
<style>
body{margin:0;background:#111;color:#eee;font-family:-apple-system,"Microsoft YaHei",sans-serif;padding:18px}
h1{font-size:17px;margin:6px 0}
.card{background:#1e1e22;border-radius:14px;padding:16px;margin:14px 0}
button{width:100%;font-size:20px;padding:16px;border:0;border-radius:12px;color:#fff}
.on{background:#2e9e5b}.off{background:#c0392b}
.row{display:flex;justify-content:space-between;align-items:center;margin-bottom:10px}
input[type=range]{width:100%;height:34px}
.auto{background:#333;margin-top:10px;font-size:15px}
</style></head><body>
<h1>HUD 歌词控制</h1>
<div class="card">
  <div class="row"><span>开关</span><b id="st">--</b></div>
  <button id="btn" class="off">--</button>
</div>
<div class="card">
  <div class="row"><span>亮度</span><b id="lv">--</b></div>
  <input id="rg" type="range" min="0" max="255" step="1">
  <button class="auto" onclick="followLevel()">跟随原车 HUD 亮度（车机屏可调）</button>
  <button class="auto" onclick="autoLevel()">回到自动（白天/夜间）</button>
</div>
<script>
let S={enabled:false,level:-1,effective:128,hud_original:-1};
async function load(){try{let r=await fetch('/state');S=await r.json();render();}catch(e){}}
function render(){
  document.getElementById('st').textContent=S.enabled?'已开启':'已关闭';
  let b=document.getElementById('btn');
  b.textContent=S.enabled?'关闭歌词':'开启歌词';
  b.className=S.enabled?'off':'on';
  let pre=S.level===-2?'跟随原车 ('+(S.hud_original>=0?S.hud_original:'--')+') ':(S.level<0?'自动 ':'');
  document.getElementById('lv').textContent=pre+S.effective;
  document.getElementById('rg').value=S.effective;
}
document.getElementById('btn').onclick=async()=>{await fetch('/toggle',{method:'POST'});load();};
document.getElementById('rg').onchange=async(e)=>{await fetch('/level?level='+e.target.value,{method:'POST'});load();};
async function followLevel(){await fetch('/level?level=follow',{method:'POST'});load();}
async function autoLevel(){await fetch('/level?level=auto',{method:'POST'});load();}
load();setInterval(load,1500);
</script></body></html>`

// ---------------- HTTP API ----------------
type reqBody struct {
	Text   string       `json:"text"`
	Next   string       `json:"next"`
	Color  string       `json:"color"`
	Sec    int          `json:"sec"`
	Clear  bool         `json:"clear"`
	Level  *int         `json:"level"`
	Lights []lightState `json:"lights"`
}

func handle(w http.ResponseWriter, r *http.Request) {
	path := strings.SplitN(r.URL.Path, "?", 2)[0]
	if r.Method == http.MethodGet {
		if path == "/state" {
			mu.Lock()
			eff := effectiveLevel()
			b, _ := json.Marshal(struct {
				*appState
				Effective   int `json:"effective"`
				HUDOriginal int `json:"hud_original"`
			}{&state, int(eff), getOrigBright()})
			mu.Unlock()
			w.Header().Set("Content-Type", "application/json; charset=utf-8")
			w.Write(b)
			return
		}
		if path == "/" || path == "/panel" {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.Write([]byte(panelHTML))
			return
		}
		w.Write([]byte("hud_daemon: GET /state /panel ; POST /on /off /toggle /level /lyric /light\n"))
		return
	}
	if r.Method != http.MethodPost {
		w.WriteHeader(405)
		return
	}
	raw, _ := io.ReadAll(r.Body)
	var d reqBody
	if len(bytes.TrimSpace(raw)) > 0 {
		if err := json.Unmarshal(raw, &d); err != nil {
			d.Text = strings.TrimSpace(string(raw))
		}
	}
	now := nowMs()
	switch path {
	case "/lyric":
		txt := strings.TrimSpace(d.Text)
		nxt := strings.TrimSpace(d.Next)
		mu.Lock()
		if txt != "" || nxt != "" {
			state.Lyric = &lyricState{Text: txt, Next: nxt, TS: now, Src: "push"}
		} else {
			state.Lyric = nil
		}
		mu.Unlock()
	case "/light", "/light/off":
		mu.Lock()
		if path == "/light/off" || d.Clear {
			state.Lights = []lightState{}
		} else if len(d.Lights) > 0 {
			ls := make([]lightState, 0, 3)
			for _, l := range d.Lights {
				if len(ls) >= 3 {
					break
				}
				if l.Color == "" {
					l.Color = "red"
				}
				l.TS = now
				ls = append(ls, l)
			}
			state.Lights = ls
		} else {
			c := d.Color
			if c == "" {
				c = "red"
			}
			state.Lights = []lightState{{Color: c, Sec: d.Sec, TS: now, Src: "api"}}
		}
		mu.Unlock()
	case "/on":
		mu.Lock()
		state.Enabled = true
		mu.Unlock()
		savePref()
	case "/off":
		mu.Lock()
		state.Enabled = false
		state.Lyric = nil
		state.Lights = []lightState{}
		mu.Unlock()
		savePref()
	case "/toggle":
		mu.Lock()
		state.Enabled = !state.Enabled
		if !state.Enabled {
			state.Lyric = nil
			state.Lights = []lightState{}
		}
		mu.Unlock()
		savePref()
	case "/level":
		lvl := -1
		if d.Level != nil {
			lvl = clampInt(*d.Level, -2, 255)
		} else if q := r.URL.Query().Get("level"); q != "" {
			if q == "follow" {
				lvl = -2
			} else if q == "auto" {
				lvl = -1
			} else if n, err := strconv.Atoi(q); err == nil {
				lvl = clampInt(n, 0, 255)
			}
		}
		mu.Lock()
		state.Level = lvl
		mu.Unlock()
		savePref()
	default:
		w.WriteHeader(404)
		w.Write([]byte("no such endpoint"))
		return
	}
	if useBitmap {
		_, err := writeBitmapNow()
		if err != nil {
			w.WriteHeader(500)
			fmt.Fprintf(w, "write err %v", err)
			return
		}
		fmt.Fprintf(w, "ok bitmap\n")
		return
	}
	rs := compose()
	n, size, err := writeFrame(framePath, rs)
	if err != nil {
		w.WriteHeader(500)
		fmt.Fprintf(w, "write err %v", err)
		return
	}
	fmt.Fprintf(w, "ok %d rects %d bytes\n", n, size)
}

func resolveGlyph() string {
	if glyphPath != "" {
		return glyphPath
	}
	exe, _ := os.Executable()
	dir := exe
	if i := strings.LastIndex(exe, "/"); i >= 0 {
		dir = exe[:i]
	}
	cand := dir + "/glyph36.gly"
	if _, err := os.Stat(cand); err == nil {
		return cand
	}
	if _, err := os.Stat("/data/local/hud/hud/glyph36.gly"); err == nil {
		return "/data/local/hud/hud/glyph36.gly"
	}
	return cand
}

func main() {
	if len(os.Args) >= 4 && os.Args[1] == "--lrc-probe" {
		lines, err := fetchLRC(os.Args[2], os.Args[3])
		if err != nil {
			fmt.Println("ERR:", err)
			os.Exit(1)
		}
		pos := int64(0)
		if len(os.Args) >= 5 {
			pos, _ = strconv.ParseInt(os.Args[4], 10, 64)
		}
		cur, nxt := lrcAt(lines, pos)
		fmt.Printf("lines=%d pos=%d cur=%q next=%q\n", len(lines), pos, cur, nxt)
		return
	}
	loadPref()
	gp := ""
	if !useBitmap {
		// v68：文字直接用内嵌 TTF 渲染成矩形，glyph 图集可选，缺失不影响运行。
		gp = resolveGlyph()
		if err := loadAtlas(gp); err != nil {
			gp = ""
		}
	}
	if useBitmap {
		if err := initUIFont(); err != nil {
			fmt.Fprintf(os.Stderr, "load font: %v\n", err)
			os.Exit(1)
		}
		writeEmptyHUDR(framePath)
		writeHUDF(bitmapPath, renderBitmap("", "", "", 0, false))
	}
	if len(os.Args) >= 3 && os.Args[1] == "--once" {
		now := nowMs()
		testMain := env("HUD_TEST_TEXT", "晚风非要掀起回忆的裙底")
		testNext := env("HUD_TEST_NEXT", "未曾说的爱过你")
		if env("HUD_TEST_SINGLE", "0") == "1" {
			testNext = ""
		}
		testLightColor := env("HUD_TEST_LIGHT_COLOR", "red")
		testLightSec := envInt("HUD_TEST_LIGHT_SEC", 24)
		testLightOn := env("HUD_TEST_LIGHT", "1") == "1"
		mu.Lock()
		state.Lyric = &lyricState{Text: testMain, Next: testNext, TS: now, Src: "test"}
		if testLightOn {
			state.Lights = []lightState{{Color: testLightColor, Sec: testLightSec, TS: now}}
		} else {
			state.Lights = []lightState{}
		}
		mu.Unlock()
		if useBitmap {
			mainText, nextText := visibleLyric()
			col, sec, hasLight := visibleLight()
			data := renderBitmap(mainText, nextText, col, sec, hasLight)
			if err := writeHUDF(os.Args[2], data); err != nil {
				fmt.Fprintf(os.Stderr, "write: %v\n", err)
				os.Exit(1)
			}
			fmt.Printf("test frame bitmap bytes=%d -> %s\n", len(data), os.Args[2])
			return
		}
		n, size, err := writeFrame(os.Args[2], compose())
		if err != nil {
			fmt.Fprintf(os.Stderr, "write: %v\n", err)
			os.Exit(1)
		}
		fmt.Printf("test frame rects=%d bytes=%d -> %s\n", n, size, os.Args[2])
		return
	}
	if !disablePoll {
		tr := &http.Transport{DisableKeepAlives: false}
		p := &poller{client: &http.Client{Timeout: 2 * time.Second, Transport: tr}}
		go p.loop()
	}
	go renderLoop()
	go navLoop()
	go navActiveLoop()
	go captureLoop()
	go phoneLightLoop()
	go origBrightLoop()
	fmt.Printf("hud_daemon go :%d -> %s (glyph=%s)\n", httpPort, framePath, gp)
	srv := &http.Server{Addr: fmt.Sprintf("0.0.0.0:%d", httpPort), Handler: http.HandlerFunc(handle)}
	if err := srv.ListenAndServe(); err != nil {
		fmt.Fprintf(os.Stderr, "listen: %v\n", err)
		os.Exit(1)
	}
}
