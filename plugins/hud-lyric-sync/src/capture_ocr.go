package main

// capture_ocr.go —— 数字模板匹配（由 hud-traffic-light-hud 0.1.12 并入）。

import (
	"image"
	imagecolor "image/color"
	"image/draw"
	"math"
	"sync"

	"golang.org/x/image/font"
	"golang.org/x/image/font/opentype"
	"golang.org/x/image/math/fixed"
)

// 字体内嵌在 bitmap.go（fontData），这里直接复用，包里只放一份 TTF。
const gridW, gridH = 16, 24

type digitTemplate struct {
	d            int
	grid         []float64
	aspect       float64
	centerOfMass float64
}

var (
	tmplOnce sync.Once
	tmpls    []digitTemplate
	tmplErr  error
)

func initTemplates() error {
	tmplOnce.Do(func() {
		f, err := opentype.Parse(fontData)
		if err != nil {
			tmplErr = err
			return
		}
		face, err := opentype.NewFace(f, &opentype.FaceOptions{Size: 72, DPI: 72, Hinting: font.HintingFull})
		if err != nil {
			tmplErr = err
			return
		}
		defer face.Close()
		for d := 0; d <= 9; d++ {
			s := string(rune('0' + d))
			img := image.NewRGBA(image.Rect(0, 0, 128, 128))
			draw.Draw(img, img.Bounds(), image.Black, image.Point{}, draw.Src)
			dr := &font.Drawer{Dst: img, Src: image.NewUniform(imagecolor.White), Face: face}
			b, _ := dr.BoundString(s)
			dr.Dot = fixed.P((128-(b.Max.X-b.Min.X).Ceil())/2-b.Min.X.Ceil(), 96)
			dr.DrawString(s)
			x0, y0, x1, y1 := 128, 128, 0, 0
			for y := 0; y < 128; y++ {
				for x := 0; x < 128; x++ {
					if img.Pix[img.PixOffset(x, y)] > 128 {
						if x < x0 {
							x0 = x
						}
						if x > x1 {
							x1 = x
						}
						if y < y0 {
							y0 = y
						}
						if y > y1 {
							y1 = y
						}
					}
				}
			}
			if x1 < x0 || y1 < y0 {
				continue
			}
			w, h := x1-x0+1, y1-y0+1
			g := make([]float64, gridW*gridH)
			// Sample area coverage in each normalized cell.
			for gy := 0; gy < gridH; gy++ {
				sy0 := y0 + gy*h/gridH
				sy1 := y0 + (gy+1)*h/gridH
				if sy1 <= sy0 {
					sy1 = sy0 + 1
				}
				for gx := 0; gx < gridW; gx++ {
					sx0 := x0 + gx*w/gridW
					sx1 := x0 + (gx+1)*w/gridW
					if sx1 <= sx0 {
						sx1 = sx0 + 1
					}
					sum, n := 0.0, 0
					for yy := sy0; yy < sy1 && yy < 128; yy++ {
						for xx := sx0; xx < sx1 && xx < 128; xx++ {
							sum += float64(img.Pix[img.PixOffset(xx, yy)]) / 255.0
							n++
						}
					}
					if n > 0 {
						g[gy*gridW+gx] = sum / float64(n)
					}
				}
			}
			tmpls = append(tmpls, digitTemplate{d: d, grid: g, aspect: float64(w) / float64(h), centerOfMass: gridCenterOfMass(g)})
		}
	})
	return tmplErr
}

func gridCenterOfMass(g []float64) float64 {
	sum, weighted := 0.0, 0.0
	for y := 0; y < gridH; y++ {
		for x := 0; x < gridW; x++ {
			v := g[y*gridW+x]
			sum += v
			weighted += v * float64(x)
		}
	}
	if sum == 0 {
		return 0.5
	}
	return weighted / sum / float64(gridW-1)
}

func classifyDigit(mask []bool, mw, mh int, b component) (int, bool) {
	if err := initTemplates(); err != nil || len(tmpls) == 0 {
		return 0, false
	}
	w := b.maxX - b.minX + 1
	h := b.maxY - b.minY + 1
	if w < 3 || h < 5 {
		return 0, false
	}
	g := make([]float64, gridW*gridH)
	// Area coverage inside each normalized cell.
	for gy := 0; gy < gridH; gy++ {
		sy0 := b.minY + gy*h/gridH
		sy1 := b.minY + (gy+1)*h/gridH
		if sy1 <= sy0 {
			sy1 = sy0 + 1
		}
		for gx := 0; gx < gridW; gx++ {
			sx0 := b.minX + gx*w/gridW
			sx1 := b.minX + (gx+1)*w/gridW
			if sx1 <= sx0 {
				sx1 = sx0 + 1
			}
			sum, n := 0.0, 0
			for yy := sy0; yy < sy1 && yy < mh; yy++ {
				for xx := sx0; xx < sx1 && xx < mw; xx++ {
					if mask[yy*mw+xx] {
						sum += 1.0
					}
					n++
				}
			}
			if n > 0 {
				g[gy*gridW+gx] = sum / float64(n)
			}
		}
	}
	// Normalize vector magnitude for cosine similarity.
	norm := 0.0
	for _, v := range g {
		norm += v * v
	}
	norm = math.Sqrt(norm)
	if norm < 1e-6 {
		return 0, false
	}
	candAspect := float64(w) / float64(h)
	bestD, bestScore, second := -1, -2.0, -2.0
	for _, t := range tmpls {
		dot, tn := 0.0, 0.0
		for i, v := range t.grid {
			dot += g[i] * v
			tn += v * v
		}
		tn = math.Sqrt(tn)
		if tn < 1e-6 {
			continue
		}
		cos := dot / (norm * tn)
		// Aspect penalty: digits are stretched to the same grid, so restore
		// width/height information as a soft penalty.
		pen := math.Abs(math.Log(candAspect/t.aspect)) * 0.22
		// Reject wildly wrong aspect ratios (e.g. a horizontal smudge).
		if candAspect > 1.15 || candAspect < 0.08 {
			pen += 0.5
		}
		score := cos - pen
		if score > bestScore {
			second = bestScore
			bestScore = score
			bestD = t.d
		} else if score > second {
			second = score
		}
	}
	if bestD < 0 || bestScore < 0.48 {
		return 0, false
	}
	// A tiny margin avoids flipping 1/7 or 3/8 on blurry frames; if ambiguous,
	// drop this frame rather than show a wrong countdown.
	if bestScore-second < 0.025 {
		return 0, false
	}
	return bestD, true
}

// splitWide splits a wide white blob that may contain two or three touching
// digits into separate component boxes using vertical projection valleys.
func splitWide(mask []bool, mw, mh int, b component) []component {
	w := b.maxX - b.minX + 1
	h := b.maxY - b.minY + 1
	if w <= h*115/100 || w < 12 {
		return []component{b}
	}
	cols := make([]int, w)
	for y := b.minY; y <= b.maxY; y++ {
		for x := b.minX; x <= b.maxX; x++ {
			if y >= 0 && y < mh && x >= 0 && x < mw && mask[y*mw+x] {
				cols[x-b.minX]++
			}
		}
	}
	// Find lowest valley in the middle 20%..80% range.
	lo, hi := w*20/100, w*80/100
	split := -1
	minVal := h + 1
	for x := lo; x <= hi; x++ {
		if cols[x] < minVal {
			minVal = cols[x]
			split = x
		}
	}
	if split <= 1 || split >= w-1 || minVal > h/2 {
		return []component{b}
	}
	mk := func(x0, x1 int) component {
		c := component{minX: b.minX + x0, maxX: b.minX + x1, minY: b.minY, maxY: b.maxY}
		for y := b.minY; y <= b.maxY; y++ {
			for x := c.minX; x <= c.maxX; x++ {
				if y >= 0 && y < mh && x >= 0 && x < mw && mask[y*mw+x] {
					c.area++
				}
			}
		}
		// tighten vertical bounds
		for y := b.minY; y <= b.maxY; y++ {
			found := false
			for x := c.minX; x <= c.maxX; x++ {
				if y >= 0 && y < mh && x >= 0 && x < mw && mask[y*mw+x] {
					found = true
					break
				}
			}
			if found {
				if y < c.minY {
					c.minY = y
				}
				if y > c.maxY {
					c.maxY = y
				}
			}
		}
		return c
	}
	left := mk(0, split-1)
	right := mk(split+1, w-1)
	var out []component
	if left.area > 0 {
		out = append(out, splitWide(mask, mw, mh, left)...)
	}
	if right.area > 0 {
		out = append(out, splitWide(mask, mw, mh, right)...)
	}
	return out
}
