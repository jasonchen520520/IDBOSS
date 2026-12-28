# IDBOSS HUD 歌词同步（0.4.0）

> 状态：**ID.4 CROZZ 固件 3001 / HMI HCN1.1.153 / 1560×700 / AR-HUD**。
> 0.4.0：**蓝牙媒体歌词上 HUD 已实车验证**；手机蓝牙播放与 CarLife 共用同一条 HUD 歌词链，只显示在 AR-HUD，不投中控屏。红绿灯倒计时已移除（`HUD_CAPTURE=0`，不抓屏不落截图）。
> 核心件：`libar_hud.so` build66（35,184B，sha256 `acb15266…7b8dd`）；daemon 0.3.0；`bt_hud_lyric.py` v6.2（10Hz 快扫 + 2Hz 全堆回退、32 位时间戳回绕自动纠偏、2.5 秒卡滞自动 resync、keepalive TTL 续期、日志不写歌词正文）；看守 v5.7（蓝牙/CarLife 准入、断连清屏停后台、AR 单服务自愈、收到 TERM 保持待命、自动拉起蓝牙歌词脚本）；歌词主行 Y=440。
> 已上架 IDBOSS 商店（0.4.0）；首次安装仍须 root + SSH，**驻车 P 挡时操作**，商店包在线安装后由插件入口同步 daemon/脚本并拉起看守。

把手机蓝牙媒体与 CarLife 的逐句歌词投到原厂 AR-HUD 远场层；歌词/抓屏临时文件只走内存盘用完即删，车机不留调试文件，日志不写歌词正文。

- 从零到上完整手册（含 root/SSH/ADB/避坑/完整性核查）：**[docs/HUD歌词同步-方案步骤与避坑.md](../../docs/HUD歌词同步-方案步骤与避坑.md)**
- 商店包：`packages/hud-lyric-sync-0.4.0.tar.gz`
- 完整源码包：`packages/IDBOSS-HUD歌词同步-0.4.0.tar.gz`

## 0.4.0：蓝牙歌词上 HUD + 移除红绿灯

- **蓝牙歌词同步**：从 `btapp` 匿名 rw 堆区按 AVRCP 媒体通知 TLV（`01 00 6a 00`，8 字段，字段1=当前歌词行、字段8=曲目 id）读取当前句，推送到 `hud_daemon` 的 `/lyric`；10Hz 快扫最近地址附近 + 2Hz 全堆 16MB 回退，0.8 秒续期 TTL，日志只记 `new-line id=...` 不记正文。
- **修卡住不动**：蓝牙歌词时间戳是 32 位微秒会约每 71.6 分钟回绕，且 `btapp` 堆里同时残留多首旧歌 TLV；v6.2 用 wrap-safe delta 选最大前进块，2.5 秒无新句自动两步 resync（先取 raw 最大时间戳，再在该基准上取回绕后最新），解决“卡在上一句/误选旧曲目”。
- **红绿灯移除**：`start_hud.sh` 改 `HUD_CAPTURE=0`，删除 `HUD_LIGHT_*` 导出；`hud_watcher.sh` v5.7 不再起 `light_capture`，只保留歌词；清理脚本清掉旧抓屏残留与临时文件。
- **锁车后再上车**：看守在蓝牙连接/A2DP 或 CarLife 连接、蓝牙媒体播放时自动拉起 `bt_hud_lyric.py` 与 `hud_daemon` 并 `/on`，断连清屏停后台并清缓存；收到 TERM 不退出保持待命；播放中 AR 无探针/失效时按红线受控重启 `arcreator.service`。
- **商店托管**：`idboss/run.sh` 升级为同步 daemon、`bt_hud_lyric.py`、`hud_watcher.sh`、`start_hud.sh`、`cleanup_cache.sh`、`stop_hud.sh` 到 `/data/local/hud`，自动重启看守加载新逻辑。
- **验证状态**：蓝牙播放逐句同步已实车验证（2026-12-28）；CarLife 歌词直读当前行 0.2.9 已实车验证；锁车后再上车自恢复为代码与进程自愈验证，未完整实车验收。

## 参考与致谢

- 导航门控用到的三个车机只读接口（`1337` guidanceActive、`49501` guidance/drivingContexts、`49533` smartphoneintegration）与 `rsi-send /drivingstate/vehicleDynamics/` 驻车判定，参考 [`jackyyc/id-traffic-external-phone`](https://github.com/jackyyc/id-traffic-external-phone) 的公开资料；该仓库无 LICENSE，**本插件只调用车机系统接口，未复制其代码**。
- root / 持久化钩子的做法与 [`vw-id-headunit-lab/icas3-agl-root`](https://github.com/vw-id-headunit-lab/icas3-agl-root)（MIT）互为印证。
- 更多外部开源项目与可用插件清单见 [docs/外部开源参考与可用插件清单.md](../../docs/外部开源参考与可用插件清单.md)。

## 0.3.0：倒计时时间戳修正 + 手机流体云红绿灯接入（云电脑待实车）

- **倒计时慢 2 秒根因**：抓屏+识别要 1～2 秒，旧代码把识别完成时刻当作倒计时起点，等于把旧读数再从头倒数；改为用截屏命令发起时刻 `tStart` 作为灯态时间戳，识别耗时由本地按秒递减自动扣掉。
- **手机流体云红绿灯桥**：车机 `hud_daemon` 新增 UDP 47801 监听，接收手机端 `IDBOSS流体云红绿灯桥` App 广播的 `{"color":"red|green|yellow","sec":32}` 灯态，直接按手机流体云读秒显示，不走截屏；同色同秒重复包不重置时间戳，4 秒没更新自动熄灭。
- **手机端**：真我 GT7 Pro 用 realme UI 7.0 的流体云「驾车红绿灯提醒」，App 通过无障碍读取胶囊/通知文字并解析灯色+秒数，通过 UDP 广播发给车机；未解析到文字也会把原文发给车机写日志供实车校准。
- **状态**：包已放云电脑，尚未装车验证；0.2.9 的歌词直读当前行修正保留。

## 0.2.9：歌词跟原词不同步修正（实车验证）

- **根因**：CarLife 某些音源（如 QQ 音乐经 CarLife 投屏）的 `artist` 是「歌名 — 歌手」，`title` 本身就是**当前正在唱的那一行歌词**；旧逻辑却用歌名去搜 QQ 音乐 LRC，再按播放进度推算当前句，LRC 版本/分段与原音源不一致，导致 HUD 显示错句。
- **修正**：识别到「歌名 — 歌手」格式时，主行直接采用 CarLife `title` 当前歌词行，不再按 LRC 时间轴推算；下一句才从 LRC 里取，并跳过已被当前行包含的重复半句。
- **实车验证（2026-12-28）**：`/state` 的 `lyric.text` 与 CarLife `playbackItems.title` 连续一致（如「如果心声真有疗效 谁怕暴露更多」「整条街都是恋爱的人」）。

## 0.2.8：红绿灯读秒识别修正（实车验证）

- **样式三（深色圆角牌：上方彩色箭头圆 + 下方读秒）**：新增 `src/card.go`，识别箭头圆并读取正下方白字；多方向箭头牌优先取直行箭头读秒，不再把左转读秒当主读秒。
- **样式二（深色胶囊：左边箭头圆 + 右边七段数码管读秒）**：收紧取字窗口并补充深色底校验，加入 2D 闭运算把七段数字的断笔连上；主路口胶囊优先于远处圆牌。
- **防误报**：默认搜索区排除底部任务栏（CarLife 绿色应用图标不再被认成绿灯）；排除红圈白底路牌/图标；地图浅色底上的白字不再被当读秒。
- **实车验证（2026-12-28）**：实车抓屏 `green 22`（主路口直行胶囊）、`red 54`（直行胶囊）识别正确，真实导航牌 `5/7` 牌优先取直行 `7`。

## 0.2.7：实车红绿灯抓屏修复 + CarLife 歌词同步

- **红绿灯实车不显示根因 1**：`LayerManagerControl dump screen` 返回 rc=0 时 PNG 还没写完，约 200ms 后才由 weston 写完；旧逻辑立刻 `loadRGBA` 每帧失败，识别永远拿不到图。新增 `waitCaptureFile` 轮询到 PNG 出现 `IEND` 完整尾再解码。
- **红绿灯实车不显示根因 2**：CarLife 导航中实车三个导航接口 `guidanceActive=false`、`smartphoneRouteGuidanceActive=false`，旧导航门控直接跳过抓屏。现检测到 `49533` 会话含 `baiduCarlife` 即放行抓屏，轮询间隔 10s→3s，没灯时仍自动放慢到 1.2s 控 CPU。
- **歌词同步**：CarLife 某些音源 `title` 给当前歌词行、`artist` 给「歌名 — 歌手」；新增 `splitSongArtist` 正确搜 LRC 并缓存，按 `currentPlayPosition`（停 0 时本机时钟外推）取当前句/下一句，失败或纯音乐回退显示 `title`。
- **实车验证（2026-12-28）**：CarLife 导航画面下 `/state` 连续抓到 `green 11 → 4 → 11 → 1`；《我想大声告诉你》拉取 41 行 LRC，HUD 歌词随进度切换。

## 0.2.5：抓屏识别重写 + 红绿灯位置暂定 Y=580（待实车复测）

- **抓屏识灯修复（离线验证通过，明天实车上路确认）**：
  - 绿色识别放宽薄荷绿/青绿（`g≥130`、`g-r≥45`、`g-b≥25`、`b≤0.95g`），红/绿数字放宽淡粉白/浅绿白，填充率下限 0.38→0.20，修掉旧版把绿 43、红 101 全部漏掉的问题；
  - 新增纵向闭运算补 2~4px 扫描缝，加入七段数码管模板（`seg7Coverage` + `segMap`），支持 3 位读秒（daemon 两处上限 99→999），徽标数字颜色改用 `p.digit`，红/黄底上也能看清；
  - 用 1560×700 实际导航截图离线测试：红 `101` 与绿 `43` 均正确识别、无额外误报；`HUD_CAPTURE_DEBUG=2` 可开调试输出。
- **红绿灯位置**：`start_hud.sh` 按实车可见结果暂定 `HUD_LIGHT_X=700 / HUD_LIGHT_Y=580 / SIZE=70 / STRETCH=100`；此前 Y=675 落在 HUD 光路盲区看不到，Y=580 在 0 km/h 右侧偏上可见但底边被压，明天继续上车微调。
- **车机清理**：`cleanup_cache.sh` 增加自动清理旧调试脚本、备份副本、原型程序和独立抓屏残留，遵守“用完即清、不留垃圾”。

## 0.2.4：修正 build65 多写的上下翻转（歌词跑到上面/字倒着）
- 车机 AR-HUD 光路本身就带上下翻转，原车 build55 探针是 top-down 坐标直接绘制、没有翻转。
- build59 起误加的 `ry = g_sh - (ry + rh)`（擦除循环里的 `ky` 同样误加）会把歌词翻到玻璃上方且上下颠倒。0.2.4（build66）删掉两处翻转，其余 4096 逐条擦除/空帧擦除逻辑保留。
- 配套 daemon 0.2.3 非播放清空逻辑，旧播放器不再留残字。

## 0.2.3：修复旧歌词残影 + 冷启动自愈

- **旧歌词残影（切播放器/昨晚歌词留在玻璃上）**：0.2.2 的 `libar_hud.so` build64 有两处擦除漏洞：① 只记上一帧前 2048 个矩形，长歌词最多 4096 个，后半截永远擦不掉；② 收到空帧（断开/暂停/切歌清屏）时提前返回，根本不擦上一帧。build65 把上限提到 4096，空帧和 pump 帧也记入上一帧并执行逐条擦除。同时 daemon 的播放轮询增加会话状态门控：CarLife/CarPlay 会话是 paused/stopped 时直接清空歌词（旧播放器自动连上但没播放时不再把旧歌信息留在 HUD），每 400ms 查一次会话状态，避免高频请求。
- **冷启动第一次上车没歌词**：看守只在 `was_on=0` 时发一次 `/on`，daemon 被重启过后不再补发；`ar_guard` 只认 `arcreator.service` 是否 active，不检查 `libar_probe.so` 有没有真加载；`start_hud.sh` 在 `boot_hud` 漏起时也没有兜底拉起看守。v5.1 改为按 daemon PID 变化补发 `/on`、识别 active 但未加载探针的 AR 并受控重启、`start_hud.sh`/`boot_hud.sh` 都用 `/proc` 检查并兜底拉起看守；手机连接/播放状态判断先去掉空格并转小写再匹配。

## 0.2.2：只在导航时抓屏（扒 jackyyc 仓库学来的）

车机自带两个只读接口能判断"导航是不是在进行"：

- `1337 /navinterface/guidanceInformation?$fields=guidanceActive`
- `49501 /guidance/drivingContexts?$fields=activeRoute&$expand=0`

结论：**没在导航就完全不抓屏**（每 2 秒只做一次空转判断，几乎零占用）；一旦导航开始，自动恢复抓屏。接口在本车不存在时自动放行（fail-open），不会把功能弄死。开关 `HUD_CAPTURE_NAV_GATE=0` 可关，`HUD_CAPTURE_NAV_IDLE_MS` 调"多久没导航算空闲"（默认 90 秒）。

## 0.2.1：防拉爆 / 防卡顿 / 防撑爆（三条红线）

| 红线 | 做法 |
| --- | --- |
| 不能拉爆、不能无限重启 | AR 服务已锁 `FailureAction=none`，`.so` 崩了 systemd 不会反复拉起；看守 `hud_watcher` 每个会话最多拉 daemon 5 次，超了就不拉；AR 自愈最多 5 次、每次隔 20 秒，且重启前先校验 `FailureAction=none`，不是 none 直接拒；**全程只 doing 单服务 restart，绝不 reboot、绝不碰 vw-hmi** |
| 不能一卡一卡 | 抓屏默认 600ms 一次（原 400ms）；截屏子进程 `nice -n 19` 让原厂 HMI/导航先跑；连续 30 帧看不到灯自动降到 1200ms，一看到灯立刻回 600ms；单帧耗时超 1.5 倍间隔就把间隔翻倍（上限 2 秒）；开机先热身 5 秒再抓；实测 x86 单帧 24ms（含截屏进程），车机按更慢算也不会占满一核 |
| 不能把盘撑爆 | 截图只走 `/dev/shm` 且每帧即删；`hud.log` 启动前压到 512KB、`cleanup_cache` 超 512KB 截断；导航日志 `hud_nav.log` 自己限制 256KB 只留尾部 100 行；安装备份目录只留最近 2 个、旧二进制各留 1 个 |

## 0.2.0：两套源码合并成一个包、一个进程

**以前是两个包两套源码**：`hud-lyric-sync`（歌词 + 画灯）和 `hud-traffic-light-hud`（独立进程 `light_capture` 抓屏识灯）。装车要装两次，字体 TTF 各带一份，两个进程各自维护状态、各自加锁。0.2.0 合并成一套：

| 合并项 | 做法 |
| --- | --- |
| 抓屏识灯 | 原 `light_capture` 的识别代码整体并入 daemon（`capture.go` + `capture_ocr.go`），作为 daemon 内一个 goroutine，不再单独起进程 |
| 传数据 | 原来抓屏进程走 HTTP POST `/light`，现在是进程内直写状态，少一次网络和一次 JSON 序列化 |
| 字体 | 只保留 `bitmap.go` 里的一份内嵌 TTF，识别模板复用同一份 `fontData`，包里少 1.5MB |
| 截图落盘保护 | 0.1.12 那套（只在 /dev/shm、每帧即删、每 25 帧扫残留、余量 <8MB 暂停、连续 10 次失败歇 3 秒）原样保留在 daemon 里 |
| 状态来源 | 新增 `src` 字段区分 `capture`（抓屏）/ `nav`（CarLife 导航接口）/ `api`（外部推送）。规则：**外部来的灯优先**，抓屏只在没灯、灯过期、或上一条也是抓屏时才写；抓屏“看不到灯”只清自己放的灯，不会把导航送来的灯抹掉 |
| 清理 | 新版 `start_hud.sh` / `install.sh` 会先 kill 掉旧 `light_capture`、删它的脚本和 `/dev/shm` 残留图，不留双进程 |

合并后自测（x86 版同一份源码，喂合成图）：抓屏稳定输出 `capture red 18`，状态里 `src=capture`；外部 POST 绿灯 30 秒时抓屏不抢，4 秒过期后自动接管；全程 `/dev/shm` 只剩 `.lock`，无截图残留。

## 0.1.11 修复（徽标放到数表右侧被横贯黑带切断）

- **现象**：红绿灯徽标挪到数表（`0 km/h`）同一行右侧后，玻璃上总有一条横着的黑带把 18 切成两半；徽标越靠近数表越明显，换个 y 也躲不开。
- **根因（三处，都在我们自己的代码里，跟屏幕/硬件无关）**：
  1. **主因：`libar_hud.so` 每帧擦整块并集 bbox。** overlay 模式下每次绘制前先 `clear_box(上一帧整块外框, a=0)`；`clear_box` 是 `glScissor + glClear`，**不做 alpha 混合**，a=0 也把 RGB 写成 0。这块外框从歌词行（Y≈400）一直罩到数表行（Y≈690），正好横跨徽标所在的那条带，擦完只重画字和绿牌，框里没被重画的像素就露成黑的 —— 看起来就是黑带切 18。
  2. **启动黑块**：daemon 每次启动先连发 24 帧 `{x:100,y:150,w:940,h:340,a:0}`，同一个 `glClear` 路径，等于在屏幕中间盖一块 940×340 的黑板。
  3. **band 裁切**：`/dev/shm/hud_band`（或 `HUD_BAND` 环境变量）一旦有值，`draw_rects()` 会把 band 区间内的矩形**整段裁掉**，非 overlay 模式还会把 band 外整屏刷黑 —— 正好横切。
- **修复**：
  - `ar_hud.c` 改成**逐条擦除**：只擦「上一帧有、这一帧没有了」的那几条矩形，并集 bbox 擦除彻底删掉；布局不变时一条都不擦。新增 `HUD_NOERASE=1` 可整关擦除。
  - `band_refresh()` 默认直接返回 inactive，`HUD_NOBAND=1` 为默认值；要复现老行为才显式 `HUD_NOBAND=0`。
  - daemon `HUD_START_CLEAR` 默认改 0；整宽歌词清屏带 `HUD_NO_CLEARBAND` 默认改 1（不再画 1120 宽的 a=0 带）。
  - 红绿灯徽标仍为实心绿牌 chip（`HUD_LIGHT_STYLE=chip`），数字深色压在牌上，不会被自家的内填充看成"被切开"。
- **验收要点**：`grep HUD_BUILD /tmp/hud_ar.log` 应为 `HUD_BUILD 64`；`ls /dev/shm | grep hud_band` 应为空；玻璃上 18 完整、四周无横黑带、无彩色碎条。
- **包**：`packages/IDBOSS-HUD同步红绿灯倒计时-0.1.11.tar.gz`（daemon、`libar_hud.so`、`start_hud.sh`、`src/`、`idboss/manifest.json` 有变化，安装脚本与看守不变）。

## 0.1.10 新增（车机屏调歌词亮度）

- **跟随原车 HUD 亮度**：daemon 每 1.5 秒读车机原厂 `displaycontrol` 服务的 `hud` 显示对象亮度（0-100），按 `b×255/100` 映射到歌词亮度。用户在车机屏「车辆 → 内部 → 抬头显示 → 亮度」调原厂 HUD 亮度，歌词跟着变亮/变暗，无需手机。
- **新接口/模式**：`POST /level?level=follow` 切到跟随原车（level=-2，落盘 `hud_pref.json`）；原 `level=auto`（白天/夜间自动）和 0-255 手动仍保留；`GET /state` 新增 `hud_original` 字段显示读到的原厂亮度。原厂接口读不到时自动回退白天/夜间，不影响歌词。
- **实车验证**：`/state` 返回 `"level":-2,"effective":255,"hud_original":100`；歌词出词正常。原厂 HUD 亮度滑条变化联动需实车拨动滑条确认。
- **包**：`packages/hud-lyric-sync-0.1.10.tar.gz`（仅 daemon 与源码/README 变化，其余与 0.1.9 相同）。

## 0.1.9 修复（重启后歌词不丢）

- **现象**：车机重启后进 CarLife 播放歌曲，歌词没出来。现场查实 `arcreator.service` 开机约 9 秒因原厂 `std::stod` 异常退出（状态 `failed`、`MainPID=0`）；`hud_daemon` 有歌词、看守也发了 `/on`，但 AR 渲染进程没起来；旧看守按红线不碰 AR，所以一直不恢复。
- **修复**：看守 v5 增加受控自愈——只在 **CarLife 已连接且 `playbackState=playing`** 时，若 `arcreator.service` 为 `failed`/`inactive` 且 `FailureAction=none`，才重启 `arcreator.service` 单服务；20 秒冷却、连续播放最多 5 次，暂停/断开后重置。没连 CarLife、暂停、断开时只做只读探测，绝不重启 AR；不重启 `vw-hmi`、不做整机重启。
- **实测**：播放中执行 `systemctl stop arcreator.service` 模拟失效，看守 2 秒内拉起 AR，随后 `HUD_RECT_LOAD`/`HUD_RECT_SWAP` 正常、歌词继续同步；未播放/断开路径不会进入重启逻辑。
- **包**：`packages/hud-lyric-sync-0.1.9.tar.gz`。

## 0.1.8 修复

- **歌词不再左右跳**：去掉红绿灯状态切换时把歌词中心从 560 挪到 634 的逻辑；歌词恒定居中在 X=560、宽 1040，红绿灯在 Y=655 下方独立显示。daemon sha256 `5b408569e00b…06b7b`（md5 `984ba1e48d074dac7c19c5999244b2e5`）。
- 相对 0.1.6 其余内容不变（0.1.6 补齐项如下）。

## 0.1.6 相对 0.1.5 补齐了什么

1. 安装脚本补齐 `boot_hud.sh`、`blank_welcome_1225x490.png`、`patch_ar_creator.py`：自动生成保留欢迎亮度的补丁本体（本车原厂 AR_Creator 4 字节打补丁，MD5 应为 `9855e70f…`），不再依赖手工已有文件。
2. 自动把空白欢迎图 `mount --bind` 挂上，并幂等写入 `/lge/app_rw/wlan/boot-root.sh` 的 `IDBOSS-HUD` 开机钩子；`uninstall.sh` 会移除钩子并还原。
3. `start_hud.sh` 参数改为实车终值：`HUD_LYRIC_MAIN_Y=440`、`HUD_LIGHT_X=560`、`HUD_LIGHT_Y=655`、`HUD_LIGHT_SIZE=46`；去掉自动 `/on`（由看守在会话连上时发，避免断开清屏后被重新开启）。
4. 包内 `hud_watcher.sh` 为 v5、`cleanup_cache.sh` 为终版（v4 会话准入、清屏停后台、清缓存、空闲不拉任何东西）。

## 快速命令

```sh
mkdir -p /tmp/hud-lyric-sync
tar -xzf /tmp/hud-lyric-sync-0.1.9.tar.gz -C /tmp/hud-lyric-sync --strip-components=1
CONFIRM=YES sh /tmp/hud-lyric-sync/install.sh
# 看到 INJECT_OK 即成功；失败自动回滚原厂 AR 与钩子
```

验收：

```sh
sh /data/local/hud/hud_doctor.sh
pidof hud_daemon hud_watcher
grep libar_probe.so /proc/$(systemctl show -p MainPID --value arcreator.service)/maps
systemctl show arcreator.service -p FailureAction   # 必须是 none
curl -s http://127.0.0.1:8100/state
```

急停：`touch /dev/shm/hud_off`；恢复：`rm -f /dev/shm/hud_off`；完整恢复原厂：`sh /tmp/hud-lyric-sync/uninstall.sh`。

## 关键避坑

1. 原厂 `arcreator.service` 是 `FailureAction=reboot-immediate`；本包改成 `none` 并清空 `ExecStartPre`，靠 `/vw/arcreator_override.conf` + `/vw/hmiroot.sh` + `/run` drop-in 持久化，**别删 `/vw` 两处**。
2. `imu.txt` 用 `cat >` 覆写保留 SMACK，不要 `rm` 后新建；原厂备份 `/data/local/hud/imu.txt.orig`。
3. 探针锁定 build55，不要用重编的 build56dbg/62/63（读回自检/SEGV 已判坏）。
4. 不要删 `/dev/shm/hud_rect.bin`；清屏靠写空帧。
5. 看守只允许动我方 `hud_daemon`/`light_capture`；只有 **CarLife 播放中、AR 服务 failed/inactive 且 FailureAction=none** 时才受控重启 `arcreator.service` 单服务（20 秒冷却、最多 5 次）；空闲/暂停/断开时只读探测，**不得重启任何东西，不得重启 vw-hmi/整机**。
6. 红绿灯、亮度补丁（本包自动生成）、空白欢迎图、开机钩子、播放中 AR 自愈都在 0.1.9 内；厂商 AR 二进制不随包分发，由本车原厂文件 4 字节打补丁得到。
