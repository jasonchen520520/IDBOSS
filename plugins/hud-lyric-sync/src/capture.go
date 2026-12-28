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

// waitCaptureFile 等 LayerManagerControl 异步写完整 PNG。
// 实车实测该命令返回 rc=0 时文件还没落出来，约 200ms 后才由 weston 写完；
// 不等待就会每次立刻 loadRGBA 报 no such file，导致红绿灯永远识别不到。
func waitCaptureFile(path string, timeout time.Duration) error {
	deadline := time.Now().Add(timeout)
	var tail [12]byte
	for {
		if fi, err := os.Stat(path); err == nil && fi.Size() >= 32 {
			if f, err := os.Open(path); err == nil {
				n, _ := f.ReadAt(tail[:], fi.Size()-12)
				f.Close()
				if n == 12 && bytes.Equal(tail[4:8], []byte("IEND")) {
					return nil
				}
			}
		}
		if time.Now().After(deadline) {
			return fmt.Errorf("screenshot not ready: %s", path)
		}
		time.Sleep(30 * time.Millisecond)
	}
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
	case g >= 130 && g-r >= 45 && g-b >= 25 && g >= r*3/2 && b <= g*95/100:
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
	gray := (r*299 + g*587 + b*114) / 1000
	return mn >= 90 && mx-mn <= 160 && gray >= 110
}

// HUD_CAPTURE_DEBUG=2 时逐候选打印淘汰原因（现场排查专用，平时不开）。
func dbgLightOn() bool { return os.Getenv("HUD_CAPTURE_DEBUG") == "2" }

func dbgLight(f string, a ...interface{}) {
	if os.Getenv("HUD_CAPTURE_DEBUG") == "2" {
		fmt.Fprintf(os.Stderr, "dbg: "+f+"\n", a...)
	}
}

type component struct {
	area                   int
	minX, maxX, minY, maxY int
}

func detectLights(im *rgbImg, roi image.Rectangle) []Light {
	if roi.Empty() {
		// 默认搜索区排除屏幕最底部任务栏：CarLife 底部应用图标的绿色圆底
		// 会被误认成绿色读秒灯。
		roi = image.Rect(0, 0, im.w, im.h*88/100)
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
				dbgLight("skip small area %d", comp.area)
				continue
			}
			w := comp.maxX - comp.minX + 1
			h := comp.maxY - comp.minY + 1
			if w < 12 || h < 12 || w > 150 || h > 150 {
				dbgLight("skip wh %dx%d", w, h)
				continue
			}
			ar := float64(w) / float64(h)
			if ar < 0.68 || ar > 1.48 {
				dbgLight("skip ar %.2f (%dx%d)", ar, w, h)
				continue
			}
			fill := float64(comp.area) / float64(w*h)
			if fill < 0.20 || fill > 0.92 {
				dbgLight("skip fill %.2f (%dx%d)", fill, w, h)
				continue
			}
			bx := roi.Min.X + (comp.minX+comp.maxX)/2
			by := roi.Min.Y + (comp.minY+comp.maxY)/2
			rad := (w + h) / 4

			// 样式一：白字嵌在彩色圆盘内部（仪表盘、部分导航圆盘）。
			sec, whiteRatio, ok := readDigits(im, bx, by, rad)
			style := 1
			straight := false
			if !ok || sec < 0 || sec > 999 || whiteRatio < 0.015 || whiteRatio > 0.55 {
				ok = false
				// 样式三：高德 CarLife 深色圆角红绿灯牌，彩色圆里是方向箭头，
				// 读秒白字在箭头正下方（可能左右两根箭头各带一个读秒）。
				// 先试这种，避免紧挨着的右箭头数字被当成“右侧读秒”。
				// 圆内白底占比过高的是路牌/图标（如红圈白底禁停牌），直接跳过。
				if whiteRatio <= 0.55 {
					if s3, ok3 := readDigitsBelow(im, bx, by, rad); ok3 {
						sec, ok = s3, true
						style = 3
						straight = arrowIsStraight(im, bx, by, rad)
					}
				}
			}
			if !ok {
				// 样式二：高德/CarPlay 导航的深色胶囊，白字在彩色圆点右侧。
				s2, _, ok2 := readDigitsRight(im, bx, by, rad)
				if ok2 {
					sec, ok = s2, true
					style = 2
					straight = arrowIsStraight(im, bx, by, rad)
				}
			}
			if !ok {
				dbgLight("blob %dx%d at (%d,%d) rad=%d: 圆内、右侧、正下方都没有可用读秒", w, h, bx, by, rad)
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
			if style == 2 {
				score += 1.5 // 深色胶囊（圆内箭头+右侧读秒）就是当前路口的近灯，优先显示
				if straight {
					score += 1.0
				}
			}
			if style == 3 {
				score += 1.0 // 深色牌+圆内箭头+下方数字三要素齐全，可信度更高
				if straight {
					score += 1.5 // 多方向箭头牌优先取直行读秒
				}
			}
			dbgLight("hit style=%d %s sec=%d at(%d,%d) rad=%d straight=%v score=%.2f", style, colorName(c), sec, bx, by, rad, straight, score)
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
// digitsFromMask 把白像素 mask 解析成数字盒（从左到右、已合并抗锯齿碎片）。
// mask 的坐标原点就是 mw/mh，与 readDigits / readDigitsRight 各自建的窗口对应。
func digitsFromMask(mask []bool, mw, mh int) []component {
	var boxes []component
	vis := make([]bool, len(mask))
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
		return nil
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
		return nil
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

	if len(merged) == 0 {
		return nil
	}
	return merged
}

// boxesToNumber 把数字盒逐位分类拼成整数；任一位认不出就整体失败。
func boxesToNumber(mask []bool, mw, mh int, merged []component) (int, bool) {
	if len(merged) == 0 || len(merged) > 3 {
		return 0, false
	}
	val := 0
	for _, b := range merged {
		d, ok := classifyDigit(mask, mw, mh, b)
		if !ok {
			return 0, false
		}
		val = val*10 + d
	}
	return val, true
}

// readDigitsRight 读“高德/CarPlay 导航”那种样式：深色胶囊里，白字在彩色圆点右侧而不是圆点内部。
// 只在圆点右侧一条窄带里找，并强制“紧贴 + 同高 + 与圆心对齐”，避免把路名、距离等白字误当读秒。
func readDigitsRight(im *rgbImg, cx, cy, rad int) (int, float64, bool) {
	if rad < 5 {
		return 0, 0, false
	}
	x0, x1 := cx+rad*3/4, cx+rad*37/10
	y0, y1 := cy-rad*4/5, cy+rad*4/5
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
	// 高德读秒胶囊是深底白字：用窗口自身亮度中位数当背景，只有明显更亮且不偏色的像素才算字。
	// 否则浅色地图底会被当成白字，数字和背景连成一片，反而读不出来。
	var hist [256]int
	for y := y0; y <= y1; y++ {
		for x := x0; x <= x1; x++ {
			r, g, b := im.rgb(x, y)
			hist[(r*299+g*587+b*114)/1000]++
		}
	}
	bg, cum, total := 0, 0, mw*mh
	for g := 0; g < 256; g++ {
		cum += hist[g]
		if cum*2 >= total {
			bg = g
			break
		}
	}
	// 读秒数字必须在深色胶囊/牌底上；浅色地图底直接排除，防止把地图白字当读秒。
	if bg > 110 {
		dbgLight("R win(%d,%d)-(%d,%d) bg=%d 非深底", x0, y0, x1, y1, bg)
		return 0, 0, false
	}
	thr := bg + 70
	if thr < 180 {
		thr = 180
	}
	mask := make([]bool, mw*mh)
	white := 0
	// 窗口最外 2px 一律不用：那是窗口自己裁出来的边，常带着胶囊外的浅色地图底。
	for y := y0; y <= y1; y++ {
		for x := x0; x <= x1; x++ {
			ex, ey := x-x0, y-y0
			if ex < 2 || ey < 2 || ex >= mw-2 || ey >= mh-2 {
				continue
			}
			r, g, b := im.rgb(x, y)
			gray := (r*299 + g*587 + b*114) / 1000
			mx, mn := maxInt(r, maxInt(g, b)), minInt(r, minInt(g, b))
			if gray >= thr && mx-mn <= 80 {
				mask[ey*mw+ex] = true
				white++
			}
		}
	}
	if white < 8 {
		dbgLight("R win(%d,%d)-(%d,%d) white=%d 太少", x0, y0, x1, y1, white)
		return 0, 0, false
	}
	boxes := digitsFromMask(closeMask2D(mask, mw, mh, 1), mw, mh)
	if dbgLightOn() && len(boxes) > 0 {
		var sb strings.Builder
		for _, b := range boxes {
			fmt.Fprintf(&sb, " [%d,%d-%d,%d]", b.minX, b.minY, b.maxX, b.maxY)
		}
		dbgLight("R win(%d,%d) %dx%d rad=%d white=%d boxes=%d%s", x0, y0, mw, mh, rad, white, len(boxes), sb.String())
	}
	if len(boxes) == 0 || len(boxes) > 2 { // 读秒只可能是 1~2 位
		return 0, 0, false
	}
	maxH, totalW := 0, boxes[len(boxes)-1].maxX-boxes[0].minX+1
	for _, b := range boxes {
		if h := b.maxY - b.minY + 1; h > maxH {
			maxH = h
		}
	}
	if maxH < rad*4/5 || maxH > rad*5/2 {
		dbgLight("R boxes=%d maxH=%d rad=%d 高度不符", len(boxes), maxH, rad)
		return 0, 0, false
	}
	if totalW > rad*9/2 {
		dbgLight("R boxes=%d totalW=%d rad=%d 太宽", len(boxes), totalW, rad)
		return 0, 0, false
	}
	// 数字竖直中心要跟圆点中心对齐（圆心在本窗口里的 y 是 rad*4/5）。
	midY := (boxes[0].minY + boxes[0].maxY) / 2
	center := rad * 4 / 5
	if midY < center-rad*3/4 || midY > center+rad*3/4 {
		dbgLight("R boxes=%d midY=%d center=%d 与圆心不对齐", len(boxes), midY, center)
		return 0, 0, false
	}
	// 数字左边缘必须紧贴圆点，不能远到别的文字上。
	if boxes[0].minX > rad*3 {
		dbgLight("R boxes=%d minX=%d rad=%d 离圆点太远", len(boxes), boxes[0].minX, rad)
		return 0, 0, false
	}
	val, ok := boxesToNumber(mask, mw, mh, boxes)
	if !ok || val < 1 || val > 99 {
		dbgLight("R boxes=%d 分类失败 val=%d ok=%v", len(boxes), val, ok)
		return 0, 0, false
	}
	return val, float64(white) / float64(mw*mh), true
}

func readDigits(im *rgbImg, cx, cy, rad int) (int, float64, bool) {
	innerR := int(float64(rad) * 0.86)
	// 抓屏帧里偶尔出现 2~4px 的横向扫描缝，会把一个数字切成上下两截；
	// 在连通前先做一次纵向闭运算把缝补上（只连通、不改变外框）。
	closeR := 2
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
	// 纵向闭运算：先膨胀后腐蚀，补上横向扫描缝。
	tmp := make([]bool, len(mask))
	for y := 0; y < mh; y++ {
		for x := 0; x < mw; x++ {
			if !mask[y*mw+x] {
				continue
			}
			for dy := -closeR; dy <= closeR; dy++ {
				ny := y + dy
				if ny >= 0 && ny < mh {
					tmp[ny*mw+x] = true
				}
			}
		}
	}
	closed := make([]bool, len(mask))
	for y := 0; y < mh; y++ {
		for x := 0; x < mw; x++ {
			ok := true
			for dy := -closeR; dy <= closeR; dy++ {
				ny := y + dy
				if ny < 0 || ny >= mh {
					continue
				}
				if !tmp[ny*mw+x] {
					ok = false
					break
				}
			}
			if ok {
				closed[y*mw+x] = true
			}
		}
	}

	boxes := digitsFromMask(closed, mw, mh)
	if dbgLightOn() {
		dbgLight("D center(%d,%d) rad=%d innerR=%d white=%d ratio=%.3f boxes=%d", cx, cy, rad, innerR, whiteCount, whiteRatio, len(boxes))
		for _, b := range boxes {
			dbgLight("  box %d,%d-%d,%d", b.minX, b.minY, b.maxX, b.maxY)
		}
	}
	val, ok := boxesToNumber(closed, mw, mh, boxes)
	if !ok {
		if dbgLightOn() {
			dbgLight("  boxesToNumber fail boxes=%d", len(boxes))
		}
		return 0, whiteRatio, false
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
func setLightFromCapture(col string, sec int, shotMs int64) {
	now := nowMs()
	if shotMs <= 0 || shotMs > now {
		shotMs = now
	}
	mu.Lock()
	defer mu.Unlock()
	if len(state.Lights) > 0 {
		l := state.Lights[0]
		if l.Src != "" && l.Src != "capture" && l.TS > 0 && now-l.TS <= int64(lightTTL/time.Millisecond) {
			return
		}
	}
	state.Lights = []lightState{{Color: col, Sec: sec, TS: shotMs, Src: "capture"}}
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
	fileWait := time.Duration(envInt("HUD_CAPTURE_FILE_TIMEOUT_MS", 2000)) * time.Millisecond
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

		// LayerManagerControl 是异步落盘：必须等 PNG 完整（见到 IEND）再读。
		if err := waitCaptureFile(tmp, fileWait); err != nil {
			if debug {
				fmt.Fprintf(os.Stderr, "capture wait err: %v\n", err)
			}
			cleanup()
			time.Sleep(interval)
			continue
		}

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
			setLightFromCapture(l.Color, l.Sec, tStart.UnixNano()/int64(time.Millisecond))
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
