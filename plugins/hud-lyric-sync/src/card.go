package main

// 高德 CarLife 深色圆角红绿灯牌：
// 上半部分是彩色圆底的方向箭头，读秒白字在箭头正下方。
// 这里从箭头圆心往下找白字，要求窗口背景确实是深色牌底，避免把地图上的白字/图标当成读秒。

// arrowIsStraight 判断彩色圆里的白色方向箭头是否直行（向上）。
func arrowIsStraight(im *rgbImg, cx, cy, rad int) bool {
	inner := rad * 82 / 100
	if inner < 6 {
		return false
	}
	x0, x1 := cx-inner, cx+inner
	y0, y1 := cy-inner, cy+inner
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
	mw, mh := x1-x0+1, y1-y0+1
	if mw < 8 || mh < 8 {
		return false
	}
	mask := make([]bool, mw*mh)
	minx, maxx, miny, maxy := mw, -1, mh, -1
	for y := y0; y <= y1; y++ {
		for x := x0; x <= x1; x++ {
			dx, dy := x-cx, y-cy
			if dx*dx+dy*dy > inner*inner {
				continue
			}
			r, g, b := im.rgb(x, y)
			gray := (r*299 + g*587 + b*114) / 1000
			mx, mn := maxInt(r, maxInt(g, b)), minInt(r, minInt(g, b))
			if gray >= 150 && mx-mn <= 95 {
				ex, ey := x-x0, y-y0
				mask[ey*mw+ex] = true
				if ex < minx {
					minx = ex
				}
				if ex > maxx {
					maxx = ex
				}
				if ey < miny {
					miny = ey
				}
				if ey > maxy {
					maxy = ey
				}
			}
		}
	}
	if maxx < minx || maxy < miny {
		return false
	}
	bw, bh := maxx-minx+1, maxy-miny+1
	if bw < 8 || bh < 8 {
		return false
	}
	// 取箭头外框内的 mask，比较左右镜像/上下镜像重合度：
	// 直行↑左右对称，左转/右转箭头上下对称。
	ab := make([]bool, bw*bh)
	topMass, bottomMass, total := 0, 0, 0
	for yy := 0; yy < bh; yy++ {
		for xx := 0; xx < bw; xx++ {
			if mask[(miny+yy)*mw+(minx+xx)] {
				ab[yy*bw+xx] = true
				total++
				if yy < bh/2 {
					topMass++
				} else {
					bottomMass++
				}
			}
		}
	}
	if total < 25 {
		return false
	}
	intersect, union := 0, 0
	for yy := 0; yy < bh; yy++ {
		for xx := 0; xx < bw; xx++ {
			a := ab[yy*bw+xx]
			b := ab[yy*bw+(bw-1-xx)]
			if a && b {
				intersect++
			}
			if a || b {
				union++
			}
		}
	}
	hSym := float64(intersect) / float64(union)
	intersect, union = 0, 0
	for yy := 0; yy < bh; yy++ {
		for xx := 0; xx < bw; xx++ {
			a := ab[yy*bw+xx]
			b := ab[(bh-1-yy)*bw+xx]
			if a && b {
				intersect++
			}
			if a || b {
				union++
			}
		}
	}
	vSym := float64(intersect) / float64(union)
	// 向上箭头：左右对称明显高于上下对称，且箭头宽头在上半部。
	return hSym >= 0.72 && hSym-vSym >= 0.15 && topMass > bottomMass
}

// readDigitsBelow 读取箭头正下方的白色读秒。
func readDigitsBelow(im *rgbImg, cx, cy, rad int) (int, bool) {
	if rad < 10 || rad > 60 {
		return 0, false
	}
	x0, x1 := cx-rad*13/10, cx+rad*13/10
	y0, y1 := cy+rad*4/5, cy+rad*28/10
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
		return 0, false
	}
	mw, mh := x1-x0+1, y1-y0+1
	var hist [256]int
	for y := y0; y <= y1; y++ {
		for x := x0; x <= x1; x++ {
			r, g, b := im.rgb(x, y)
			hist[(r*299+g*587+b*114)/1000]++
		}
	}
	total := mw * mh
	bg, cum := 0, 0
	for g := 0; g < 256; g++ {
		cum += hist[g]
		if cum*2 >= total {
			bg = g
			break
		}
	}
	dark := 0
	for g := 0; g <= 110; g++ {
		dark += hist[g]
	}
	// 牌底必须是深色且占窗口大头，否则不是红绿灯胶囊。
	if bg > 100 || float64(dark)/float64(total) < 0.55 {
		return 0, false
	}
	thr := bg + 80
	if thr < 145 {
		thr = 145
	}
	mask := make([]bool, mw*mh)
	for y := y0; y <= y1; y++ {
		for x := x0; x <= x1; x++ {
			r, g, b := im.rgb(x, y)
			gray := (r*299 + g*587 + b*114) / 1000
			mx, mn := maxInt(r, maxInt(g, b)), minInt(r, minInt(g, b))
			if gray >= thr && mx-mn <= 95 {
				mask[(y-y0)*mw+(x-x0)] = true
			}
		}
	}
	// 截图偶尔带 2~4px 横向扫描断缝，先做纵向闭运算把断笔补上。
	closeR := 2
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
	if len(boxes) == 0 || len(boxes) > 3 {
		return 0, false
	}
	maxH, totalW := 0, boxes[len(boxes)-1].maxX-boxes[0].minX+1
	for _, b := range boxes {
		if h := b.maxY - b.minY + 1; h > maxH {
			maxH = h
		}
	}
	if maxH < rad*3/4 || maxH > rad*19/10 {
		return 0, false
	}
	for _, b := range boxes {
		if b.maxX-b.minX+1 < rad/4 {
			return 0, false
		}
	}
	if totalW > rad*26/10 {
		return 0, false
	}
	// 数字必须在圆正下方，不能和圆心同高，也不能跑到牌外。
	midY := y0 + (boxes[0].minY+boxes[0].maxY)/2
	if midY < cy+rad*9/10 || midY > cy+rad*24/10 {
		return 0, false
	}
	midX := x0 + (boxes[0].minX+boxes[len(boxes)-1].maxX)/2
	if midX < cx-rad*6/10 || midX > cx+rad*6/10 {
		return 0, false
	}
	val, ok := boxesToNumber(closed, mw, mh, boxes)
	if !ok || val < 0 || val > 999 {
		return 0, false
	}
	return val, true
}

// closeMask2D 做一次方形闭运算（先膨胀后腐蚀），把七段数码管数字断开的笔画连起来，
// 同时不把相邻两位数字连成一块（数字间距一般 6px 以上，半径只用 1）。
func closeMask2D(mask []bool, mw, mh, r int) []bool {
	dil := make([]bool, len(mask))
	for y := 0; y < mh; y++ {
		for x := 0; x < mw; x++ {
			if !mask[y*mw+x] {
				continue
			}
			for dy := -r; dy <= r; dy++ {
				ny := y + dy
				if ny < 0 || ny >= mh {
					continue
				}
				for dx := -r; dx <= r; dx++ {
					nx := x + dx
					if nx < 0 || nx >= mw {
						continue
					}
					dil[ny*mw+nx] = true
				}
			}
		}
	}
	out := make([]bool, len(mask))
	for y := 0; y < mh; y++ {
		for x := 0; x < mw; x++ {
			if !dil[y*mw+x] {
				continue
			}
			ok := true
			for dy := -r; dy <= r && ok; dy++ {
				ny := y + dy
				if ny < 0 || ny >= mh {
					continue
				}
				for dx := -r; dx <= r; dx++ {
					nx := x + dx
					if nx < 0 || nx >= mw {
						continue
					}
					if !dil[ny*mw+nx] {
						ok = false
						break
					}
				}
			}
			out[y*mw+x] = ok
		}
	}
	return out
}
