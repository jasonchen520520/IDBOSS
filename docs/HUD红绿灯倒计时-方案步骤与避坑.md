# IDBOSS HUD 红绿灯倒计时：方案、步骤与避坑

> 适用：一汽-大众 ID.3 / ID.4（ICAS3 Gen1，固件 2978 / 2995 / 3001）。**先装 [`hud-lyric-sync`](HUD歌词同步-方案步骤与避坑.md) 的底座**，本页只负责“抓 CarLife 投屏里的红绿灯 → 在 HUD 上画圆形倒计时”。
>
> **验证状态要说实话**：截至 2026-12-23，HUD 圆灯显示、API、抓屏 OCR 识别在合成图/单帧图上全部通过，实车 HUD 已看到圆形绿色“18”（那是测试保活，不是实时导航数据）；**真实 CarLife 导航画面里的红绿灯自动抓取，本车还没在真实路口实测**（车机当时只开普通高德地图，`light_capture --debug` 返回 `none`）。所以本包属于实验性，请先按第 4 节自测，别当成已经全程验证的成品。

## 1. 它长什么样

- 一个圆形发光徽标，放在歌词左侧、与歌词同一行（AR-HUD 远场层），默认外径 68 px（HUD 1120×780 画布），可在 `start_hud.sh` 用 `HUD_LIGHT_SIZE` 在 48~96 之间调。
- 圆环颜色 + 深色底 + 高对比白色粗体数字，三套配色：

| 灯色 | 外环/发光色 | 圆内底色 | 数字色 |
|---|---|---|---|
| 红灯 | 红 `RGB(255,58,48)`，外圈暗红晕 | 深红 `RGB(34,7,7)` | 暖白 `RGB(255,246,242)` |
| 绿灯 | 绿 `RGB(44,232,120)`，外圈深绿晕 | 深绿 `RGB(6,40,18)` | 冷白 `RGB(242,255,247)` |
| 黄灯 | 黄 `RGB(255,205,68)`，外圈琥珀晕 | 深黄 `RGB(42,28,5)` | 米白 `RGB(255,250,232)` |

- 为什么用圆形：早期长胶囊把数字放在右半边，投影后数字偏右、看不清；改成圆环后数字按实际像素框精确居中（`minX/maxX/minY/maxY` 平移）。v80 的七段数码管“1/8 中间有断节”，v81 改为内嵌 `NotoSC-Bold-Sub.ttf` 生成连续实心粗体数字，实车抓屏确认“18”笔画连续、没有断节。
- 数字只显示 2 位：`0~99`，超过 99 按 99 画。
- 有红绿灯时歌词自动让位：歌词起点从 X=560 改到 634、宽度从 1040 改到 760；圆灯默认 X=165，垂直对齐歌词墨水中线。

## 2. 它怎么“同步”红绿灯倒计时

主链路是**截车机中控屏 + 圆灯与白字识别**，不是车机底层 CAN 信号，也不是 CarPlay 私有协议：

```
CarLife 导航画面（中控屏 screen 0 上出现红绿灯）
        |
        | 每 400ms：LayerManagerControl dump screen 0 to /dev/shm/hud_light_cap.png
        v
light_capture：读 PNG -> 立即删除临时 PNG -> 找红/绿/黄圆灯连通块
        |                                  -> 白字模板 OCR 识别倒计时
        | POST /light {"color":"green","sec":18}
        v
hud_daemon（8100）：存状态，本地每秒减 1，4 秒无刷新自动过期
        |
        v
/dev/shm/hud_rect.bin -> libar_hud.so -> AR-HUD 圆形徽标
```

- `light_capture` 是 Go 静态 arm64 程序，单实例 `flock` 锁文件 `/dev/shm/hud_light_cap.png.lock`，防止重复启动抢写同一个 PNG。
- 每次抓屏得到 `/dev/shm/hud_light_cap.png`，**解码进内存后马上删除**；启动、每轮循环前、退出时都会清 `.png`/`.png.tmp`；异常退出后也会自清残留。
- 默认每 400 ms 抓一帧；连续 1.5 秒识别不到灯，就调用 `/light/off` 清掉 HUD 上的灯；`hud_daemon` 端再有 4 秒过期兜底。
- 另外，`hud_daemon` 每秒还会尝试读一次本机 `http://[::1]:49533/simplenavigation/drivingContexts/` 和 `maneuvers/`，如果返回 JSON 里恰好带“颜色+倒计时”字段也会采用；但本车实测这两个接口里**没有**红绿灯倒计时字段，所以绝不能只靠它们，实际兜底仍是 `light_capture` 抓屏 OCR。

## 3. 文件清单

| 文件 | 作用 |
|---|---|
| `packages/hud-traffic-light-hud-0.1.0.tar.gz` | 红绿灯抓屏包（不含歌词底座） |
| `plugins/hud-traffic-light-hud/light_capture` | arm64 抓屏识别程序（sha256 `08be34d3…6b92`） |
| `plugins/hud-traffic-light-hud/start_light_capture.sh` / `stop_light_capture.sh` | 启停抓屏（停止时顺带 POST `/light/off`） |
| `plugins/hud-traffic-light-hud/install.sh` | 检查歌词底座、安装抓屏、补 `start_hud.sh` 钩子 |
| `plugins/hud-traffic-light-hud/uninstall.sh` | 只卸红绿灯，保留歌词 HUD |
| `plugins/hud-traffic-light-hud/test_light.sh` | 驻车自测显示（直接 POST 颜色/秒数，不是真实数据） |
| `plugins/hud-traffic-light-hud/src/` | `main.go`、`ocr.go`、内嵌字体、`go.mod`、`build.sh` |

## 4. 实施步骤（照做）

### 4.1 前置

1. 已安装 `hud-lyric-sync` 并看到 `INJECT_OK`（`/data/local/hud/hud/hud_daemon` 可执行）。
2. **驻车、挡位 P**。本包不会重启 `arcreator.service`，但建议车停稳再操作。
3. 把 `hud-traffic-light-hud-0.1.0.tar.gz` 传到车机 `/tmp/` 并解压：

```sh
mkdir -p /tmp/hud-traffic-light-hud
tar -xzf /tmp/hud-traffic-light-hud-0.1.0.tar.gz -C /tmp/hud-traffic-light-hud --strip-components=1
```

### 4.2 安装

```sh
sh /tmp/hud-traffic-light-hud/install.sh
```

看到 `LIGHT_CAPTURE_OK pid=...` 即已启动。脚本会备份旧 `light_capture`，安装 `light_capture` 与启停脚本；若 `/data/local/hud/start_hud.sh` 还没有拉起红绿灯的钩子会自动补上。

### 4.3 验收 A：先验证显示和接口（不用等真实红绿灯）

```sh
pidof light_capture
curl -s http://127.0.0.1:8100/state
sh /tmp/hud-traffic-light-hud/test_light.sh green 18
# 此时 HUD 左侧应出现绿色圆环 + 白色粗体“18”（只是显示测试，不是识别结果）
sh /tmp/hud-traffic-light-hud/test_light.sh red 30
sh /tmp/hud-traffic-light-hud/test_light.sh yellow 5
sh /tmp/hud-traffic-light-hud/test_light.sh off
```

- 三种颜色与数字应清晰、居中、无断节，且不会压住歌词。
- `off` 后 1 秒内圆灯消失。
- 停止抓屏：`/data/local/hud/stop_light_capture.sh`，`pidof light_capture` 应为空，HUD 立刻清灯。

### 4.4 验收 B：真实导航识别（本车截至 2026-12-23 未实测）

1. 手机连车机 CarPlay 或 CarLife，打开**带红绿灯倒计时的导航**（例如高德/百度车机投屏里的导航模式），确认中控屏上确实能看到红绿灯图标和倒计时，且不要切到倒车影像、设置页或弹窗遮住。
2. 看 `/data/local/hud/light_capture.log`；或停掉抓屏后手动抓一帧对照：

```sh
/data/local/hud/stop_light_capture.sh
XDG_RUNTIME_DIR=/run/platform/weston /data/local/hud/light_capture --debug /tmp/light_check.png
rm -f /tmp/light_check.png
/data/local/hud/start_light_capture.sh
```

`--debug` 会打印识别到的颜色、秒数和坐标；识别不到会返回 `none`。**手动抓的 `/tmp/light_check.png` 用完马上删。**

3. 识别成功时 HUD 圆灯亮起，约每 0.4 秒刷新一次；数字在两次刷新之间由 `hud_daemon` 每秒本地递减；灯消失后约 1.5 秒清空，4 秒内没有新数据也会过期。
4. 如果始终 `none`：先确认是 CarLife 导航画面且红绿灯确实显示在中控屏上，再尝试用 `HUD_CAPTURE_ROI="x,y,w,h"` 限制搜索区域（避免其它红/绿图标干扰），或确认屏幕没有遮挡/反光/夜间过暗。

## 5. 避坑（都是实做踩过的）

1. **当前车机上的固定绿色“18”不是真实数据**。那是测试时用循环 POST 保活的演示帧；本包**不包含**任何固定假数据的保活脚本。真实效果必须靠 `light_capture` 每 0.4 秒抓屏识别，看不到红绿灯就应该是空白。
2. **只有 CarLife 导航界面显示红绿灯时才有数据**。只开普通高德地图、后台导航、CarPlay 音乐页、倒车影像、系统弹窗时，screen 0 抓不到红绿灯，`light_capture` 返回 `none` 是正常现象，不是程序坏了。
3. **抓屏依赖 `LayerManagerControl` 和 `XDG_RUNTIME_DIR=/run/platform/weston`**。启动脚本不需要手写这个变量，程序会自己补；但如果你在 SSH 里手动跑 `--debug`，要像 4.4 那样带上，否则抓屏失败、日志里会有 `capture err`。
4. **必须用单实例**。两个 `light_capture` 同时跑会抢 `/dev/shm/hud_light_cap.png`，造成半张图/识别乱跳；程序用 `flock` 拦截第二个实例，遇到 `another light_capture is already running` 说明已经有一个在跑，不要强杀后反复重启。
5. **临时截图必须每次删掉**。`light_capture` 已在解码后立刻删除 PNG；不要再额外写定时截图脚本到 `/dev/shm` 或 `/data`。`cleanup_cache.sh` 也会在启停时清 `/dev/shm/hud_light_cap.png`、`.tmp`、`.lock` 和 `/tmp/hud_light_cap.png*`，并清理 `/tmp/hud_trace.log`、`/tmp/hud_perf.log`、`/tmp/hud_calls.log`。**不要删正在使用的 `/dev/shm/hud_rect.bin`**。
6. **不要频繁重启 AR 服务来“刷新”红绿灯**。红绿灯包只启停 `light_capture`，不碰 `arcreator.service`；如果灯不显示，先 `curl /state` 看 `lights` 是否为空、再看 `light_capture.log`，不要反复重启 AR（每次重启都会黑一下 HUD）。
7. **HUD 圆灯和歌词抢位置**。v81 的 `compose()` 已经处理：有灯时歌词宽度缩到 760，灯放 X=165；如果自己改 `HUD_LYRIC_MAIN_Y`、`HUD_LIGHT_X`、`HUD_LIGHT_SIZE`，改完必须看实车或抓屏，不要只看代码猜。
8. **不要往车速表那个框里挪**。车速表是原厂近景固定层，没有写入入口；我们只写 AR 远场叠加层（约 10 米），硬塞会错位、重影。灯和歌词同行放在远场是实测最稳的位置。
9. **OCR 可能误识别**。屏幕上出现红色大圆、绿色路牌、白底大数字时可能误触发；用 `HUD_CAPTURE_ROI` 把识别区限制在 CarLife 导航红绿灯所在的局部区域，并在真实路口观察是否跟实际灯色/秒数一致。画面同时出现多个灯时当前只画第一个。
10. **它不是 CAN 级同步**。抓屏 + OCR 有约 0.4 秒延迟，且只适用于“屏幕上已经显示出来的红绿灯”；原厂仪表、HUD 自带红绿灯数据、CarPlay 私有层并不在本方案覆盖范围内。不要把它当自动驾驶/安全提示依据，实际路口以肉眼和交通信号为准。
11. **装之前先确认底座是 `hud-lyric-sync` 这套**。如果车机装的是旧的 `hud-inject-1.0` 或旧手机推流版，`/data/local/hud/hud/hud_daemon` 可能不存在或协议不同，先按歌词文档装好底座，再装本包。
12. **回滚**：只卸红绿灯用 `sh /tmp/hud-traffic-light-hud/uninstall.sh`（会停抓屏、删临时 PNG、清灯、把 `start_hud.sh` 里的钩子去掉，保留歌词功能）；要全部恢复原厂，先卸本包，再跑 `hud-lyric-sync/uninstall.sh`。

## 6. 验证状态（如实标注）

- 已验证：v81 圆形红绿灯徽标在实车 HUD 上显示正常；粗体数字“18”笔画连续、无断节；三套配色和居中算法；`/light`、`/light/off` API；停止抓屏清灯；临时 PNG 解码后立即删除；合成图测试中 0–9 与 10/12/24/38/59/87/99/105/180/240/299 全部识别正确。
- 未实车验证：真实 CarLife 导航画面里出现红绿灯时的连续识别与倒计时准确度（本车当时未开导航，整屏检查返回 `none`）。车友首次使用请按 4.4 自测，并把实际路口的识别情况反馈到仓库 Issue。