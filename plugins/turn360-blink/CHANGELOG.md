## 1.1.5

**问题**
1.1.4 的 crossing 前部视野虽然宽，但大屏会叠加原厂黄绿红距离线，用户觉得像倒车辅助线；原厂不带线的 parkBox 模式视野又偏窄。

**解决了什么**
- 改用原厂 `bumperProtection`（前保险杠）视角模式：实车照片确认前部视野够宽，且画面没有黄绿红距离线。
- 保持 1.1.4 的连续反向转向立即重弹逻辑不变。

**本次更新了什么**
- `daemon.py` 版本 1.1.5：DEFAULT_CFG 的 left_vps_mode/right_vps_mode 默认改为 bumperProtection；自检 10b 同步更新。
- `config.json` 同步改为 bumperProtection；`manifest.json`、`CHANGELOG.md` 升到 1.1.5。
- `--selftest` 27/27 通过。

## 1.1.4

**问题**
实车反馈“打完左转向 360 出来了，关掉左转向、灯停后马上打右转向，360 不出来”。

**解决了什么**
- 根因：外部关闭后进入封锁（`block_until_blink_off=true` + 15 秒 `cooldown_until`），且只在灯灭 ≥1.5 秒后才解除；紧接着的反向转向被封锁挡住。
- 修正：外部关闭时记录当时转向方向（`block_dir`，1=左、2=右）；封锁期间若检测到立即改打反方向转向（左↔右，灯在闪），当场解除封锁、清零方向切换后的 3 秒开启节流，立即重新弹出 360。
- 保留原行为：同一方向持续打灯不抢开、15 秒退避 + 灯灭 ≥1.5 秒解除、自动关闭后短冷却 0.3 秒。

**本次更新了什么**
- `daemon.py` 版本 1.1.4：`Decider` 新增 `block_dir` 与 `opposite_turn_rearm` 分支；`on_close_result` 冷却 1.5s 调为 0.3s。
- 自检新增 4e “左转后马上打右转立即重新弹”，`--selftest` 27/27 通过。
- `manifest.json`、`CHANGELOG.md` 同步升到 1.1.4。


## 1.1.3（2027-01-01，实车抓屏验证并装车）

**问题**
用户指出大屏应显示前面视野，而不是左右视野。

**解决了什么**
- 大屏视角改为原厂“前部”：frontView + crossing + 2D_BirdView，实车抓屏确认左侧鸟瞰+右侧前摄像头完整出图。左右转向统一显示前部视野。

**本次更新了什么**
- daemon.py 1.1.3、config.json、manifest.json 同步；自测 26/26 通过；已上传并重启 turn360-blink，health 显示 version 1.1.3、ok=true。

## 1.1.2（2027-01-01，实车抓屏验证并装车）

**问题**
1.1.1 打转向能出左边鸟瞰小图，但右边大屏是黑的；用户反馈“先出来，然后右边大屏就灭了”。

**根因（车机真实抓屏对比实锤）**
用 LayerManagerControl 抓中控屏逐组对比：
- 仅 activeNormal 默认/单侧 sideViewLeft+2D_BirdView/crossing：右侧大屏全黑，仅左窄条鸟瞰图（抓屏约 245KB）；
- sideViewRight+2D_BirdView/crossing：同样右侧黑屏（约 248KB）；
- sideViewBoth+2D_BirdView+sideViewFocusFrontRear：显示原厂“左/右”视角，左边鸟瞰+右边左右两侧摄像头画面完整（抓屏约 835KB）；
- frontView+2D_BirdView+crossing：显示“前部”视角，左边鸟瞰+右边前摄像头完整（约 908KB）。
说明车机只对原厂“前部/左/右”视角输出完整摄像头视频，单侧 sideViewLeft/Right 参数 ECU 不输出右侧大画面。

**解决了什么**
- 默认视角改为左右转向统一用 sideViewBoth + sideViewFocusFrontRear + 2D_BirdView，右侧大屏出真实左右摄像头分屏画面。

**本次更新了什么**
- daemon.py 1.1.2：默认 left_view/right_view=sideViewBoth、left_vps_mode/right_vps_mode=sideViewFocusFrontRear；自测 26/26 通过。
- config.json、manifest.json 升 1.1.2；已上传车机并重启 turn360-blink，health 显示 version 1.1.2、ok=true。

## 1.1.1（2027-01-01，实车验证根因并装车）

**问题**
实车打转向后 ID.Light 流水正常、360 也能被拉起，但中央屏黑屏看不到画面。

**根因（实车组播计数实锤）**
1.1.0 的 viewSwitches 把 `vpsBirdView` 固定发成 `nothing`。车机 `eth0.3` 组播 `ff14::2:6:42800` 计数：
- 仅 activeNormal 默认 frontView+2D_BirdView：约 2457~2494 包/秒，满流；
- 切 sideViewLeft + vpsBirdView=nothing + noMode：掉到约 144 包/秒，黑屏；
- 切 sideViewLeft + vpsBirdView=nothing + crossing：约 698 包/秒，黑屏；
- 切 sideViewLeft/sideViewRight + vpsBirdView=2D_BirdView（vpsMode 无论 noMode/crossing）：均约 2508 包/秒，满流正常出图。

**解决了什么**
- request_view 默认改发 `vpsBirdView=2D_BirdView`；新增配置 `view_bird`（只允许 2D_BirdView/3D_BirdView，非法值回落 2D_BirdView，禁止 nothing）。左右转向均走同一鸟瞰视角，实车组播已证实左/右侧视角都能满流出图。

**本次更新了什么**
- daemon.py 版本号 1.1.1，open_with_view/request_view 增加 bird 参数并默认 2D_BirdView；config.json 增加 `view_bird: 2D_BirdView`；manifest.json 升 1.1.1。
- 离线自测 26/26 通过；已上传车机并重启 turn360-blink，health/state 显示 version 1.1.1、view_bird=2D_BirdView、ok=true。
# 更新记录

## 1.1.0（2027-01-01，本地离线自测通过，未装车）

**问题**
实车反馈“打左转向 360 能出来，往右打不出来”；同时用户希望 360 自动关闭后尽量回到之前的 CarLife 画面，并严禁插件守护把车机拉起/重启、严禁 HMI Java attach。

**解决了什么**
- 右转向视角请求顺序修正：原厂 `viwi.service.parking` 规范写明 ASG 不得请求当前报告为不可用的视角；1.0.0 在泊车 `notActive` 时先 POST `viewSwitches` 再 POST `activeNormal`，视角切换请求可能在 360 未激活时被忽略。1.1.0 默认 `open_first_then_view=true`：先激活 `activeNormal` 并回读确认、等 `view_settle_sec`（0.25s）后再发 `viewSwitches`。
- 视角与模式可热配置：新增 `left_view`/`right_view`（默认 `sideViewLeft`/`sideViewRight`）与 `left_vps_mode`/`right_vps_mode`（默认 `noMode`），`config.json` 保存 5 秒内热生效；非法枚举值自动回落默认，防误写。
- CarLife 回归只读可见性检测：新增 `CarLifeMonitor` 只读 `GET [::1]:49600/displaymanagement/displays/...` 的 `currentVisibleSurfaces`（判定名与 CarLife 插件一致的 `appconnect/carlife/baiducarlife`），记录开 360 前与关 360 后 CarLife 是否在前台并写日志和 `/state`。**本插件不做任何 Java attach、不写 CarLife 布局、不碰 CarLife 插件信箱**；CarLife 画面回到前台后的铺满由其自身全屏看守恢复。
- `/state` 与 `/health` 新增 `view_avail_vps`、`ecu_views`、`last_open_vps`、`last_open_mode`、`carlife_before_open`、`carlife_after_close`，便于上车一次只读看清右转向真实可用视角枚举。

**本次更新了什么**
- 修改 `daemon.py`（版本 1.1.0）、`config.json`、`manifest.json`（`reload_on_hmi:false`、`restart.max_retries:2` 原样保留）、`README.md`，新增本 `CHANGELOG.md`。
- 离线验证：`python3 -B daemon.py --selftest` 26/26 通过（含原状态机/限速/手动关闭不抢开/AST 红线 9a~9d 全部通过）；本地 IPv6 模拟 HTTP 服务验证请求顺序为 `systemStates` 先于 `viewSwitches` 且携带正确 `parkingClient`。
- 新包名 `IDBOSS-ID4-打转向自动360-1.1.0.tar.gz`（tar 顶层单一目录 `turn360-blink/`），不覆盖旧 1.0.0 包。
- 边界：尚未装车。右转向在实车上出哪幅画面需装车后肉眼确认；若仍不同，读 `/state` 的 `view_avail_vps` 后改 `right_view` 热调即可。
