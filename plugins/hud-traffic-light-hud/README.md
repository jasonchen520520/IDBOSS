# IDBOSS HUD 红绿灯倒计时（hud-traffic-light-hud 0.1.0）

> 状态：**实验性**。HUD 圆形徽标/API/合成图 OCR 已验证；**真实 CarLife 导航红绿灯连续抓取未实车验证**（2026-12-23 本车未开导航，检测返回 `none`）。
> 依赖 [`hud-lyric-sync`](../hud-lyric-sync/README.md) 底座，必须先装底座。未上架 IDBOSS 商店，手动安装。

每 400ms 截一次中控屏（CarLife 投屏画面），识别红/绿/黄圆灯与白色倒计时数字，通过本机 API 送给 `hud_daemon`，在 AR-HUD 远场歌词左侧画圆形发光徽标（默认 68px，三套配色，白色粗体数字）。

- 完整方案、步骤、避坑：**[docs/HUD红绿灯倒计时-方案步骤与避坑.md](../../docs/HUD红绿灯倒计时-方案步骤与避坑.md)**
- 一键包：`packages/hud-traffic-light-hud-0.1.0.tar.gz`

## 快速命令

先装歌词底座并看到 `INJECT_OK`，再：

```sh
mkdir -p /tmp/hud-traffic-light-hud
tar -xzf /tmp/hud-traffic-light-hud-0.1.0.tar.gz -C /tmp/hud-traffic-light-hud --strip-components=1
sh /tmp/hud-traffic-light-hud/install.sh
# 看到 LIGHT_CAPTURE_OK 即已启动
```

只验证显示（不是真实数据，驻车用）：

```sh
sh /tmp/hud-traffic-light-hud/test_light.sh green 18
sh /tmp/hud-traffic-light-hud/test_light.sh red 30
sh /tmp/hud-traffic-light-hud/test_light.sh yellow 5
sh /tmp/hud-traffic-light-hud/test_light.sh off
```

真实导航自测见文档第 4.4 节。卸载红绿灯：`sh /tmp/hud-traffic-light-hud/uninstall.sh`（保留歌词）。

## 关键避坑（详见文档第 5 节）

1. 只有 CarLife 导航画面里**确实显示红绿灯**时才有数据；普通地图页、后台导航、倒车影像或弹窗遮挡时返回 `none` 是正常的。
2. 临时抓屏 `/dev/shm/hud_light_cap.png` 解码后立即删除；不要额外写定时截图，不要把截图存 `/data`。
3. 单实例跑，`light_capture` 自带 `flock`；不要反复重启 `arcreator.service` 来刷新。
4. 抓屏依赖 `LayerManagerControl` 和 `XDG_RUNTIME_DIR=/run/platform/weston`；`--debug` 手动跑要自己带上。
5. 只画第一个识别到的灯；OCR 可能受大色块干扰，可用 `HUD_CAPTURE_ROI="x,y,w,h"` 限定区域。
6. 不是 CAN 级同步，有约 0.4 秒延迟；实际驾驶以肉眼和交通信号为准。
7. 本包不包含固定“18”的保活脚本；固定数字只是显示测试。