package main

// CarLife / 手机互联歌词补齐：
// 49533 playbackItems 只给歌名、歌手、播放进度，不给逐句歌词。
// 这里用歌名+歌手查 QQ 音乐 LRC，按 currentPlayPosition 选当前句/下一句。
// 只在内存缓存，不写磁盘；查询失败就退回显示歌名。

import (
	"encoding/json"
	"errors"
	"fmt"
	"html"
	"io"
	"net/http"
	"net/url"
	"os"
	"sort"
	"strconv"
	"strings"
	"time"
)

type lrcLine struct {
	MS   int64
	Text string
}

type lrcEntry struct {
	lines     []lrcLine
	fetching  bool
	fetchedAt time.Time
	failedAt  time.Time
	key       string
	logged    bool
}

type qqSinger struct {
	Name string `json:"name"`
}

type qqSong struct {
	SongMid  string     `json:"songmid"`
	SongName string     `json:"songname"`
	Singer   []qqSinger `json:"singer"`
}

type qqSearchResp struct {
	Code int `json:"code"`
	Data struct {
		Song struct {
			List []qqSong `json:"list"`
		} `json:"song"`
	} `json:"data"`
}

type qqLyricResp struct {
	Retcode int    `json:"retcode"`
	Code    int    `json:"code"`
	Lyric   string `json:"lyric"`
	Trans   string `json:"trans"`
}

var lrcClient = &http.Client{Timeout: 5 * time.Second}

func qqGet(rawURL string) ([]byte, error) {
	req, err := http.NewRequest("GET", rawURL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36")
	req.Header.Set("Referer", "https://y.qq.com/")
	resp, err := lrcClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("http %d", resp.StatusCode)
	}
	return io.ReadAll(io.LimitReader(resp.Body, 1024*1024))
}

func pickQQSong(list []qqSong, title, artist string) string {
	nt := norm(title)
	na := norm(artist)
	bestMid, bestScore := "", 0
	for _, s := range list {
		ns := norm(s.SongName)
		score := 0
		switch {
		case ns == nt:
			score += 100
		case ns != "" && nt != "" && (strings.Contains(ns, nt) || (len(nt) >= 2 && strings.Contains(nt, ns))):
			score += 55
		default:
			continue
		}
		low := strings.ToLower(s.SongName)
		if strings.Contains(low, "live") && !strings.Contains(strings.ToLower(title), "live") {
			score -= 25
		}
		if strings.Contains(low, "伴奏") && !strings.Contains(title, "伴奏") {
			score -= 40
		}
		singerHit := false
		for _, sg := range s.Singer {
			n := norm(sg.Name)
			if n == "" {
				continue
			}
			if n == na {
				score += 70
				singerHit = true
			} else if na != "" && (strings.Contains(n, na) || strings.Contains(na, n)) {
				score += 35
				singerHit = true
			}
		}
		if na != "" && !singerHit {
			score -= 20
		}
		if score > bestScore {
			bestScore = score
			bestMid = s.SongMid
		}
	}
	if bestScore < 50 {
		return ""
	}
	return bestMid
}

func fetchLRC(title, artist string) ([]lrcLine, error) {
	q := strings.TrimSpace(title)
	if artist != "" {
		q += " " + strings.TrimSpace(artist)
	}
	u := "https://c.y.qq.com/soso/fcgi-bin/client_search_cp?format=json&p=1&n=6&w=" + url.QueryEscape(q)
	body, err := qqGet(u)
	if err != nil {
		return nil, err
	}
	var sr qqSearchResp
	if err := json.Unmarshal(body, &sr); err != nil {
		return nil, err
	}
	mid := pickQQSong(sr.Data.Song.List, title, artist)
	if mid == "" {
		return nil, errors.New("no matching song")
	}
	lu := "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?format=json&nobase64=1&songmid=" + url.QueryEscape(mid)
	lb, err := qqGet(lu)
	if err != nil {
		return nil, err
	}
	var lr qqLyricResp
	if err := json.Unmarshal(lb, &lr); err != nil {
		return nil, err
	}
	if lr.Retcode != 0 && lr.Code != 0 {
		return nil, fmt.Errorf("qq lyric code %d", lr.Retcode)
	}
	if strings.TrimSpace(lr.Lyric) == "" {
		return nil, errors.New("empty lyric")
	}
	lines := parseLRC(html.UnescapeString(lr.Lyric))
	if len(lines) == 0 {
		return nil, errors.New("no timed lyric")
	}
	return lines, nil
}

func parseLRCTime(s string) (int64, bool) {
	s = strings.TrimSpace(s)
	if s == "" {
		return 0, false
	}
	parts := strings.Split(s, ":")
	if len(parts) < 2 || len(parts) > 3 {
		return 0, false
	}
	var h int64
	var mmStr, ssStr string
	if len(parts) == 3 {
		h, _ = strconv.ParseInt(parts[0], 10, 64)
		mmStr, ssStr = parts[1], parts[2]
	} else {
		mmStr, ssStr = parts[0], parts[1]
	}
	mm, err := strconv.ParseInt(mmStr, 10, 64)
	if err != nil {
		return 0, false
	}
	ss, err := strconv.ParseFloat(ssStr, 64)
	if err != nil {
		return 0, false
	}
	return (h*3600+mm*60)*1000 + int64(ss*1000+0.5), true
}

func parseLRC(raw string) []lrcLine {
	raw = strings.ReplaceAll(raw, "\r\n", "\n")
	raw = strings.ReplaceAll(raw, "\r", "\n")
	out := make([]lrcLine, 0, 64)
	for _, ln := range strings.Split(raw, "\n") {
		rest := strings.TrimSpace(ln)
		if rest == "" {
			continue
		}
		var times []int64
		for strings.HasPrefix(rest, "[") {
			end := strings.Index(rest, "]")
			if end <= 0 {
				break
			}
			tag := rest[1:end]
			if ms, ok := parseLRCTime(tag); ok {
				times = append(times, ms)
			}
			rest = rest[end+1:]
		}
		if len(times) == 0 {
			continue
		}
		text := strings.TrimSpace(rest)
		if text == "" || isPlaceholder(text) || isCredit(text) {
			continue
		}
		for _, ms := range times {
			out = append(out, lrcLine{MS: ms, Text: text})
		}
	}
	sort.SliceStable(out, func(i, j int) bool {
		if out[i].MS != out[j].MS {
			return out[i].MS < out[j].MS
		}
		return i < j
	})
	// 同一时间点多行（原词+翻译）只保留第一行，避免跳句
	ded := out[:0]
	for _, l := range out {
		if len(ded) > 0 && ded[len(ded)-1].MS == l.MS {
			continue
		}
		ded = append(ded, l)
	}
	return ded
}

func lrcAt(lines []lrcLine, posMS int64) (string, string) {
	if len(lines) == 0 {
		return "", ""
	}
	if posMS < 0 {
		posMS = 0
	}
	i := sort.Search(len(lines), func(n int) bool { return lines[n].MS > posMS }) - 1
	if i < 0 {
		return "", ""
	}
	cur := lines[i].Text
	nxt := ""
	if i+1 < len(lines) {
		nxt = lines[i+1].Text
	}
	return cur, nxt
}

// lrcLinesFor 返回该歌曲缓存歌词；没有就异步拉一次。只读内存，不落盘。
func (p *poller) lrcLinesFor(title, artist string) []lrcLine {
	key := norm(title) + "|" + norm(artist)
	now := time.Now()
	p.lrcMu.Lock()
	if p.lrc == nil {
		p.lrc = make(map[string]*lrcEntry)
	}
	e := p.lrc[key]
	if e != nil {
		if len(e.lines) > 0 || e.fetching || now.Sub(e.failedAt) < 20*time.Second {
			lines := e.lines
			p.lrcMu.Unlock()
			return lines
		}
	} else {
		e = &lrcEntry{key: key}
		p.lrc[key] = e
		// 最多留 12 首，防止长时间开车内存越攒越多
		if len(p.lrc) > 12 {
			for k, v := range p.lrc {
				if k != key && len(v.lines) > 0 && !v.fetching {
					delete(p.lrc, k)
					break
				}
			}
		}
	}
	e.fetching = true
	p.lrcMu.Unlock()

	go func() {
		lines, err := fetchLRC(title, artist)
		p.lrcMu.Lock()
		defer p.lrcMu.Unlock()
		e.fetching = false
		if err != nil || len(lines) == 0 {
			e.failedAt = time.Now()
			if !e.logged {
				e.logged = true
				fmt.Fprintf(os.Stderr, "lrc: %s - %s: no lyric (%v)\n", title, artist, err)
			}
			return
		}
		e.lines = lines
		e.fetchedAt = time.Now()
		e.failedAt = time.Time{}
		if !e.logged {
			e.logged = true
			fmt.Fprintf(os.Stderr, "lrc: %s - %s: %d lines\n", title, artist, len(lines))
		}
	}()
	return nil
}

// nextLyricLine 在当前播放行与 LRC 能对上时，返回 LRC 里的下一句；对不上返回空。
// 有些音源会把两小句合并成一行（当前行已包含下一句），这种重复句要跳过。
func nextLyricLine(lines []lrcLine, cur string) string {
	nc := norm(cur)
	if nc == "" || len(lines) == 0 {
		return ""
	}
	pick := func(i int) string {
		for j := i + 1; j < len(lines); j++ {
			nl := norm(lines[j].Text)
			if nl == "" {
				continue
			}
			if strings.Contains(nc, nl) || strings.Contains(nl, nc) {
				continue
			}
			return lines[j].Text
		}
		return ""
	}
	for i, l := range lines {
		if norm(l.Text) == nc {
			return pick(i)
		}
	}
	if len([]rune(nc)) >= 4 {
		for i, l := range lines {
			nl := norm(l.Text)
			if nl != "" && (strings.Contains(nl, nc) || strings.Contains(nc, nl)) {
				return pick(i)
			}
		}
	}
	return ""
}
