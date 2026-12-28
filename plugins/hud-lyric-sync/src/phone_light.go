package main

// phone_light.go —— 接收手机端「流体云红绿灯」桥接 App 通过 UDP 广播发来的灯态。
// 手机 App 只要知道车机在同一局域网（手机热点/CarLife 网络）即可广播，无需配置车机 IP。
// 报文：{"color":"red|green|yellow","sec":32} 或 {"clear":true}

import (
	"encoding/json"
	"fmt"
	"net"
	"strings"
)

type phoneLightMsg struct {
	Color string `json:"color"`
	Sec   int    `json:"sec"`
	Clear bool   `json:"clear"`
	Raw   string `json:"raw"`
}

func phoneLightLoop() {
	port := envInt("HUD_PHONE_LIGHT_PORT", 47801)
	addr := fmt.Sprintf("0.0.0.0:%d", port)
	pc, err := net.ListenPacket("udp4", addr)
	if err != nil {
		fmt.Fprintf(osStderr(), "phone_light: listen udp %s: %v\n", addr, err)
		return
	}
	defer pc.Close()
	fmt.Printf("phone_light: udp %s ready\n", addr)
	buf := make([]byte, 2048)
	lastRaw := ""
	lastRawAt := int64(0)
	for {
		n, _, err := pc.ReadFrom(buf)
		if err != nil || n == 0 {
			continue
		}
		var m phoneLightMsg
		if err := json.Unmarshal(buf[:n], &m); err != nil {
			continue
		}
		now := nowMs()
		if raw := strings.TrimSpace(m.Raw); raw != "" && (raw != lastRaw || now-lastRawAt > 3000) {
			lastRaw, lastRawAt = raw, now
			if len(raw) > 300 {
				raw = raw[:300]
			}
			fmt.Fprintf(osStderr(), "phone_light raw: %s\n", raw)
		}
		mu.Lock()
		if m.Clear {
			if len(state.Lights) > 0 && state.Lights[0].Src == "phone" {
				state.Lights = []lightState{}
			}
			mu.Unlock()
			continue
		}
		c := strings.ToLower(strings.TrimSpace(m.Color))
		if c == "yellow" || c == "amber" {
			c = "yellow"
		}
		if (c != "red" && c != "green" && c != "yellow") || m.Sec < 0 || m.Sec > 999 {
			mu.Unlock()
			continue
		}
		// 同一组灯色+秒数重复发送时保留原时间戳，让本地按秒递减继续走，不被心跳重置卡住。
		if len(state.Lights) > 0 && state.Lights[0].Src == "phone" && state.Lights[0].Color == c && state.Lights[0].Sec == m.Sec && state.Lights[0].TS > 0 {
			mu.Unlock()
			continue
		}
		state.Lights = []lightState{{Color: c, Sec: m.Sec, TS: now, Src: "phone"}}
		mu.Unlock()
	}
}
