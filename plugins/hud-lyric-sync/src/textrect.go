package main

import (
	"image"
	imagecolor "image/color"

	"golang.org/x/image/font"
	"golang.org/x/image/math/fixed"
)

// textToRects 把歌词转成矩形列表，走车机 .so 的矩形通道。
// 坐标是 1120x780 逻辑画布里的 top-down 坐标（y=0 在最上），
// 因为 .so 的 draw_rects 会对每个矩形做一次垂直翻转来抵消 HUD 硬件的上下镜像。
// 逐像素硬边、1:1 不缩放，所以比 v67 的 3 倍位图缩小清晰、亮。
func textToRects(text, nextText string, centerX, topY, mainH, fitW int, col, colNext color, gap, nextH int) []rect {
	var out []rect
	if text != "" {
		out = append(out, lineToRects(text, centerX, topY, mainH, fitW, col)...)
	}
	if nextText != "" {
		ny := topY + mainH + gap
		out = append(out, lineToRects(nextText, centerX, ny, nextH, fitW, colNext)...)
	}
	return out
}

// lineToRects 单行：在高度 h 的框里自动选字号铺满，输出硬边矩形（top-down 坐标）。
func lineToRects(text string, centerX, topY, h, fitW int, col color) []rect {
	if text == "" || h < 8 || fitW < 8 {
		return nil
	}
	size := h
	var face font.Face
	for ; size >= 10; size-- {
		f, err := faceFor(size)
		if err != nil {
			return nil
		}
		if font.MeasureString(f, text).Ceil() <= fitW {
			face = f
			break
		}
		f.Close()
	}
	if face == nil {
		f, err := faceFor(10)
		if err != nil {
			return nil
		}
		face = f
	}
	defer face.Close()

	mw := font.MeasureString(face, text).Ceil() + 4
	canvasH := h + 8
	mask := image.NewAlpha(image.Rect(0, 0, mw, canvasH))
	d := &font.Drawer{
		Dst:  mask,
		Src:  image.NewUniform(imagecolor.Alpha{A: 255}),
		Face: face,
		Dot:  fixed.P(2, canvasH-4),
	}
	d.DrawString(text)

	// 按 HUD_TEXT_BOLD 做像素膨胀把笔画加粗，提高 HUD 上的发光量。
	bold := envInt("HUD_TEXT_BOLD", 0)
	if bold < 0 {
		bold = 0
	}
	if bold > 4 {
		bold = 4
	}
	ink := make([]bool, mw*canvasH)
	for y := 0; y < canvasH; y++ {
		for x := 0; x < mw; x++ {
			if mask.AlphaAt(x, y).A >= 128 {
				ink[y*mw+x] = true
			}
		}
	}
	if bold > 0 {
		dst := make([]bool, mw*canvasH)
		for y := 0; y < canvasH; y++ {
			for x := 0; x < mw; x++ {
				if !ink[y*mw+x] {
					continue
				}
				y0, y1 := y-bold, y+bold
				if y0 < 0 {
					y0 = 0
				}
				if y1 >= canvasH {
					y1 = canvasH - 1
				}
				x0, x1 := x-bold, x+bold
				if x0 < 0 {
					x0 = 0
				}
				if x1 >= mw {
					x1 = mw - 1
				}
				for yy := y0; yy <= y1; yy++ {
					for xx := x0; xx <= x1; xx++ {
						dst[yy*mw+xx] = true
					}
				}
			}
		}
		ink = dst
	}

	// 逐行取白像素游程，纵向完全相同的相邻行合并成一个高矩形。
	type run struct{ x, w int }
	type band struct {
		run
		y0, y1 int
	}
	var bands []band
	var prev []run
	prevY := -1
	flush := func(y int) {
		if prevY < 0 {
			return
		}
		for _, r := range prev {
			bands = append(bands, band{run: r, y0: prevY, y1: y})
		}
	}
	for y := 0; y < canvasH; y++ {
		var cur []run
		start := -1
		for x := 0; x < mw; x++ {
			on := ink[y*mw+x]
			if on && start < 0 {
				start = x
			}
			if !on && start >= 0 {
				cur = append(cur, run{start, x - start})
				start = -1
			}
		}
		if start >= 0 {
			cur = append(cur, run{start, mw - start})
		}
		same := len(cur) == len(prev)
		if same {
			for i := range cur {
				if cur[i] != prev[i] {
					same = false
					break
				}
			}
		}
		if !same {
			flush(y)
			prev = cur
			prevY = y
		}
	}
	flush(canvasH)

	totalW := mw - 4
	penX := centerX - totalW/2
	var rects []rect
	for _, b := range bands {
		if b.w <= 0 || b.y1 <= b.y0 {
			continue
		}
		rects = append(rects, rect{
			x: penX + b.x, y: topY + b.y0, w: b.w, h: b.y1 - b.y0,
			r: col[0], g: col[1], b: col[2], a: 255,
		})
		if len(rects) > maxRects-800 {
			break
		}
	}
	return rects
}