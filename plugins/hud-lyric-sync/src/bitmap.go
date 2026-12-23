package main

import (
	"bytes"
	_ "embed"
	"encoding/binary"
	"fmt"
	"image"
	imagecolor "image/color"
	"image/draw"
	"math"
	"os"
	"strings"
	"sync"
	"time"

	"golang.org/x/image/font"
	"golang.org/x/image/font/opentype"
	"golang.org/x/image/math/fixed"
)

//go:embed NotoSC-Bold-Sub.ttf
var fontData []byte

var (
	uiFont   *opentype.Font
	fontOnce sync.Once
	fontErr  error
)

func initUIFont() error {
	fontOnce.Do(func() {
		uiFont, fontErr = opentype.Parse(fontData)
	})
	return fontErr
}

func faceFor(size int) (font.Face, error) {
	if err := initUIFont(); err != nil {
		return nil, err
	}
	return opentype.NewFace(uiFont, &opentype.FaceOptions{
		Size:    float64(size),
		DPI:     72,
		Hinting: font.HintingFull,
	})
}

// drawCenteredLine draws one line centered in a high-resolution canvas.
// All coordinates are already multiplied by the supersampling factor.
func drawCenteredLine(dst *image.RGBA, text string, top, bottom, maxSize, minSize, centerX, fitW, gray int) bool {
	text = strings.TrimSpace(text)
	if text == "" {
		return false
	}
	fitH := bottom - top
	size := maxSize
	var face font.Face
	for ; size >= minSize; size -= 2 * bitmapSS {
		f, err := faceFor(size)
		if err != nil {
			return false
		}
		m := font.MeasureString(f, text)
		if m.Ceil() <= fitW && size <= fitH {
			face = f
			break
		}
		f.Close()
	}
	if face == nil {
		f, _ := faceFor(minSize)
		face = f
	}
	defer face.Close()

	// Pure white top intensity; edge coverage is preserved at 3x then
	// box-filtered by the GPU, which is what makes strokes crisp and solid.
	v := uint8(255)
	if gray < 255 {
		v = uint8(gray)
	}
	d := &font.Drawer{Dst: dst, Src: image.NewUniform(imagecolor.RGBA{R: v, G: v, B: v, A: 255}), Face: face}
	b, _ := d.BoundString(text)
	bw := (b.Max.X - b.Min.X).Ceil()
	x := centerX - bw/2
	minX := centerX - fitW/2
	if x < minX {
		x = minX
	}
	cy := (top + bottom) / 2
	baselineY := cy - (b.Min.Y.Ceil()+b.Max.Y.Floor())/2
	d.Dot = fixed.P(x-b.Min.X.Ceil(), baselineY)
	d.DrawString(text)
	return true
}

func fillRoundRect(dst *image.RGBA, cx, cy, w, h, rad float64, r, g, b, a uint8) {
	if w <= 0 || h <= 0 {
		return
	}
	hw, hh := w/2.0, h/2.0
	rf := rad
	if rf > hw {
		rf = hw
	}
	if rf > hh {
		rf = hh
	}
	bounds := dst.Bounds()
	x0 := int(math.Floor(cx - hw))
	x1 := int(math.Ceil(cx + hw))
	y0 := int(math.Floor(cy - hh))
	y1 := int(math.Ceil(cy + hh))
	for y := y0; y <= y1; y++ {
		if y < bounds.Min.Y || y >= bounds.Max.Y {
			continue
		}
		for x := x0; x <= x1; x++ {
			if x < bounds.Min.X || x >= bounds.Max.X {
				continue
			}
			dx := math.Abs(float64(x)+0.5-cx) - (hw - rf)
			dy := math.Abs(float64(y)+0.5-cy) - (hh - rf)
			if dx < 0 {
				dx = 0
			}
			if dy < 0 {
				dy = 0
			}
			if dx*dx+dy*dy > rf*rf {
				continue
			}
			i := dst.PixOffset(x, y)
			if a == 255 {
				dst.Pix[i], dst.Pix[i+1], dst.Pix[i+2], dst.Pix[i+3] = r, g, b, 255
			} else {
				// dark opaque canvas, simple source-over
				af := float64(a) / 255.0
				dst.Pix[i] = uint8(float64(r)*af + float64(dst.Pix[i])*(1-af))
				dst.Pix[i+1] = uint8(float64(g)*af + float64(dst.Pix[i+1])*(1-af))
				dst.Pix[i+2] = uint8(float64(b)*af + float64(dst.Pix[i+2])*(1-af))
				dst.Pix[i+3] = 255
			}
		}
	}
}

func fillCircle(dst *image.RGBA, cx, cy, rad float64, r, g, b, a uint8) {
	bounds := dst.Bounds()
	x0 := int(math.Floor(cx - rad))
	x1 := int(math.Ceil(cx + rad))
	y0 := int(math.Floor(cy - rad))
	y1 := int(math.Ceil(cy + rad))
	af := float64(a) / 255.0
	for y := y0; y <= y1; y++ {
		if y < bounds.Min.Y || y >= bounds.Max.Y {
			continue
		}
		for x := x0; x <= x1; x++ {
			if x < bounds.Min.X || x >= bounds.Max.X {
				continue
			}
			dx := float64(x) + 0.5 - cx
			dy := float64(y) + 0.5 - cy
			if dx*dx+dy*dy > rad*rad {
				continue
			}
			i := dst.PixOffset(x, y)
			dst.Pix[i] = uint8(float64(r)*af + float64(dst.Pix[i])*(1-af))
			dst.Pix[i+1] = uint8(float64(g)*af + float64(dst.Pix[i+1])*(1-af))
			dst.Pix[i+2] = uint8(float64(b)*af + float64(dst.Pix[i+2])*(1-af))
			dst.Pix[i+3] = 255
		}
	}
}

func clamp8(v float64) uint8 {
	if v < 0 {
		return 0
	}
	if v > 255 {
		return 255
	}
	return uint8(math.Round(v))
}

func putRGB(dst *image.RGBA, x, y int, r, g, b uint8) {
	i := dst.PixOffset(x, y)
	dst.Pix[i], dst.Pix[i+1], dst.Pix[i+2], dst.Pix[i+3] = r, g, b, 255
}

func drawLamp(dst *image.RGBA, cx, cy, rad float64, edge, core, hi [3]uint8) {
	// soft outer glow
	for i := 0; i < 3; i++ {
		a := uint8(70 - i*20)
		fillCircle(dst, cx, cy, rad+float64((i+1)*bitmapSS)*2, edge[0], edge[1], edge[2], a)
	}
	// main disc with radial gradient + upper-left highlight
	bounds := dst.Bounds()
	x0 := int(math.Floor(cx - rad))
	x1 := int(math.Ceil(cx + rad))
	y0 := int(math.Floor(cy - rad))
	y1 := int(math.Ceil(cy + rad))
	hlx, hly := cx-rad*0.28, cy-rad*0.32
	for y := y0; y <= y1; y++ {
		if y < bounds.Min.Y || y >= bounds.Max.Y {
			continue
		}
		for x := x0; x <= x1; x++ {
			if x < bounds.Min.X || x >= bounds.Max.X {
				continue
			}
			dx := float64(x) + 0.5 - cx
			dy := float64(y) + 0.5 - cy
			d := math.Sqrt(dx*dx + dy*dy)
			if d > rad {
				continue
			}
			t := 1.0 - d/rad
			hh := 1.0 - math.Min(1.0, math.Hypot(float64(x)+0.5-hlx, float64(y)+0.5-hly)/(rad*1.15))
			hh = hh * hh * 0.55
			rr := float64(edge[0]) + (float64(core[0])-float64(edge[0]))*t + (float64(hi[0])-float64(core[0]))*hh
			gg := float64(edge[1]) + (float64(core[1])-float64(edge[1]))*t + (float64(hi[1])-float64(core[1]))*hh
			bb := float64(edge[2]) + (float64(core[2])-float64(edge[2]))*t + (float64(hi[2])-float64(core[2]))*hh
			putRGB(dst, x, y, clamp8(rr), clamp8(gg), clamp8(bb))
		}
	}
}

// drawLightCapsule draws the traffic-light badge in logical (pre-flip)
// coordinates at supersampled resolution. Supports 1-3 digit countdowns.
func drawLightCapsule(dst *image.RGBA, colName string, sec, ss int) {
	if ss < 1 {
		ss = 1
	}
	type pal struct {
		glow, ring, core, edge, hi [3]uint8
	}
	pals := map[string]pal{
		"red":    {[3]uint8{90, 12, 10}, [3]uint8{210, 40, 34}, [3]uint8{255, 82, 64}, [3]uint8{145, 16, 12}, [3]uint8{255, 205, 190}},
		"green":  {[3]uint8{8, 68, 30}, [3]uint8{30, 178, 88}, [3]uint8{74, 235, 132}, [3]uint8{10, 105, 48}, [3]uint8{210, 255, 226}},
		"yellow": {[3]uint8{76, 50, 8}, [3]uint8{220, 158, 40}, [3]uint8{255, 210, 92}, [3]uint8{150, 96, 16}, [3]uint8{255, 248, 205}},
	}
	p, ok := pals[strings.ToLower(colName)]
	if !ok {
		p = pals["red"]
	}
	cx := float64(bLightCX * ss)
	cy := float64(bLightCY * ss)
	w := float64(bLightW * ss)
	h := float64(bLightH * ss)
	gap := float64(3 * ss)

	// Outer glow + white ring + color ring + dark panel.
	fillRoundRect(dst, cx, cy, w+4*gap, h+4*gap, (h+4*gap)/2, p.glow[0], p.glow[1], p.glow[2], 110)
	fillRoundRect(dst, cx, cy, w+2*gap, h+2*gap, (h+2*gap)/2, 245, 248, 255, 255)
	fillRoundRect(dst, cx, cy, w, h, h/2, p.ring[0], p.ring[1], p.ring[2], 255)
	fillRoundRect(dst, cx, cy, w-gap*1.3, h-gap*1.3, (h-gap*1.3)/2, 14, 16, 27, 255)

	// Lamp on the left.
	lampR := h * 0.29
	lampX := cx - w/2 + h*0.42
	drawLamp(dst, lampX, cy, lampR, p.edge, p.core, p.hi)

	// Digits on the right.
	if sec < 0 {
		sec = 0
	}
	if sec > 999 {
		sec = 999
	}
	s := fmt.Sprintf("%d", sec)
	rightX0 := lampX + lampR + float64(7*ss)
	rightX1 := cx + w/2 - float64(8*ss)
	availW := rightX1 - rightX0
	availH := h * 0.58
	fontPx := int(availH)
	if len(s) >= 3 {
		fontPx = int(float64(availH) * 0.84)
	}
	face, err := faceFor(fontPx)
	if err != nil {
		return
	}
	// Shrink to fit available width for 3 digits.
	for len(s) > 1 && font.MeasureString(face, s).Ceil() > int(availW) && fontPx > 8 {
		face.Close()
		fontPx -= 2
		face, err = faceFor(fontPx)
		if err != nil {
			return
		}
	}
	defer face.Close()
	b, _ := (&font.Drawer{Face: face}).BoundString(s)
	bw := (b.Max.X - b.Min.X).Ceil()
	tx := rightX0 + (availW-float64(bw))/2
	baselineY := cy - float64(b.Min.Y.Ceil()+b.Max.Y.Floor())/2
	d := &font.Drawer{
		Dst:  dst,
		Src:  image.NewUniform(imagecolor.RGBA{R: 250, G: 252, B: 255, A: 255}),
		Face: face,
		Dot:  fixed.P(int(tx)-b.Min.X.Ceil(), int(math.Round(baselineY))),
	}
	d.DrawString(s)
}

// renderBitmap builds an opaque 3x (default 3360x2340) RGBA frame. The GPU
// downscales it to the 1120x780 AR surface with bilinear filtering, matching
// the factory far-field 3x texture path instead of drawing 1:1 bitmap text.
func renderBitmap(mainText, nextText, lightColor string, lightSec int, hasLight bool) []byte {
	ss := bitmapSS
	if ss < 1 {
		ss = 1
	}
	if ss > 4 {
		ss = 4
	}
	rw, rh := W*ss, H*ss
	out := make([]byte, 20+rw*rh*4)
	img := &image.RGBA{Pix: out[20:], Stride: rw * 4, Rect: image.Rect(0, 0, rw, rh)}
	draw.Draw(img, img.Rect, image.Black, image.Point{}, draw.Src)

	centerX := 560 * ss
	fitW := 1040 * ss
	if hasLight {
		// Leave the right-side capsule clear: lyrics use the left/middle area.
		centerX = 500 * ss
		fitW = 680 * ss
	}
	if showNext && strings.TrimSpace(nextText) != "" {
		drawCenteredLine(img, mainText, 214*ss, 274*ss, 58*ss, 34*ss, centerX, fitW, 255)
		drawCenteredLine(img, nextText, 278*ss, 318*ss, 36*ss, 24*ss, centerX, fitW, 255)
	} else {
		// Single line centred inside the native far-field viewport.
		drawCenteredLine(img, mainText, 224*ss, 294*ss, 78*ss, 36*ss, centerX, fitW, 255)
	}

	// Convert white-on-black RGBA to opaque white/gray, apply a mild
	// contrast curve so glyph interiors are 100% white and edges stay clean.
	pix := img.Pix
	for i := 0; i < len(pix); i += 4 {
		a := int(pix[i])
		var v uint8
		switch {
		case a <= 30:
			v = 0
		case a >= 225:
			v = 255
		default:
			v = uint8((a - 30) * 255 / 195)
		}
		pix[i], pix[i+1], pix[i+2], pix[i+3] = v, v, v, 255
	}

	// Draw the coloured traffic-light badge after the monochrome text pass.
	if hasLight {
		drawLightCapsule(img, lightColor, lightSec, ss)
	}

	// Optical vertical mirror: flip row order in-place.
	rowBytes := rw * 4
	tmp := make([]byte, rowBytes)
	for row := 0; row < rh/2; row++ {
		topOff := row * rowBytes
		botOff := (rh - 1 - row) * rowBytes
		copy(tmp, pix[topOff:topOff+rowBytes])
		copy(pix[topOff:topOff+rowBytes], pix[botOff:botOff+rowBytes])
		copy(pix[botOff:botOff+rowBytes], tmp)
	}

	copy(out[0:4], "HUD1")
	frameSeq++
	if frameSeq == 0 {
		frameSeq = 1
	}
	binary.LittleEndian.PutUint32(out[4:8], frameSeq)
	binary.LittleEndian.PutUint32(out[8:12], uint32(rw))
	binary.LittleEndian.PutUint32(out[12:16], uint32(rh))
	binary.LittleEndian.PutUint32(out[16:20], uint32(rowBytes))
	return out
}

var frameSeq uint32

func writeHUDF(path string, data []byte) error {
	tmp := path + ".tmp"
	f, err := os.OpenFile(tmp, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0644)
	if err != nil {
		return err
	}
	if _, err = f.Write(data); err == nil {
		err = f.Sync()
	}
	f.Close()
	if err != nil {
		os.Remove(tmp)
		return err
	}
	return os.Rename(tmp, path)
}

func writeEmptyHUDR(path string) {
	buf := bytes.NewBuffer(make([]byte, 0, 12))
	buf.WriteString("HUDR")
	seq++
	if seq == 0 {
		seq = 1
	}
	binary.Write(buf, binary.LittleEndian, seq)
	binary.Write(buf, binary.LittleEndian, uint32(0))
	data := buf.Bytes()
	tmp := path + ".tmp"
	if f, err := os.OpenFile(tmp, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0644); err == nil {
		f.Write(data)
		f.Sync()
		f.Close()
		os.Rename(tmp, path)
	}
}

func visibleLyric() (string, string) {
	now := nowMs()
	mu.Lock()
	defer mu.Unlock()
	if !state.Enabled || state.Lyric == nil {
		return "", ""
	}
	l := *state.Lyric
	ttl := int64(lyricTTL / time.Millisecond)
	if l.Src == "poll" {
		ttl = pollLostMs + 300
	}
	if l.Src == "test" {
		ttl = 60000
	}
	if now-l.TS > ttl {
		state.Lyric = nil
		return "", ""
	}
	return l.Text, l.Next
}