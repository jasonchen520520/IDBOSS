package main

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestExtractTextNested(t *testing.T) {
	msg := `{"normal_text":"关闭歌词","sid":null,"text":"关闭歌词"}`
	e2d := `{"Header":{"id":"x"},"Params":{"Msg":` + mustJSONStr(msg) + `,"MsgType":51002}}`
	frame := map[string]any{
		"event": "/sdsandroid/engine2dm/services#msg",
		"data":  map[string]any{"engineToDM": e2d},
	}
	if got := extractText(frame); got != "关闭歌词" {
		t.Fatalf("got %q", got)
	}
}

func mustJSONStr(s string) string {
	b, _ := json.Marshal(s)
	return string(b)
}

func TestParsePrettyFrames(t *testing.T) {
	in := "noise line\n{\n \"a\": {\n  \"normal_text\": \"歌词亮一点\"\n }\n}\n{\n \"a\": {\n  \"normal_text\": \"歌词暗一点\"\n }\n}\n"
	frames := make(chan map[string]any, 4)
	go parseJSONFrames(strings.NewReader(in), frames)
	var got []string
	for f := range frames {
		got = append(got, extractText(f))
	}
	if len(got) != 2 || got[0] != "歌词亮一点" || got[1] != "歌词暗一点" {
		t.Fatalf("got %#v", got)
	}
}

func TestMatchRules(t *testing.T) {
	a := &App{rules: builtinRules()}
	cases := map[string]string{
		"打开歌词":       "lyric.on",
		"你好大众，把歌词关掉": "lyric.off",
		"歌词太暗了":      "lyric.brighter",
		"歌词太亮了":      "lyric.dimmer",
		"歌词亮度自动":     "lyric.auto",
		"歌词最亮":       "lyric.max",
		"下一首":        "media.next",
		"换一首":        "media.next",
		"上一首":        "media.prev",
		"暂停播放":       "media.pause",
		"继续播放":       "media.play",
		"太晒了":        "sunblind.close",
		"遮阳帘开一半":     "sunblind.half",
		"太吵了":        "volume.down",
		"听不清":        "volume.up",
		"取消静音":       "volume.unmute",
		"静音":         "volume.mute",
		"关闭空调":       "ac.off",
		"前面起雾了":      "defrost.front.on",
		"关闭后窗加热":     "defrost.rear.off",
		"打开内循环":      "recirc.on",
		"方向盘冻手":      "steering.on",
		"打开氛围灯":      "ambient.on",
		"空调太亮":       "",
	}
	for in, want := range cases {
		if got := a.match(in).Intent; got != want {
			t.Errorf("%s => %q want %q", in, got, want)
		}
	}
}

func TestResolveDynamic(t *testing.T) {
	a := &App{rules: builtinRules()}
	cases := []struct {
		in, intent, arg string
	}{
		{"关闭座椅加热", "seat.left.heating.off", ""},
		{"副驾座椅加热一档", "seat.right.heating.level", "1"},
		{"主驾座椅加热2档", "seat.left.heating.level", "2"},
		{"座椅通风三档", "seat.left.ventilation.level", "3"},
		{"空调调到22度", "temp.set", "22"},
		{"温度26度", "temp.set", "26"},
		{"空调风1挡", "", ""},
	}
	for _, c := range cases {
		m := a.resolve(c.in)
		if m.Intent != c.intent || m.Arg != c.arg {
			t.Errorf("%s => (%q,%q) want (%q,%q)", c.in, m.Intent, m.Arg, c.intent, c.arg)
		}
	}
}
