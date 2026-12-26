# ~~IDBOSS HUD 同步红绿灯倒计时 · 抓屏版~~（已并入 hud-lyric-sync 0.2.0，不再单独发布）

> **这套源码 0.2.0 起整体并入 `hud-lyric-sync/src/capture.go` 与 `capture_ocr.go`，作为 daemon 内模块运行。**
> 本目录只留作历史存档：不要再单独安装 `light_capture`，它会和 0.2.0 的 daemon 重复抓屏、重复占内存。
> 0.1.12 的「截图不落盘」保护已原样带进 0.2.0。

> 状态：**实验性**。HUD 圆形徽标/API/合成图 OCR 已验证；**真实 CarLife 导航红绿灯连续抓取未实车验证**（2026-12-23 本车未开导航，检测返回 `none`）。
> 依赖 [`hud-lyric-sync`](../hud-lyric-sync/README.md) 底座，必须先装底座。未上架 IDBOSS 商店，手动安装。

每 400ms 截一次中控屏（CarLife 投屏画面），识别红/绿/黄圆灯与白色倒计时数字，通过本机 API 送给 `hud_daemon`，在 AR-HUD 远场歌词左侧画圆形发光徽标（默认 68px，三套配色，白色粗体数字）。

- 完整方案、步骤、避坑：**[docs/HUD红绿灯倒计时-方案步骤与避坑.md](../../docs/HUD红绿灯倒计时-方案步骤与避坑.md)**
- 一键包：`packages/IDBOSS-HUD同步红绿灯倒计时-抓屏版-0.1.12.tar.gz`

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
2. **截图绝不落盘**（0.1.12 加固）：抓屏只写内存盘 `/dev/shm/hud_light_cap.png`，同一文件名覆盖；每帧解码进内存后立刻删除；启动、每 25 帧（约 10 秒）、退出各扫一遍 `/dev/shm/hud_light_cap*`、`/dev/shm/hud_cap_*` 残留；`/dev/shm` 可用低于 8MB 时自动清图并暂停 2 秒；连续 10 次抓屏失败歇 3 秒再试。日志超 200KB 自动截断到 20KB。除排障日志外，车机上不留任何图片。
3. 单实例跑，`light_capture` 自带 `flock`；不要反复重启 `arcreator.service` 来刷新。
4. 抓屏依赖 `LayerManagerControl` 和 `XDG_RUNTIME_DIR=/run/platform/weston`；`--debug` 手动跑要自己带上。
5. 只画第一个识别到的灯；OCR 可能受大色块干扰，可用 `HUD_CAPTURE_ROI="x,y,w,h"` 限定区域。
6. 不是 CAN 级同步，有约 0.4 秒延迟；实际驾驶以肉眼和交通信号为准。
7. 本包不包含固定“18”的保活脚本；固定数字只是显示测试。