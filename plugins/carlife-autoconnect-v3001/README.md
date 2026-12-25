# IDBOSS CarLife 自动连接（3001 适配版）`carlife-autoconnect-v3001`

> 状态：❌ **未在 3001 / HCN1.1.153 实车验证**。端点路径、字段名、connect 接受情况都还没坐实，先跑 `probe.sh` 只读核对，再启用守护。
> 适用：ID.4 CROZZ / 软件 3001 / HCN1.1.153 / 1560×700。其他固件别装。

## 干什么

手机连上车机热点、蓝牙并出现无线 CarLife 服务后，插件自动向车机本地连接管理服务发起一次 `connect`，省掉在屏幕上手点 CarLife 连接。

- 纯轮询，**不依赖** `rsi-subscribe`、不抓包（`tcpdump`）。
- 只读本地端点，唯一写动作是一次 `connect` 请求。
- 边沿武装：设备出现才武装；已经连着/正在连不打扰；用户手动断开后不自动重连，等下一次设备出现。
- 冷却期内不重复发起；带会话身份记账，只收自己这一轮的进程。

## 与上游 2995 版的差别

| 项 | 上游 jackyyc 0.1.2（2995） | 本版 v3001（待验证） |
|---|---|---|
| 触发 | tcpdump 抓热点广播，或 rsi-subscribe 订阅 | 轮询 49531/49533 本地端点 |
| 连接请求 | `rsi-send post /phoneconnectionmanager/connections` | 优先 rsi-send；不可用时降级 curl POST |
| 固件 | ID.6 X S2995 / HCN1.1.134 | ID.4 3001 / HCN1.1.153 |
| 实车状态 | 2995 旧 hook 方式验证过；BetterMEB 版未全验 | **未验** |

## 上车第一步：只读探测（不动状态）

```sh
sh /vw/carplay-fs/.../carlife-autoconnect-v3001/probe.sh
```

看输出确认四件事：
1. `pc-services` / `pc-devices` / `pc-connections` 是不是 200，JSON 长什么样；
2. CarLife 关键字（`baiduCarlife`）出现在哪个文件、字段叫什么；
3. `si-phoneInstances` / `si-sessions` 跟 49531 的设备是否对得上；
4. `rsi-send` 在不在。

快照落在 `/data/idboss/state/carlife-ac-probe/*.json`，带回离线对照。字段名跟脚本里 `pick_device` / `carlife_state` 的解析对不上时，先改 `daemon/watcher.sh` 的 awk/grep，别硬上车。

## 已知没坐实的点（风险清单）

- **connect 端点认不认**：`POST /phoneconnectionmanager/connections` 在 3001 是否接受 `{"device":...,"type":"connect","serviceType":"baiduCarlife"}`，未验证。被拒会记 `POST 被拒`，不会改系统。
- **自动跳前台**：连上后是否自动把画面切到 CarLife 前台，本插件不负责；可能连上了还停在桌面，需要另找打开/跳转动作。
- **服务/设备字段**：`connectionState`、`uri`、`deviceToReplace` 等字段名是沿用 2995，3001 可能不同，以 probe 快照为准。
- **手机侧**：车机发起请求后，手机 CarLife 不接管仍进不去；无线 CarLife 需在手机上允许后台运行。

## 配置（`config.json`，环境变量可覆盖）

| 键 | 默认 | 说明 |
|---|---|---|
| `poll_interval_sec` | 2 | 轮询间隔（秒） |
| `cooldown_sec` | 15 | 两次发起连接的最小间隔 |
| `connect_wait_sec` | 20 | 发起后等待 connected 的预算 |
| `service_type` | baiduCarlife | POST body 的 serviceType |
| `service_keyword` | baiduCarlife | 识别 CarLife 服务的关键字 |
| `pc_mgr_url` | http://127.0.0.1:49531/phoneconnectionmanager | 连接管理服务本地地址 |
| `si_url` | http://[::1]:49533/smartphoneintegration | 投屏集成服务本地地址 |
| `use_rsi_send` | true | 优先走 rsi-send，false 则用 curl POST |
| `rsi_send` | /lge/app_ro/bin/rsi-send | 原厂 RSI 客户端路径 |
| `device_uri` | 空 | 强制指定设备 uri，空则自动挑 |

## 文件构成

| 文件 | 说明 |
|---|---|
| `run.sh` / `cleanup.sh` | 插件入口 / 清理入口（supervisor 调用） |
| `manager/manager.sh` | 单实例锁、起停 watcher、就绪标记、清理记账 |
| `daemon/watcher.sh` | 轮询、边沿武装、冷却、发起连接、状态落盘 |
| `daemon/process.sh` | 子进程身份记账（pid + start tick + boot id） |
| `probe.sh` | 只读端点探测，上车先跑 |
| `config.json` | 端点与节奏配置 |

## 红线

- 不动 `/vw/hmi` 下任何原厂 JAR，不 `systemctl restart vw-hmi`，不整机 reboot。
- 只起自己这一轮的 watcher；停用/卸载走 cleanup，`cleanup.status=CLEAN` 再换版。
- 探测阶段一律只读；connect 请求逻辑未经实车确认前，不要开自启。
