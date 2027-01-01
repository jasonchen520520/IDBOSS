# IDBOSS ID4 打转向自动360（turn360-blink）

低速打左 / 右转向灯，自动弹出原厂 360 的对应侧向视图；灯停后延时自动关闭。**纯脚本守护，不注入 HMI、不 Java attach、不改车机布局、不重启任何服务、不重启车机。**

## 一句话效果与边界（说真话）

- **已实车打通**：左转向灯 + 低速（实测 0~14 km/h）自动弹原厂侧向画面，15 分钟测试窗口内 **4 次请求 4 次弹出（100%）**；后面一路加速到 **81 km/h** 的 7 分钟多里全程 `notActive`，**零误弹**。
- **原厂硬边界没破**：车速到 **16～17 km/h**（实测 `17.02 km/h` 时 `parkingState` 被原厂从 `activeNormal` 强制打回 `notActive`、`parkingRestriction = SPEED`、视频包停流）时，原厂后台 `carservice_app`（`viwics.service`）会把 360 强制收回。这是**原厂安全策略**，官方 REST 接口绕不过去；本插件**不去破解固件、不硬顶**。
- 本插件在速度锁上的做法：一旦画面被原厂在较高车速或伴随 `SPEED` 限制打断，就进入**速度锁存**，不再在 14～17 km/h 之间反复撞锁，直到车速降回 **`rearm_speed`（默认 ≤10 km/h）** 才重新允许自动弹。

## 默认行为

1. **何时弹**：转向灯正在闪烁（兼容原厂 0.4s 亮 / 灭交替相位，用 1.2s 时间窗判定）、实时车速新鲜且 **≤14.0 km/h**、泊车当前 `notActive`、未处于退避/锁存。
2. **弹什么（1.1.5 实车确认当前默认）**：先 `POST systemStates {"parkingState":"activeNormal"}` 并回读激活，再 `POST /parking/viewSwitches/` 请求 `frontView` + `vpsMode=bumperProtection` + `vpsBirdView=2D_BirdView`（左右转向相同）。实车照片确认：右侧大屏为宽视野前部摄像头画面，左侧鸟瞰，**没有黄绿红距离线**。`config.json` 的 `left_view/right_view/left_vps_mode/right_vps_mode/view_bird` 支持热改；原厂模式里 `crossing` 视野宽但带原厂距离线，`parkBox` 不带线但视野偏窄，`parallelToRoad` 带线，`bumperProtection` 是实测“宽视野+不带线”的组合。
   - **开关 360 后回 CarLife（边界说清楚）**：只读轮询 `displaymanagement`（`::1:49600`）的 `currentVisibleSurfaces`，在日志和 `/state` 里记录 `carlife_before_open` 与 `carlife_after_close`。插件不 attach HMI、不替别的插件写布局；收回 360 后若 CarLife 投屏面回到前台，CarLife 全屏插件自身的 `watch.sh` 会自动恢复铺满。
   - 说明：原厂 `views` 状态里 `vps` 可能回显合成映射，不代表实际画面；以实车肉眼/照片为准，不拿 HTTP 200 冒充画面正确。
3. **何时关**：转向灯停止闪烁满 **10 秒**（`close_delay`）才发一次 `notActive` 收回。
   - 为什么默认 10 秒而不是 5 秒：大众轻拨转向灯只闪约 3 下就自动停，5 秒会把刚弹出来的 360 又马上关掉。
   - 重试最多 3 次（间隔 3 秒），关不动就放弃本轮，绝不死循环发关闭。
4. **不抢开、不乱关**：
   - 用户手动打开的 360，插件全程不碰（不关、不重复发请求）。
   - 用户手动把插件拉起的 360 关掉：插件进入退避（默认 15 秒冷却 + 必须本轮灯灭 ≥1.5 秒），不会像旧测试脚本那样 0.5 秒就抢回来。
   - 车速读取不到或超过 1.5 秒未更新：视为未知，**一律禁止自动弹**。
   - 双闪默认**不**触发（避免应急停车打双闪抢屏；可设 `allow_hazard: true` 开启，映射左视图）。
5. **不会把守护变成“拉死车机”的元凶**：
   - 单实例 `flock`（`state/turn360-blink.lock`），重复拉起直接退出，不留双进程。
   - `manifest.json` 写死 `reload_on_hmi: false`（HMI pid 变化绝不重注入/重拉插件），`restart.max_retries: 2`（异常退出最多自动重试 2 次，超限由底座写 `.failed` 本次通电不再拉，不会无限拉车机）。
   - 零 `systemctl`、零 `reboot`、零杀原厂进程、零 Java attach；内置连续异常计数，主循环连续 50 次内部异常自行退出交给底座有限重试，不在循环里死转。
   - 发送开启指令前做**二次实时车速 + 泊车状态门控**：车速未知或已超 `open_speed`、或画面已被别人打开，直接放弃本次请求，不计失败。

## 安装（推荐商店在线装）

1. 车机连上 Wi-Fi/热点能访问商店，浏览器打开 `http://<车机IP>:8091`。
2. 「仓库」→「同步目录」（底座 1.6.2 会自动走最新版本标签拉取清单）→ 找到 **「IDBOSS ID4 打转向自动360」**（`turn360-blink`）→「在线安装」。
3. 到「插件」页点 **「启用」**（包内 `enabled=true`，底座 `idboss.sh` 20 秒内自动拉起；也可 SSH 执行 `/data/idboss/idboss start turn360-blink` 立即拉起）。

前置：IDBOSS 底座 + `/data/idboss/py311/bin/python3`（底座自带），**不需要 ADB、不需要 Java、不需要外网**。

## 验收（不用一直试车）

```sh
# 1. 进程与底座状态（应为运行、启用=1，且无重复进程）
/data/idboss/idboss status | grep turn360-blink
ps | grep turn360-blink | grep -v grep

# 2. 健康检查（本地只读端口 127.0.0.1:47710）
curl -s http://127.0.0.1:47710/health
# 看：ok=true（blink_ok 与 parkingReachable 均真）、blink_ok=true

# 3. 状态快照与事件日志
cat /data/idboss/state/turn360-blink-status.json
tail -30 /data/idboss/state/turn360-blink.log
```

实车使用：低速（≤14 km/h）打左转向灯应在约 1 秒内弹出画面，停灯约 10 秒后自动收回；急加速超 17 km/h 被原厂收回后不会在 15～16 km/h 反复弹跳。

## 参数修改（热生效，不用重启）

编辑车机 `/data/idboss/plugins/turn360-blink/config.json`，保存后 **5 秒内自动生效**（状态不丢）：

| 参数 | 默认 | 含义与限制 |
|---|---|---|
| `open_speed` | `14.0` | 允许自动弹的最高车速 km/h（代码硬限制在 2.0~15.0 之间，防手滑设太高老撞原厂锁） |
| `rearm_speed` | `10.0` | 被速度锁打断后，车速降到 ≤ 此值才重新武装（自动限制比 `open_speed` 至少小 1） |
| `close_delay` | `10.0` | 停灯后保持秒数（3.0~60.0 秒） |
| `blink_window` | `1.2` | 判“还在打灯”的时间窗秒数（0.6~3.0 秒） |
| `allow_hazard` | `false` | 双闪是否也弹（默认 false） |
| `external_close_backoff` | `15.0` | 用户手动关闭后的基础冷却秒数（5~120 秒，且需灯灭 ≥1.5s） |
| `health_port` | `47710` | `127.0.0.1` 只读健康接口端口（不可外部访问、无写接口） |

> 注意：`config.json` 位于插件安装目录内，**通过商店在线覆盖更新新版本会替换回包内默认值**（这是 `install_pkg` 先删旧目录再拷新目录的机制决定的）。若需升级后保留自定义参数，升级前先记一下自己的 `config.json` 数值。

## 数据落盘与残留（全部只在 `/data`）

- `/data/idboss/state/turn360-blink.log`（自滚动，>128KB 轮转为 `.log.1`）
- `/data/idboss/state/turn360-blink-status.json`（2 秒刷新一次状态快照，原子替换写入）
- `/data/idboss/state/turn360-blink.lock`（单实例锁文件）
- `/data/idboss/state/turn360-blink.log` / `state/<id>.log`（框架自身重定向日志，正常为空或仅 1 行启动信息）
- **绝不写 `/tmp` 或 `/dev/shm`**；插件目录下也不生成 `__pycache__`（`-B` 运行）。

## 停用 / 卸载 / 回滚

- **商店「停用」**：底座商店直接用 `SIGKILL` 杀进程（不调 `cleanup.sh`）。若被强杀时画面正好开着，360 只是停在原厂当前画面（不影响驾驶、不重启车机），按原厂方式关掉即可。
- **命令行正常停用（推荐）**：`/data/idboss/idboss stop turn360-blink` —— 发 `SIGTERM`，守护捕获后**只在自己拉起了画面时**发一次 `notActive` 恢复 `notActive` 再干净退出，`cleanup.sh` 精确按 `argv[0]=python3` + 末参脚本路径校验清进程，绝不误杀 shell 或其他进程。
- 卸载：先停用，再删 `/data/idboss/plugins/turn360-blink/`（可选删 `/data/idboss/state/turn360-blink*`）。不影响原厂泊车与 360。

## 离线自检

源码自带纯逻辑 + AST 红线自检（在任意有 Python3 的机器上跑，不连车机、不写文件）：

```sh
python3 -B daemon.py --selftest
```

覆盖：只弹一次、10s 延时关、车速未知/超 14 不开、17 km/h 速度锁存与 ≤10 km/h 重武装、人为关闭退避与灯灭重武装、不动用户手动 360、双闪开关、连续失败指数退避、状态未知冻结、AST 零 `subprocess`/`os.system`/`os.kill` 与路径红线。
