package main

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestExtractTextNested(t *testing.T) {
	msg := `{"normal_text":"关闭歌词","sid":null,"text":"关闭歌词"}`
	e2d := `{"Header":{"id":"x"},"Params":{"Msg":` + mustJSON(msg) + `,"MsgType":51002}}`
	frame := map[string]any{
		"event": "/sdsandroid/engine2dm/services#msg",
		"data":  map[string]any{"engineToDM": e2d},
	}
	if got := extractText(frame); got != "关闭歌词" {
		t.Fatalf("got %q", got)
	}
}

func mustJSON(s string) string {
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
		"下一首":        "",
		"空调太亮":       "",
	}
	for in, want := range cases {
		if got := a.match(in).Intent; got != want {
			t.Errorf("%s => %q want %q", in, got, want)
		}
	}
}
