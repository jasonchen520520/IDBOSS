package main

import (
	"context"
	"fmt"
	"regexp"
	"strconv"
	"strings"
)

func (a *App) resolve(raw string) matchResult {
	t := norm(raw)
	if m, ok := parseSeatAction(t); ok {
		return m
	}
	if m, ok := parseTempAction(t); ok {
		return m
	}
	return a.match(raw)
}

var (
	reMinute = regexp.MustCompile(`([一二三四五12345])\s*[档挡]`)
	reTemp1  = regexp.MustCompile(`([0-9]{2})\s*(?:度|℃)`)
	reTemp2  = regexp.MustCompile(`(?:温度|空调).{0,4}?([0-9]{2})(?:$|[^0-9])`)
)

func cnNum(s string) int {
	switch s {
	case "一", "1":
		return 1
	case "二", "2":
		return 2
	case "三", "3":
		return 3
	case "四", "4":
		return 4
	case "五", "5":
		return 5
	}
	n, _ := strconv.Atoi(s)
	return n
}

func parseSeatAction(t string) (matchResult, bool) {
	if !strings.Contains(t, "座椅") {
		return matchResult{}, false
	}
	kind := ""
	if strings.Contains(t, "加热") {
		kind = "heating"
	} else if strings.Contains(t, "通风") {
		kind = "ventilation"
	} else {
		return matchResult{}, false
	}
	side := "left"
	if strings.Contains(t, "副驾") || strings.Contains(t, "右边") || strings.Contains(t, "右侧") {
		side = "right"
	}
	prefix := "seat." + side + "." + kind
	offWords := []string{"关闭", "关掉", "关了", "关上", "取消", "不要", "别开", "停掉", "关"}
	for _, w := range offWords {
		if strings.Contains(t, w) {
			return matchResult{Intent: prefix + ".off", Word: "动态座椅口令", Score: 980}, true
		}
	}
	if m := reMinute.FindStringSubmatch(t); len(m) == 2 {
		n := cnNum(m[1])
		return matchResult{Intent: prefix + ".level", Word: "动态座椅档位", Score: 990, Arg: strconv.Itoa(n)}, true
	}
	// 只说「座椅加热」或带打开/开/来一下
	return matchResult{Intent: prefix + ".on", Word: "动态座椅口令", Score: 960}, true
}

func parseTempAction(t string) (matchResult, bool) {
	if strings.Contains(t, "座椅") || strings.Contains(t, "歌词") {
		return matchResult{}, false
	}
	hasTemp := strings.Contains(t, "温度") || strings.Contains(t, "空调") || strings.Contains(t, "度") || strings.Contains(t, "℃")
	if !hasTemp {
		return matchResult{}, false
	}
	// 只处理明确是温度的说法，避免误伤风量档位
	if strings.Contains(t, "风量") || strings.Contains(t, "风速") || strings.Contains(t, "风挡") {
		return matchResult{}, false
	}
	var n int
	if m := reTemp1.FindStringSubmatch(t); len(m) == 2 {
		n, _ = strconv.Atoi(m[1])
	} else if m := reTemp2.FindStringSubmatch(t); len(m) == 2 {
		n, _ = strconv.Atoi(m[1])
	} else {
		return matchResult{}, false
	}
	if n < 16 || n > 30 {
		return matchResult{}, false
	}
	return matchResult{Intent: "temp.set", Word: "动态温度口令", Score: 990, Arg: strconv.Itoa(n)}, true
}

// execute 执行识别出的意图；歌词走 hud_daemon 8100，其余走本机 RSI 服务。
func (a *App) execute(m matchResult) (string, string) {
	ctx := context.Background()
	intent := m.Intent
	switch {
	case intent == "lyric.on":
		return "hud /on", a.hudPost("/on")
	case intent == "lyric.off":
		return "hud /off", a.hudPost("/off")
	case intent == "lyric.auto":
		return "hud /level?level=auto", a.hudPost("/level?level=auto")
	case intent == "lyric.max":
		return "hud /level?level=255", a.hudPost("/level?level=255")
	case intent == "lyric.min":
		return "hud /level?level=0", a.hudPost("/level?level=0")
	case intent == "lyric.brighter" || intent == "lyric.dimmer":
		cur, err := a.hudEffective()
		if err != nil {
			return "hud state", "err " + err.Error()
		}
		next := cur + a.cfg.BrightStep
		if intent == "lyric.dimmer" {
			next = cur - a.cfg.BrightStep
		}
		next = clampInt(next, 0, 255)
		res := a.hudPost("/level?level=" + strconv.Itoa(next))
		return fmt.Sprintf("hud /level?level=%d (from %d)", next, cur), res

	case intent == "sunblind.open":
		return a.rsiFn("sunblind open", func() (string, error) { return a.rsi.sunblind(ctx, "open") })
	case intent == "sunblind.close":
		return a.rsiFn("sunblind close", func() (string, error) { return a.rsi.sunblind(ctx, "close") })
	case intent == "sunblind.half":
		return a.rsiFn("sunblind half", func() (string, error) { return a.rsi.sunblind(ctx, "half") })

	case intent == "media.next":
		return a.rsiFn("media skipNext", func() (string, error) { return a.rsi.mediaKey(ctx, "next") })
	case intent == "media.prev":
		return a.rsiFn("media skipPrevious", func() (string, error) { return a.rsi.mediaKey(ctx, "prev") })
	case intent == "media.pause":
		return a.rsiFn("media pause", func() (string, error) { return a.rsi.mediaKey(ctx, "pause") })
	case intent == "media.play":
		return a.rsiFn("media play", func() (string, error) { return a.rsi.mediaKey(ctx, "play") })
	case intent == "media.playpause":
		return a.rsiFn("media playPause", func() (string, error) { return a.rsi.mediaKey(ctx, "playpause") })

	case intent == "volume.up":
		return a.rsiFn("audio +2", func() (string, error) { return a.rsi.audioAdjust(ctx, 2) })
	case intent == "volume.down":
		return a.rsiFn("audio -2", func() (string, error) { return a.rsi.audioAdjust(ctx, -2) })
	case intent == "volume.mute":
		return a.rsiFn("audio mute", func() (string, error) { return a.rsi.audioMute(ctx, true) })
	case intent == "volume.unmute":
		return a.rsiFn("audio unmute", func() (string, error) { return a.rsi.audioMute(ctx, false) })

	case intent == "ac.on":
		return rsiErr("hvac ac on", a.rsi.hvacSet(ctx, "ac", "on"))
	case intent == "ac.off":
		return rsiErr("hvac ac off", a.rsi.hvacSet(ctx, "ac", "off"))
	case intent == "temp.set":
		return rsiErr("hvac zone.temperature="+m.Arg, a.rsi.hvacSet(ctx, "zone.temperature", m.Arg))
	case intent == "defrost.front.on":
		return rsiErr("hvac frontWindowHeater on", a.rsi.hvacSet(ctx, "frontWindowHeater", "on"))
	case intent == "defrost.front.off":
		return rsiErr("hvac frontWindowHeater off", a.rsi.hvacSet(ctx, "frontWindowHeater", "off"))
	case intent == "defrost.rear.on":
		return rsiErr("hvac rearWindowHeater on", a.rsi.hvacSet(ctx, "rearWindowHeater", "on"))
	case intent == "defrost.rear.off":
		return rsiErr("hvac rearWindowHeater off", a.rsi.hvacSet(ctx, "rearWindowHeater", "off"))
	case intent == "defrost.max.on":
		return rsiErr("hvac maxDefrost on", a.rsi.hvacSet(ctx, "maxDefrost", "on"))
	case intent == "defrost.max.off":
		return rsiErr("hvac maxDefrost off", a.rsi.hvacSet(ctx, "maxDefrost", "off"))
	case intent == "recirc.on":
		return rsiErr("hvac recirc on", a.rsi.hvacSet(ctx, "recirc", "on"))
	case intent == "recirc.off":
		return rsiErr("hvac recirc off", a.rsi.hvacSet(ctx, "recirc", "off"))
	case intent == "steering.on":
		return rsiErr("hvac steeringWheelHeater on", a.rsi.hvacSet(ctx, "steeringWheelHeater", "on"))
	case intent == "steering.off":
		return rsiErr("hvac steeringWheelHeater off", a.rsi.hvacSet(ctx, "steeringWheelHeater", "off"))
	case intent == "ambient.on":
		return a.rsiFn("ambient on", func() (string, error) { return a.rsi.ambientOnOff(ctx, true) })
	case intent == "ambient.off":
		return a.rsiFn("ambient off", func() (string, error) { return a.rsi.ambientOnOff(ctx, false) })

	case strings.HasPrefix(intent, "seat."):
		return a.execSeat(ctx, intent, m.Arg)
	}
	return "", "unknown intent"
}

func (a *App) execSeat(ctx context.Context, intent, arg string) (string, string) {
	// seat.<side>.<kind>.<action> -> 4 段
	parts := strings.Split(intent, ".")
	if len(parts) != 4 || parts[0] != "seat" {
		return intent, "err bad seat intent"
	}
	side := "Left"
	if parts[1] == "right" {
		side = "Right"
	}
	kind := "Heating"
	if parts[2] == "ventilation" {
		kind = "Ventilation"
	}
	stateField := "seat" + side + kind + "State"
	levelField := "seat" + side + kind + "Level"
	switch parts[3] {
	case "on":
		return rsiErr("hvac "+stateField+" on", a.rsi.hvacSet(ctx, stateField, "on"))
	case "off":
		return rsiErr("hvac "+stateField+" off", a.rsi.hvacSet(ctx, stateField, "off"))
	case "level":
		n, _ := strconv.Atoi(arg)
		if n <= 0 {
			return rsiErr("hvac "+stateField+" off", a.rsi.hvacSet(ctx, stateField, "off"))
		}
		if err := a.rsi.hvacSet(ctx, stateField, "on"); err != nil {
			return "hvac " + stateField + " on", "err " + err.Error()
		}
		return rsiErr("hvac "+levelField+"="+arg, a.rsi.hvacSet(ctx, levelField, arg))
	}
	return "seat", "err bad seat action"
}

func (a *App) rsiFn(action string, fn func() (string, error)) (string, string) {
	detail, err := fn()
	if err != nil {
		return action, "err " + err.Error()
	}
	if detail != "" {
		return action + " -> " + detail, "ok"
	}
	return action, "ok"
}

func rsiErr(action string, err error) (string, string) {
	if err != nil {
		return action, "err " + err.Error()
	}
	return action, "ok"
}
