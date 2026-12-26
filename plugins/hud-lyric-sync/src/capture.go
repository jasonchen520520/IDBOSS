package main

// capture.go —— 抓屏识灯模块（由 hud-traffic-light-hud 0.1.12 并入，0.2.0 起内置于 hud_daemon）
// 每 HUD_CAPTURE_INTERVAL_MS（默认 400ms）截一次中控屏，识别灯色与白色读秒；
// 结果不落盘、不额外起进程，直接写进 daemon 状态，由 compose()/renderBitmap() 画到 HUD。
// 截图只写内存盘 /dev/shm，同一文件名覆盖，解码后立刻删；启动、每约 10 秒、退出各扫一遍残留。

import (
	"bytes"
	"fmt"
	"image"
	"image/draw"
	_ "image/jpeg"
	_ "image/png"
	"math"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync/atomic"
	"syscall"
	"time"
)

type Light struct {
	Color string
	Sec   int
	X, Y  int
	R     int
	score float64
}

// roiRect parses HUD_CAPTURE_ROI="x,y,w,h" into a search region.
func roiRect() image.Rectangle {
	s := strings.TrimSpace(os.Getenv("HUD_CAPTURE_ROI"))
	if s == "" {
		return image.Rectangle{}
	}
	parts := strings.Split(s, ",")
	if len(parts) != 4 {
		return image.Rectangle{}
	}
	n := make([]int, 4)
	for i, p := range parts {
		v, err := strconv.Atoi(strings.TrimSpace(p))
		if err != nil || v < 0 {
			return image.Rectangle{}
		}
		n[i] = v
	}
	if n[2] <= 0 || n[3] <= 0 {
		return image.Rectangle{}
	}
	return image.Rect(n[0], n[1], n[0]+n[2], n[1]+n[3])
}

type rgbImg struct {
	pix  []uint8
	w, h int
}

func loadRGBA(path string) (*rgbImg, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	img, _, err := image.Decode(f)
	if err != nil {
		return nil, err
	}
	b := img.Bounds()
	rgba := image.NewRGBA(image.Rect(0, 0, b.Dx(), b.Dy()))
	draw.Draw(rgba, rgba.Bounds(), img, b.Min, draw.Src)
	return &rgbImg{pix: rgba.Pix, w: b.Dx(), h: b.Dy()}, nil
}

func (im *rgbImg) rgb(x, y int) (int, int, int) {
	i := (y*im.w + x) * 4
	return int(im.pix[i]), int(im.pix[i+1]), int(im.pix[i+2])
}

func colorMask(r, g, b int) byte {
	// Filled traffic-light discs: red / green / yellow. Strict enough to
	// reject grey map tiles, white roads and thin green route lines.
	switch {
	case r >= 135 && r-g >= 55 && r-b >= 55 && r >= g*3/2 && r >= b*3/2:
		return 1
	case g >= 105 && g-r >= 26 && g-b >= 50 && g >= r*5/4 && b <= g*3/5:
		return 2
	case r >= 170 && g >= 125 && b <= 115 && r-b >= 85 && g-b >= 50 && r-g <= 95:
		return 3
	}
	return 0
}

func colorName(c byte) string {
	switch c {
	case 1:
		return "red"
	case 2:
		return "green"
	case 3:
		return "yellow"
	}
	return ""
}

// isWhite returns true for the white digits inside a traffic-light disc.
func isWhite(r, g, b int) bool {
	mx, mn := r, r
	if g > mx {
		mx = g
	}
	if b > mx {
		mx = b
	}
	if g < mn {
		mn = g
	}
	if b < mn {
		mn = b
	}
	return mn >= 195 && mx-mn <= 42
}

type component struct {
	area                   int
	minX, maxX, minY, maxY int
}

func detectLights(im *rgbImg, roi image.Rectangle) []Light {
	if roi.Empty() {
		roi = image.Rect(0, 0, im.w, im.h)
	}
	roi = roi.Intersect(image.Rect(0, 0, im.w, im.h))
	if roi.Empty() {
		return nil
	}
	rw, rh := roi.Dx(), roi.Dy()
	visited := make([]bool, rw*rh)
	seenColor := make([]byte, rw*rh)
	stack := make([]int, 0, 4096)
	var cands []Light

	for yy := 0; yy < rh; yy++ {
		for xx := 0; xx < rw; xx++ {
			idx := yy*rw + xx
			if visited[idx] {
				continue
			}
			r, g, b := im.rgb(roi.Min.X+xx, roi.Min.Y+yy)
			c := colorMask(r, g, b)
			if c == 0 {
				visited[idx] = true
				continue
			}
			// Flood fill this colored blob.
			stack = stack[:0]
			stack = append(stack, idx)
			visited[idx] = true
			seenColor[idx] = c
			comp := component{area: 0, minX: xx, maxX: xx, minY: yy, maxY: yy}
			for len(stack) > 0 {
				cur := stack[len(stack)-1]
				stack = stack[:len(stack)-1]
				cx, cy := cur%rw, cur/rw
				comp.area++
				if cx < comp.minX {
					comp.minX = cx
				}
				if cx > comp.maxX {
					comp.maxX = cx
				}
				if cy < comp.minY {
					comp.minY = cy
				}
				if cy > comp.maxY {
					comp.maxY = cy
				}
				for _, d := range [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
					nx, ny := cx+d[0], cy+d[1]
					if nx < 0 || ny < 0 || nx >= rw || ny >= rh {
						continue
					}
					ni := ny*rw + nx
					if visited[ni] {
						continue
					}
					// Allow mask color to be same or adjacent family (anti-alias).
					nr, ng, nb := im.rgb(roi.Min.X+nx, roi.Min.Y+ny)
					nc := colorMask(nr, ng, nb)
					if nc != c {
						continue
					}
					visited[ni] = true
					seenColor[ni] = c
					stack = append(stack, ni)
				}
			}
			if comp.area < 80 {
				continue
			}
			w := comp.maxX - comp.minX + 1
			h := comp.maxY - comp.minY + 1
			if w < 14 || h < 14 || w > 150 || h > 150 {
				continue
			}
			ar := float64(w) / float64(h)
			if ar < 0.68 || ar > 1.48 {
				continue
			}
			fill := float64(comp.area) / float64(w*h)
			if fill < 0.38 || fill > 0.92 {
				continue
			}
			bx := roi.Min.X + (comp.minX+comp.maxX)/2
			by := roi.Min.Y + (comp.minY+comp.maxY)/2
			rad := (w + h) / 4

			// Find white digit pixels inside the disc.
			sec, whiteRatio, ok := readDigits(im, bx, by, rad)
			if !ok || sec < 0 || sec > 999 {
				continue
			}
			if whiteRatio < 0.015 || whiteRatio > 0.55 {
				continue
			}
			// Circularity score: filled disc close to pi*r^2; prefer larger,
			// crisper digits.
			circ := float64(comp.area) / (math.Pi * float64(rad) * float64(rad))
			if circ > 1.15 {
				circ = 1.15
			}
			score := circ*2.0 + float64(rad)/100.0
			if sec >= 1 {
				score += 0.5
			}
			cands = append(cands, Light{Color: colorName(c), Sec: sec, X: bx, Y: by, R: rad, score: score})
		}
	}
	// Sort descending by score (small slice, simple insertion sort).
	for i := 1; i < len(cands); i++ {
		for j := i; j > 0 && cands[j].score > cands[j-1].score; j-- {
			cands[j], cands[j-1] = cands[j-1], cands[j]
		}
	}
	return cands
}

// readDigits extracts the white digits inside a colored disc and OCRs them.
// Returns the parsed number and white-pixel ratio inside the disc.
func readDigits(im *rgbImg, cx, cy, rad int) (int, float64, bool) {
	innerR := int(float64(rad) * 0.74)
	if innerR < 5 {
		return 0, 0, false
	}
	x0, x1 := cx-innerR, cx+innerR
	y0, y1 := cy-innerR, cy+innerR
	if x0 < 0 {
		x0 = 0
	}
	if y0 < 0 {
		y0 = 0
	}
	if x1 >= im.w {
		x1 = im.w - 1
	}
	if y1 >= im.h {
		y1 = im.h - 1
	}
	if x1 <= x0 || y1 <= y0 {
		return 0, 0, false
	}
	mw, mh := x1-x0+1, y1-y0+1
	mask := make([]bool, mw*mh)
	whiteCount := 0
	for y := y0; y <= y1; y++ {
		for x := x0; x <= x1; x++ {
			dx, dy := x-cx, y-cy
			if dx*dx+dy*dy > innerR*innerR {
				continue
			}
			r, g, b := im.rgb(x, y)
			if isWhite(r, g, b) {
				mask[(y-y0)*mw+(x-x0)] = true
				whiteCount++
			}
		}
	}
	discArea := math.Pi * float64(innerR) * float64(innerR)
	whiteRatio := float64(whiteCount) / discArea
	if whiteCount < 10 {
		return 0, whiteRatio, false
	}

	// Connected components of white pixels (8-neighbor).
	vis := make([]bool, len(mask))
	var boxes []component
	stack := make([]int, 0, 256)
	for i := 0; i < len(mask); i++ {
		if !mask[i] || vis[i] {
			continue
		}
		stack = stack[:0]
		stack = append(stack, i)
		vis[i] = true
		comp := component{minX: mw, minY: mh, maxX: -1, maxY: -1}
		for len(stack) > 0 {
			cur := stack[len(stack)-1]
			stack = stack[:len(stack)-1]
			x, y := cur%mw, cur/mw
			comp.area++
			if x < comp.minX {
				comp.minX = x
			}
			if x > comp.maxX {
				comp.maxX = x
			}
			if y < comp.minY {
				comp.minY = y
			}
			if y > comp.maxY {
				comp.maxY = y
			}
			for dy := -1; dy <= 1; dy++ {
				for dx := -1; dx <= 1; dx++ {
					if dx == 0 && dy == 0 {
						continue
					}
					nx, ny := x+dx, y+dy
					if nx < 0 || ny < 0 || nx >= mw || ny >= mh {
						continue
					}
					ni := ny*mw + nx
					if mask[ni] && !vis[ni] {
						vis[ni] = true
						stack = append(stack, ni)
					}
				}
			}
		}
		boxes = append(boxes, comp)
	}
	if len(boxes) == 0 {
		return 0, whiteRatio, false
	}
	// Filter noise: keep components tall enough to be digits.
	maxH := 0
	for _, b := range boxes {
		h := b.maxY - b.minY + 1
		if h > maxH {
			maxH = h
		}
	}
	var digits []component
	for _, b := range boxes {
		h := b.maxY - b.minY + 1
		w := b.maxX - b.minX + 1
		if h < int(float64(maxH)*0.45) || h < 5 {
			continue
		}
		if float64(w) > float64(h)*1.35 {
			continue
		}
		if b.area < 6 {
			continue
		}
		digits = append(digits, b)
	}
	if len(digits) == 0 {
		return 0, whiteRatio, false
	}
	// Sort by left x.
	for i := 1; i < len(digits); i++ {
		for j := i; j > 0 && digits[j].minX < digits[j-1].minX; j-- {
			digits[j], digits[j-1] = digits[j-1], digits[j]
		}
	}
	// Merge boxes that overlap heavily in x (e.g. anti-aliased fragments).
	var merged []component
	for _, b := range digits {
		if len(merged) == 0 {
			merged = append(merged, b)
			continue
		}
		p := &merged[len(merged)-1]
		ox := minInt(p.maxX, b.maxX) - maxInt(p.minX, b.minX) + 1
		minW := minInt(p.maxX-p.minX+1, b.maxX-b.minX+1)
		if ox > 0 && float64(ox) > float64(minW)*0.7 {
			if b.minX < p.minX {
				p.minX = b.minX
			}
			if b.maxX > p.maxX {
				p.maxX = b.maxX
			}
			if b.minY < p.minY {
				p.minY = b.minY
			}
			if b.maxY > p.maxY {
				p.maxY = b.maxY
			}
			p.area += b.area
		} else {
			merged = append(merged, b)
		}
	}
	if len(merged) > 3 {
		// Keep the three largest/tallest components.
		for i := 1; i < len(merged); i++ {
			for j := i; j > 0 && merged[j].area > merged[j-1].area; j-- {
				merged[j], merged[j-1] = merged[j-1], merged[j]
			}
		}
		merged = merged[:3]
		for i := 1; i < len(merged); i++ {
			for j := i; j > 0 && merged[j].minX < merged[j-1].minX; j-- {
				merged[j], merged[j-1] = merged[j-1], merged[j]
			}
		}
	}
	if len(merged) == 0 || len(merged) > 3 {
		return 0, whiteRatio, false
	}

	// OCR each digit box.
	val := 0
	for _, b := range merged {
		d, ok := classifyDigit(mask, mw, mh, b)
		if !ok {
			return 0, whiteRatio, false
		}
		val = val*10 + d
	}
	return val, whiteRatio, true
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}
func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

// ---------------- 截屏落盘保护 ----------------
// 原则：截图只存内存盘，同一文件名覆盖写；每帧解完立刻删；
// 启动、每 N 帧、退出各扫一遍残留；内存盘余量不足时自动清场并暂停抓屏。
const capFilePrefix = "hud_light_cap"

func shmDir() string { return "/dev/shm" }

// sweepFrames 删除 /dev/shm 下所有本程序可能留下的截图文件（保留锁文件）。
func sweepFrames() int {
	d := shmDir()
	ents, err := os.ReadDir(d)
	if err != nil {
		return 0
	}
	n := 0
	for _, e := range ents {
		name := e.Name()
		if !strings.HasPrefix(name, capFilePrefix) && !strings.HasPrefix(name, "hud_cap_") {
			continue
		}
		if strings.HasSuffix(name, ".lock") {
			continue
		}
		if err := os.Remove(d + "/" + name); err == nil {
			n++
		}
	}
	return n
}

// shmAvailMB 返回 /dev/shm 可用与总量（MB）。失败返回 -1。
func shmAvailMB() (int, int) {
	var st syscall.Statfs_t
	if err := syscall.Statfs(shmDir(), &st); err != nil {
		return -1, -1
	}
	bs := uint64(st.Bsize)
	return int(uint64(st.Bavail) * bs / 1048576), int(uint64(st.Blocks) * bs / 1048576)
}

// ---------------- 抓屏主循环 ----------------

// setLightFromCapture 只在「当前没灯 / 灯已过期 / 当前灯也是抓屏来的」时才写入，
// 避免抓屏把导航接口送来的灯顶掉。
func setLightFromCapture(col string, sec int) {
	now := nowMs()
	mu.Lock()
	defer mu.Unlock()
	if len(state.Lights) > 0 {
		l := state.Lights[0]
		if l.Src != "" && l.Src != "capture" && l.TS > 0 && now-l.TS <= int64(lightTTL/time.Millisecond) {
			return
		}
	}
	state.Lights = []lightState{{Color: col, Sec: sec, TS: now, Src: "capture"}}
}

// clearLightFromCapture 只清抓屏自己放上去的灯（或已经过期的灯）。
func clearLightFromCapture() {
	now := nowMs()
	mu.Lock()
	defer mu.Unlock()
	if len(state.Lights) == 0 {
		return
	}
	l := state.Lights[0]
	if l.Src == "capture" || (l.TS > 0 && now-l.TS > int64(lightTTL/time.Millisecond)) {
		state.Lights = []lightState{}
	}
}

// captureLoop 是抓屏识灯的主循环。HUD_CAPTURE=0 可整体关掉（默认开）。
func captureLoop() {
	if env("HUD_CAPTURE", "1") != "1" {
		fmt.Println("capture: disabled (HUD_CAPTURE=0)")
		return
	}
	tmp := env("HUD_CAPTURE_TMP", "/dev/shm/hud_light_cap.png")
	baseInterval := time.Duration(envInt("HUD_CAPTURE_INTERVAL_MS", 600)) * time.Millisecond
	interval := baseInterval
	// 连续 HUD_CAPTURE_IDLE_FRAMES 帧（默认 30，约 18 秒）看不到灯 → 间隔翻倍到 IDLE_MS（默认 1200ms）；
	// 一看到灯立刻回到正常间隔。这样不长眼的时段几乎不占 CPU，不会让车机一卡一卡。
	idleFrames := envInt("HUD_CAPTURE_IDLE_FRAMES", 30)
	idleInterval := time.Duration(envInt("HUD_CAPTURE_IDLE_MS", 1200)) * time.Millisecond
	if idleInterval < baseInterval {
		idleInterval = baseInterval
	}
	sawNone := 0
	// 导航门控：接口在本车可用时，只有真在导航才抓屏；接口不可用则放行（fail-open）。
	gate := env("HUD_CAPTURE_NAV_GATE", "1") == "1"
	gateIdleMs := int64(envInt("HUD_CAPTURE_NAV_IDLE_MS", 90000))
	clearMS := envInt("HUD_CAPTURE_CLEAR_MS", 1500)
	cmdTpl := env("HUD_CAPTURE_CMD", "LayerManagerControl dump screen 0 to %s")
	debug := env("HUD_CAPTURE_DEBUG", "0") == "1"
	// 0.2.1 防拉爆：开机先等 HMI/AR 起稳再抓；单帧耗时超过设定间隔就自动放慢，
	// 最慢 HUD_CAPTURE_MAX_MS（默认 2000ms），车机忙时宁可少抓也不抢 CPU。
	warmup := time.Duration(envInt("HUD_CAPTURE_WARMUP_MS", 5000)) * time.Millisecond
	maxInterval := time.Duration(envInt("HUD_CAPTURE_MAX_MS", 2000)) * time.Millisecond
	if warmup > 0 {
		time.Sleep(warmup)
	}

	lockPath := tmp + ".lock"
	lock, err := os.OpenFile(lockPath, os.O_CREATE|os.O_RDWR, 0644)
	if err != nil {
		fmt.Fprintf(os.Stderr, "capture: open lock: %v\n", err)
		return
	}
	defer lock.Close()

	cleanup := func() {
		os.Remove(tmp)
		os.Remove(tmp + ".tmp")
		sweepFrames()
	}
	cleanup()
	defer cleanup()
	if free, total := shmAvailMB(); free >= 0 {
		fmt.Printf("capture: on, shm %dMB free / %dMB total, 截图不落盘\n", free, total)
	} else {
		fmt.Println("capture: on, 截图不落盘")
	}

	frames, errStreak := 0, 0
	lastOK := time.Time{}
	noDetectSince := time.Time{}
	for {
		// 每 25 帧（约 10 秒）巡检：清残留 + 看内存盘余量。
		if frames%25 == 0 {
			sweepFrames()
			if free, _ := shmAvailMB(); free >= 0 && free < 8 {
				cleanup()
				if frames%2000 == 0 { // 约 13 分钟才打一次，避免日志本身把盘撑大
					fmt.Fprintf(os.Stderr, "capture: shm low (%dMB free), 已清图并暂停 2s\n", free)
				}
				time.Sleep(2 * time.Second)
			}
		}
		frames++

		mu.Lock()
		on := state.Enabled
		mu.Unlock()
		if !on {
			time.Sleep(interval)
			continue
		}
		if gate {
			now := time.Now().UnixNano() / int64(time.Millisecond)
			okMs := atomic.LoadInt64(&navProbeOkMs)
			if okMs > 0 && now-okMs < 60000 {
				if actMs := atomic.LoadInt64(&navActiveMs); actMs == 0 || now-actMs > gateIdleMs {
					time.Sleep(2 * time.Second) // 没在导航：不抓，几乎零占用
					continue
				}
			}
		}

		cleanup()
		tStart := time.Now()
		// 截屏进程本身降优先级（nice 19），让原厂 HMI / 导航先跑
		cmd := exec.Command("nice", "-n", "19", "sh", "-c", fmt.Sprintf(cmdTpl, tmp))
		cmd.Env = append(os.Environ(), "XDG_RUNTIME_DIR="+env("XDG_RUNTIME_DIR", "/run/platform/weston"))
		var stderr bytes.Buffer
		cmd.Stderr = &stderr
		if err := cmd.Run(); err != nil {
			errStreak++
			if debug {
				fmt.Fprintf(os.Stderr, "capture err: %v %s\n", err, strings.TrimSpace(stderr.String()))
			}
			cleanup()
			if errStreak >= 10 {
				time.Sleep(3 * time.Second)
				errStreak = 0
				continue
			}
			time.Sleep(interval)
			continue
		}
		errStreak = 0

		im, err := loadRGBA(tmp)
		cleanup() // 解码进内存后立刻删图
		if err != nil {
			if debug {
				fmt.Fprintf(os.Stderr, "decode err: %v\n", err)
			}
			time.Sleep(interval)
			continue
		}

		ls := detectLights(im, roiRect())
		// 自适应：这一轮从截屏到识别超过 1.5 倍设定间隔，就把间隔翻倍（有上限）。
		if cost := time.Since(tStart); cost > interval*3/2 && interval < maxInterval {
			interval *= 2
			if interval > maxInterval {
				interval = maxInterval
			}
			if debug {
				fmt.Printf("capture: 单帧耗时 %v，间隔放宽到 %v\n", cost, interval)
			}
		}
		if len(ls) > 0 {
			l := ls[0]
			if debug {
				fmt.Printf("%s capture %s %d (%d,%d) r=%d score=%.2f\n", time.Now().Format("15:04:05.000"), l.Color, l.Sec, l.X, l.Y, l.R, l.score)
			}
			setLightFromCapture(l.Color, l.Sec)
			lastOK = time.Now()
			noDetectSince = time.Time{}
			sawNone = 0
			interval = baseInterval
		} else {
			sawNone++
			if sawNone >= idleFrames && interval < idleInterval {
				interval = idleInterval
			}
			if noDetectSince.IsZero() {
				noDetectSince = time.Now()
			}
			if !lastOK.IsZero() && time.Since(lastOK) >= time.Duration(clearMS)*time.Millisecond &&
				time.Since(noDetectSince) >= time.Duration(clearMS)*time.Millisecond {
				clearLightFromCapture()
				lastOK = time.Time{}
				noDetectSince = time.Time{}
			}
		}
		time.Sleep(interval)
	}
}
