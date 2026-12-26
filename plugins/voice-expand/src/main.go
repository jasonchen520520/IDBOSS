package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
	"unicode"
)

const version = "0.2.0"

type Rule struct {
	Intent string   `json:"intent"`
	Words  []string `json:"words"`
}

type Config struct {
	DebounceMs int    `json:"debounce_ms"`
	CooldownMs int    `json:"cooldown_ms"`
	BrightStep int    `json:"bright_step"`
	Rules      []Rule `json:"rules"`
}

type Event struct {
	Time   string `json:"time"`
	Text   string `json:"text"`
	Intent string `json:"intent,omitempty"`
	Action string `json:"action,omitempty"`
	Result string `json:"result,omitempty"`
	Source string `json:"source,omitempty"`
	Score  int    `json:"score,omitempty"`
}

type App struct {
	cfg      Config
	rules    []Rule
	hudURL   string
	regURL   string
	rsiBin   string
	rsi      *rsiClient
	logger   *log.Logger
	client   *http.Client
	mu       sync.Mutex
	recent   []Event
	lastSeen map[string]time.Time
	last     Event
	lastPoll string
	started  time.Time
}

func main() {
	var (
		rulesPath = flag.String("rules", "", "rules.json path")
		hudURL    = flag.String("hud", "http://127.0.0.1:8100", "hud_daemon base URL")
		regURL    = flag.String("registry", "http://[::1]:80", "RSI registry base URL")
		rsiBin    = flag.String("rsi-subscribe", "/lge/app_ro/bin/rsi-subscribe", "rsi-subscribe binary")
		rsiSend   = flag.String("rsi-send", "/lge/app_ro/bin/rsi-send", "rsi-send binary")
		rsiReg    = flag.String("rsi-registry", "http://[::1]:80", "RSI service registry base URL")
		logPath   = flag.String("log", "", "log file path (empty = stdout only)")
		pidPath   = flag.String("pidfile", "", "pid file path")
		listen    = flag.String("listen", "127.0.0.1:8102", "local status HTTP listen")
		pollOnly  = flag.Bool("poll", false, "force HTTP polling instead of rsi-subscribe")
	)
	flag.Parse()

	cfg, err := loadConfig(*rulesPath)
	if err != nil {
		log.Fatalf("config: %v", err)
	}
	if *rulesPath == "" {
		log.Printf("no rules file, using builtin rules")
	}

	var out io.Writer = os.Stdout
	if *logPath != "" {
		_ = os.MkdirAll(filepath.Dir(*logPath), 0o755)
		rotateLog(*logPath, 2*1024*1024)
		f, err := os.OpenFile(*logPath, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
		if err != nil {
			log.Printf("open log: %v", err)
		} else {
			defer f.Close()
			out = io.MultiWriter(os.Stdout, f)
		}
	}
	logger := log.New(out, "", log.LstdFlags|log.Lmicroseconds)

	if *pidPath != "" {
		if old, err := os.ReadFile(*pidPath); err == nil {
			if p, err := strconv.Atoi(strings.TrimSpace(string(old))); err == nil && p > 0 && p != os.Getpid() {
				if isAlive(p) {
					logger.Printf("already running pid=%d", p)
					return
				}
			}
		}
		_ = os.MkdirAll(filepath.Dir(*pidPath), 0o755)
		_ = os.WriteFile(*pidPath, []byte(strconv.Itoa(os.Getpid())+"\n"), 0o644)
		defer func() {
			if b, err := os.ReadFile(*pidPath); err == nil && strings.TrimSpace(string(b)) == strconv.Itoa(os.Getpid()) {
				_ = os.Remove(*pidPath)
			}
		}()
	}

	client := &http.Client{
		Timeout: 1200 * time.Millisecond,
		Transport: &http.Transport{
			Proxy: nil,
		},
	}
	app := &App{
		cfg:      cfg,
		rules:    cfg.Rules,
		hudURL:   strings.TrimRight(*hudURL, "/"),
		regURL:   strings.TrimRight(*regURL, "/"),
		rsiBin:   *rsiBin,
		rsi:      newRSIClient(*rsiSend, *rsiReg),
		logger:   logger,
		client:   client,
		lastSeen: map[string]time.Time{},
		started:  time.Now(),
	}

	ctx, cancel := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer cancel()

	go app.serveStatus(*listen)

	textCh := make(chan string, 32)
	go func() {
		for {
			select {
			case <-ctx.Done():
				return
			default:
			}
			if !*pollOnly {
				err := app.runRSISubscribe(ctx, textCh)
				if ctx.Err() != nil {
					return
				}
				logger.Printf("rsi-subscribe ended: %v; fallback to polling", err)
			}
			app.runPoll(ctx, textCh)
			select {
			case <-ctx.Done():
				return
			case <-time.After(2 * time.Second):
			}
		}
	}()

	logger.Printf("voice-expand %s started rules=%d hud=%s", version, len(app.rules), app.hudURL)
	app.consume(ctx, textCh)
	logger.Printf("voice-expand stopped")
}

func loadConfig(path string) (Config, error) {
	cfg := Config{
		DebounceMs: 350,
		CooldownMs: 2000,
		BrightStep: 32,
		Rules:      builtinRules(),
	}
	if path == "" {
		return cfg, nil
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return cfg, err
	}
	if err := json.Unmarshal(b, &cfg); err != nil {
		return cfg, err
	}
	if cfg.DebounceMs <= 0 {
		cfg.DebounceMs = 350
	}
	if cfg.CooldownMs <= 0 {
		cfg.CooldownMs = 2000
	}
	if cfg.BrightStep <= 0 {
		cfg.BrightStep = 32
	}
	if len(cfg.Rules) == 0 {
		cfg.Rules = builtinRules()
	}
	return cfg, nil
}

func builtinRules() []Rule {
	return []Rule{
		{Intent: "lyric.on", Words: []string{"打开歌词", "开启歌词", "显示歌词", "把歌词打开", "把歌词显示", "歌词打开", "歌词显示", "歌词出来", "我要看歌词", "打开hud歌词", "显示hud歌词", "把歌词打开吧", "显示歌词吧", "歌词放出来", "帮我开歌词", "打开歌词显示"}},
		{Intent: "lyric.off", Words: []string{"关闭歌词", "关歌词", "关掉歌词", "把歌词关掉", "把歌词关了", "不要歌词", "隐藏歌词", "去掉歌词", "歌词关掉", "歌词隐藏", "关闭hud歌词", "关掉hud歌词", "把歌词关了吧", "别显示歌词了", "歌词别显示了", "把歌词隐藏", "关掉歌词显示"}},
		{Intent: "lyric.brighter", Words: []string{"歌词亮一点", "歌词调亮", "把歌词调亮", "歌词太暗", "歌词太暗了", "歌词暗了", "歌词不够亮", "歌词清楚点", "歌词清晰点", "歌词亮点", "歌词亮些", "调亮歌词", "歌词亮度高一点", "歌词看不清", "歌词太淡", "歌词字太淡", "歌词不亮", "歌词不够清楚", "歌词再亮点", "歌词字太暗"}},
		{Intent: "lyric.dimmer", Words: []string{"歌词暗一点", "歌词暗点", "歌词调暗", "把歌词调暗", "歌词太亮", "歌词太亮了", "歌词刺眼", "歌词太刺眼", "歌词暗些", "调暗歌词", "歌词亮度低一点", "歌词刺眼睛", "歌词太亮刺眼", "歌词字太亮"}},
		{Intent: "lyric.auto", Words: []string{"歌词自动亮度", "歌词亮度自动", "歌词恢复自动", "歌词自动"}},
		{Intent: "lyric.max", Words: []string{"歌词最亮", "歌词亮度最大", "歌词调到最亮"}},
		{Intent: "lyric.min", Words: []string{"歌词最暗", "歌词调到最暗"}},
		{Intent: "sunblind.open", Words: []string{"打开遮阳帘", "开启遮阳帘", "遮阳帘打开", "把遮阳帘打开", "把帘子打开", "打开帘子", "拉开遮阳帘", "遮阳帘拉开", "遮阳帘开一下", "天窗遮阳帘打开", "遮阳帘升起来", "把天窗帘打开", "打开天窗帘"}},
		{Intent: "sunblind.close", Words: []string{"关闭遮阳帘", "关遮阳帘", "把遮阳帘关上", "把遮阳帘关掉", "遮阳帘关闭", "把帘子关上", "关上帘子", "拉上遮阳帘", "遮阳帘拉上", "遮阳帘合上", "太晒了", "晒死了", "太阳太晒了", "太阳太毒了", "天窗遮阳帘关闭", "把天窗帘关上", "关天窗帘", "光太强了"}},
		{Intent: "sunblind.half", Words: []string{"遮阳帘开一半", "遮阳帘一半", "遮阳帘半开", "遮阳帘开一半就行", "遮阳帘打开一半", "遮阳帘调到一半", "帘子开一半", "遮阳帘50%", "天窗帘开一半"}},
		{Intent: "media.next", Words: []string{"下一首", "下一曲", "下一首歌", "换一首", "换首歌", "换歌", "切歌", "切下一首", "不想听这首", "跳过这首", "下一首吧", "来下一首"}},
		{Intent: "media.prev", Words: []string{"上一首", "上一曲", "前一首", "切回上一首", "回到上一首", "上一首歌", "再来上一首"}},
		{Intent: "media.pause", Words: []string{"暂停", "暂停播放", "暂停音乐", "暂停一下", "别放了", "停一下音乐"}},
		{Intent: "media.play", Words: []string{"继续播放", "继续放", "接着放", "接着播放", "恢复播放", "继续放歌"}},
		{Intent: "media.playpause", Words: []string{"播放暂停"}},
		{Intent: "volume.up", Words: []string{"听不清", "听不见", "声音太小了", "声音太小", "声音听不见", "音量太小了", "声音不够大", "太小声了"}},
		{Intent: "volume.down", Words: []string{"太吵了", "吵死了", "声音太大了", "声音太吵了", "声音有点大", "太吵"}},
		{Intent: "volume.mute", Words: []string{"静音", "把声音关掉", "关闭声音", "不要声音", "静音一下"}},
		{Intent: "volume.unmute", Words: []string{"取消静音", "打开声音", "恢复声音", "声音打开", "把声音开开"}},
		{Intent: "ac.on", Words: []string{"打开空调", "开启空调", "开空调", "空调打开", "把空调打开", "空调开一下", "空调开开", "开一下空调"}},
		{Intent: "ac.off", Words: []string{"关闭空调", "关空调", "把空调关掉", "把空调关了", "空调关闭", "空调关掉", "关掉空调", "空调关一下"}},
		{Intent: "defrost.front.on", Words: []string{"前挡除雾", "打开前挡除雾", "前挡风玻璃起雾", "前面起雾了", "前挡看不清了", "前挡风玻璃看不清了", "打开前风窗除雾", "前风挡除雾", "前挡玻璃起雾了", "挡风玻璃起雾了"}},
		{Intent: "defrost.front.off", Words: []string{"关闭前挡除雾", "关掉前挡除雾", "关闭前风窗除雾", "前挡除雾关掉"}},
		{Intent: "defrost.rear.on", Words: []string{"后窗加热", "打开后窗加热", "后窗除霜", "打开后风窗除霜", "后窗起雾了", "后挡起雾了", "后挡风玻璃起雾", "后窗玻璃起雾"}},
		{Intent: "defrost.rear.off", Words: []string{"关闭后窗加热", "关掉后窗加热", "关闭后窗除霜", "后挡加热关掉"}},
		{Intent: "defrost.max.on", Words: []string{"前挡最大除雾", "最大除雾", "前挡风玻璃完全看不清", "全车除雾"}},
		{Intent: "defrost.max.off", Words: []string{"关闭最大除雾", "关掉最大除雾"}},
		{Intent: "recirc.on", Words: []string{"打开内循环", "开内循环", "内循环打开", "内循环开一下", "开一下内循环"}},
		{Intent: "recirc.off", Words: []string{"关闭内循环", "关内循环", "外循环", "打开外循环", "外循环打开", "切到外循环"}},
		{Intent: "steering.on", Words: []string{"打开方向盘加热", "方向盘加热打开", "开方向盘加热", "方向盘冻手", "方向盘加热开一下", "方向盘太冷了"}},
		{Intent: "steering.off", Words: []string{"关闭方向盘加热", "方向盘加热关闭", "关方向盘加热", "关掉方向盘加热", "方向盘加热关掉"}},
		{Intent: "seat.left.heating.on", Words: []string{"打开座椅加热", "座椅加热打开", "开座椅加热", "座椅加热开一下", "座椅加热"}},
		{Intent: "seat.left.heating.off", Words: []string{"关闭座椅加热", "关座椅加热", "关掉座椅加热", "座椅加热关掉", "座椅加热关了"}},
		{Intent: "seat.right.heating.on", Words: []string{"副驾座椅加热", "打开副驾座椅加热", "副驾座椅加热打开", "副驾座椅加热开一下"}},
		{Intent: "seat.right.heating.off", Words: []string{"关闭副驾座椅加热", "关副驾座椅加热", "副驾座椅加热关掉", "副驾座椅加热关了"}},
		{Intent: "seat.left.ventilation.on", Words: []string{"打开座椅通风", "座椅通风", "座椅通风开一下"}},
		{Intent: "seat.left.ventilation.off", Words: []string{"关闭座椅通风", "关座椅通风", "座椅通风关掉"}},
		{Intent: "seat.right.ventilation.on", Words: []string{"副驾座椅通风", "打开副驾座椅通风"}},
		{Intent: "seat.right.ventilation.off", Words: []string{"关闭副驾座椅通风", "副驾座椅通风关掉"}},
		{Intent: "ambient.on", Words: []string{"打开氛围灯", "开氛围灯", "氛围灯打开", "氛围灯开一下", "氛围灯亮起来", "开一下氛围灯"}},
		{Intent: "ambient.off", Words: []string{"关闭氛围灯", "关氛围灯", "氛围灯关闭", "氛围灯光关掉", "氛围灯关掉", "氛围灯灭了"}},
	}
}
func (a *App) serveStatus(addr string) {
	mux := http.NewServeMux()
	mux.HandleFunc("/state", func(w http.ResponseWriter, r *http.Request) {
		a.mu.Lock()
		recent := append([]Event(nil), a.recent...)
		last := a.last
		a.mu.Unlock()
		resp := map[string]any{
			"ok": true, "version": version, "pid": os.Getpid(),
			"hud": a.hudURL, "rules": len(a.rules),
			"uptime_sec": int(time.Since(a.started).Seconds()),
			"last":       last, "recent": recent, "state": a.hudStateString(),
		}
		writeJSON(w, resp)
	})
	mux.HandleFunc("/test", func(w http.ResponseWriter, r *http.Request) {
		text := strings.TrimSpace(r.URL.Query().Get("text"))
		if text == "" && r.Method == http.MethodPost {
			b, _ := io.ReadAll(io.LimitReader(r.Body, 4096))
			text = strings.TrimSpace(string(b))
			text = strings.Trim(text, "\"")
		}
		if text == "" {
			writeJSON(w, map[string]any{"ok": false, "error": "missing text"})
			return
		}
		ev := a.processText(text, "manual")
		writeJSON(w, map[string]any{"ok": strings.HasPrefix(ev.Result, "ok"), "event": ev})
	})
	srv := &http.Server{Addr: addr, Handler: mux, ReadHeaderTimeout: 2 * time.Second}
	if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		a.logger.Printf("status server: %v", err)
	}
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	b, _ := json.MarshalIndent(v, "", "  ")
	_, _ = w.Write(b)
	_, _ = w.Write([]byte("\n"))
}

func (a *App) consume(ctx context.Context, ch <-chan string) {
	var pending string
	var timer *time.Timer
	var timerC <-chan time.Time
	for {
		select {
		case <-ctx.Done():
			return
		case txt := <-ch:
			t := strings.TrimSpace(txt)
			if t == "" {
				continue
			}
			if norm(t) == norm(pending) {
				continue
			}
			pending = t
			if timer != nil {
				timer.Stop()
			}
			timer = time.NewTimer(time.Duration(a.cfg.DebounceMs) * time.Millisecond)
			timerC = timer.C
		case <-timerC:
			if pending != "" {
				a.processText(pending, "voice")
				pending = ""
			}
			timerC = nil
		}
	}
}

func (a *App) processText(raw, source string) Event {
	now := time.Now()
	ev := Event{Time: now.Format("15:04:05.000"), Text: raw, Source: source}
	n := norm(raw)
	a.mu.Lock()
	if t, ok := a.lastSeen[n]; ok && now.Sub(t) < time.Duration(a.cfg.CooldownMs)*time.Millisecond {
		a.mu.Unlock()
		ev.Result = "dedup"
		return ev
	}
	a.lastSeen[n] = now
	a.mu.Unlock()

	m := a.resolve(raw)
	if m.Intent == "" {
		ev.Result = "no-match"
		a.record(ev)
		a.logger.Printf("text=%q no-match", raw)
		return ev
	}
	ev.Intent = m.Intent
	ev.Score = m.Score
	action, result := a.execute(m)
	ev.Action = action
	ev.Result = result
	a.record(ev)
	a.logger.Printf("text=%q -> %s (%s) score=%d result=%s", raw, m.Intent, action, m.Score, result)
	return ev
}

func (a *App) record(ev Event) {
	a.mu.Lock()
	a.last = ev
	a.recent = append(a.recent, ev)
	if len(a.recent) > 30 {
		a.recent = a.recent[len(a.recent)-30:]
	}
	a.mu.Unlock()
}

type matchResult struct {
	Intent string
	Word   string
	Score  int
	Arg    string
}

func (a *App) match(raw string) matchResult {
	t := norm(raw)
	if t == "" {
		return matchResult{}
	}
	stripped := stripPolite(t)
	// pass 1: exact or substring
	var best matchResult
	for _, r := range a.rules {
		for _, w := range r.Words {
			wn := norm(w)
			if wn == "" {
				continue
			}
			score := 0
			if t == wn || stripped == wn {
				score = 1000 + len([]rune(wn))
			} else if strings.Contains(t, wn) {
				score = 800 + len([]rune(wn))*10
			} else if strings.Contains(stripped, wn) {
				score = 790 + len([]rune(wn))*10
			}
			if score > best.Score {
				best = matchResult{Intent: r.Intent, Word: w, Score: score}
			}
		}
	}
	if best.Score > 0 {
		return best
	}
	// pass 2: fuzzy, only if no substring match
	for _, r := range a.rules {
		for _, w := range r.Words {
			wn := norm(w)
			rl, wl := len([]rune(stripped)), len([]rune(wn))
			if rl < 4 || wl < 4 {
				continue
			}
			d := abs(rl - wl)
			if d > 2 {
				continue
			}
			sim := levSim(stripped, wn)
			if sim < 0.72 {
				continue
			}
			score := 500 + int(sim*100)
			if score > best.Score {
				best = matchResult{Intent: r.Intent, Word: w, Score: score}
			}
		}
	}
	if best.Score < 550 {
		return matchResult{}
	}
	return best
}

func (a *App) hudPost(path string) string {
	req, err := http.NewRequest(http.MethodPost, a.hudURL+path, nil)
	if err != nil {
		return "err " + err.Error()
	}
	resp, err := a.client.Do(req)
	if err != nil {
		return "err " + err.Error()
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Sprintf("http %d %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	return "ok"
}

func (a *App) hudState() (map[string]any, error) {
	resp, err := a.client.Get(a.hudURL + "/state")
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("http %d", resp.StatusCode)
	}
	b, _ := io.ReadAll(io.LimitReader(resp.Body, 64*1024))
	var m map[string]any
	if err := json.Unmarshal(b, &m); err != nil {
		return nil, err
	}
	return m, nil
}

func (a *App) hudEffective() (int, error) {
	m, err := a.hudState()
	if err != nil {
		return 0, err
	}
	if v, ok := m["effective"].(float64); ok {
		return clampInt(int(v), 0, 255), nil
	}
	if v, ok := m["level"].(float64); ok && v >= 0 {
		return clampInt(int(v), 0, 255), nil
	}
	return 128, nil
}

func (a *App) hudStateString() string {
	m, err := a.hudState()
	if err != nil {
		return "unreachable: " + err.Error()
	}
	b, _ := json.Marshal(m)
	if len(b) > 400 {
		b = b[:400]
	}
	return string(b)
}

// ---------- listeners ----------

func (a *App) runRSISubscribe(ctx context.Context, ch chan<- string) error {
	if _, err := os.Stat(a.rsiBin); err != nil {
		return fmt.Errorf("missing %s", a.rsiBin)
	}
	cctx, cancel := context.WithCancel(ctx)
	defer cancel()
	cmd := exec.CommandContext(cctx, a.rsiBin, "--interval", "500", "--autoSubscribe", "--pretty", "/sdsandroid/engine2dm")
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	var errBuf bytes.Buffer
	cmd.Stderr = io.MultiWriter(os.Stderr, &errBuf)
	if err := cmd.Start(); err != nil {
		return err
	}
	start := time.Now()
	frames := make(chan map[string]any, 16)
	go parseJSONFrames(stdout, frames)
	go func() {
		for f := range frames {
			if time.Since(start) < 1200*time.Millisecond {
				continue // ignore initial stale snapshot
			}
			if t := extractText(f); t != "" {
				select {
				case ch <- t:
				case <-cctx.Done():
					return
				}
			}
		}
	}()
	err = cmd.Wait()
	if err != nil && ctx.Err() == nil {
		return fmt.Errorf("%v: %s", err, strings.TrimSpace(errBuf.String()))
	}
	return err
}

func (a *App) runPoll(ctx context.Context, ch chan<- string) {
	base := ""
	tick := time.NewTicker(120 * time.Millisecond)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
		if base == "" {
			b, err := a.resolveSDS()
			if err != nil {
				continue
			}
			base = b
		}
		req, _ := http.NewRequestWithContext(ctx, http.MethodGet, base+"/sdsandroid/engine2dm/", nil)
		resp, err := a.client.Do(req)
		if err != nil {
			base = ""
			continue
		}
		body, _ := io.ReadAll(io.LimitReader(resp.Body, 256*1024))
		resp.Body.Close()
		if resp.StatusCode != 200 {
			base = ""
			continue
		}
		var v map[string]any
		if json.Unmarshal(body, &v) != nil {
			continue
		}
		t := extractText(v)
		if t == "" {
			continue
		}
		n := norm(t)
		a.mu.Lock()
		changed := n != a.lastPoll
		a.lastPoll = n
		a.mu.Unlock()
		if changed {
			select {
			case ch <- t:
			case <-ctx.Done():
				return
			}
		}
	}
}

func (a *App) resolveSDS() (string, error) {
	resp, err := a.client.Get(a.regURL + "/?name=sds")
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(io.LimitReader(resp.Body, 64*1024))
	var v struct {
		Data []struct {
			URI string `json:"uri"`
		} `json:"data"`
	}
	if err := json.Unmarshal(b, &v); err != nil || len(v.Data) == 0 {
		return "", fmt.Errorf("sds service not found")
	}
	u := strings.TrimRight(v.Data[0].URI, "/")
	u = strings.TrimSuffix(u, "/sds")
	if i := strings.Index(u, "/sds"); i > 8 {
		u = u[:i]
	}
	if !strings.HasPrefix(u, "http") {
		return "", fmt.Errorf("bad sds uri %q", v.Data[0].URI)
	}
	return u, nil
}

// ---------- parsing ----------

func parseJSONFrames(r io.Reader, out chan<- map[string]any) {
	defer close(out)
	br := bufio.NewReaderSize(r, 256*1024)
	var buf strings.Builder
	depth := 0
	inStr := false
	esc := false
	for {
		line, err := br.ReadString('\n')
		if len(line) > 0 {
			if depth == 0 && !strings.HasPrefix(strings.TrimSpace(line), "{") {
				// keep non-json noise out; still allow '{' later on the line
				if !strings.Contains(line, "{") {
					if err != nil {
						return
					}
					continue
				}
			}
			buf.WriteString(line)
			for _, r := range line {
				if inStr {
					if esc {
						esc = false
					} else if r == '\\' {
						esc = true
					} else if r == '"' {
						inStr = false
					}
					continue
				}
				switch r {
				case '"':
					inStr = true
				case '{':
					depth++
				case '}':
					depth--
					if depth == 0 {
						s := strings.TrimSpace(buf.String())
						buf.Reset()
						if i := strings.Index(s, "{"); i >= 0 {
							s = s[i:]
						}
						var m map[string]any
						if json.Unmarshal([]byte(s), &m) == nil {
							out <- m
						}
					}
				}
			}
			if depth == 0 && !inStr {
				buf.Reset()
			}
		}
		if err != nil {
			return
		}
	}
}

func extractText(v any) string { return extractTextDepth(v, 0) }

func extractTextDepth(v any, depth int) string {
	if depth > 8 || v == nil {
		return ""
	}
	switch x := v.(type) {
	case map[string]any:
		if s, ok := x["normal_text"].(string); ok && strings.TrimSpace(s) != "" {
			return strings.TrimSpace(s)
		}
		for _, k := range []string{"engineToDM", "Msg", "engineToDMStr"} {
			if s, ok := x[k].(string); ok && strings.TrimSpace(s) != "" {
				var inner any
				if json.Unmarshal([]byte(s), &inner) == nil {
					if t := extractTextDepth(inner, depth+1); t != "" {
						return t
					}
				}
			}
		}
		for _, v := range x {
			if t := extractTextDepth(v, depth+1); t != "" {
				return t
			}
		}
	case []any:
		for _, it := range x {
			if t := extractTextDepth(it, depth+1); t != "" {
				return t
			}
		}
	}
	return ""
}

// ---------- matching helpers ----------

func norm(s string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(strings.TrimSpace(s)) {
		if unicode.IsSpace(r) || unicode.IsPunct(r) || unicode.IsSymbol(r) {
			continue
		}
		b.WriteRune(r)
	}
	return b.String()
}

func stripPolite(s string) string {
	prefixes := []string{"你好大众", "你好", "大众", "请", "帮我", "麻烦", "给我", "能不能", "可以", "把"}
	changed := true
	for changed {
		changed = false
		for _, p := range prefixes {
			if strings.HasPrefix(s, p) && len([]rune(s)) > len([]rune(p))+1 {
				s = strings.TrimPrefix(s, p)
				changed = true
			}
		}
	}
	return s
}

func levSim(a, b string) float64 {
	ra, rb := []rune(a), []rune(b)
	n, m := len(ra), len(rb)
	if n == 0 || m == 0 {
		return 0
	}
	prev := make([]int, m+1)
	cur := make([]int, m+1)
	for j := 0; j <= m; j++ {
		prev[j] = j
	}
	for i := 1; i <= n; i++ {
		cur[0] = i
		for j := 1; j <= m; j++ {
			cost := 1
			if ra[i-1] == rb[j-1] {
				cost = 0
			}
			cur[j] = min3(cur[j-1]+1, prev[j]+1, prev[j-1]+cost)
		}
		prev, cur = cur, prev
	}
	maxLen := n
	if m > maxLen {
		maxLen = m
	}
	return 1.0 - float64(prev[m])/float64(maxLen)
}

func min3(a, b, c int) int {
	if b < a {
		a = b
	}
	if c < a {
		a = c
	}
	return a
}

func abs(x int) int {
	if x < 0 {
		return -x
	}
	return x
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

func rotateLog(path string, max int64) {
	if st, err := os.Stat(path); err == nil && st.Size() > max {
		_ = os.Rename(path, path+".1")
	}
}

func isAlive(pid int) bool {
	return syscall.Kill(pid, 0) == nil
}
