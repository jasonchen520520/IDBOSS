# IDBOSS vw-id-vwhub（VW HUB 插件框架 + 原生车机页面）

## 这个插件干什么用

大众车机的插件管理框架 + 原生 HMI 页面。通过 Java agent 注入 HMI，在应用网格里注册一个「VW HUB」入口，页面用来显示车辆状态、极智灯光设置和功能插件开关。

## 工作方式

原生页面本身**不直接读车机文件或总线数据**，而是作为本地 `lamp-panel` 网页服务的客户端，默认请求 `http://127.0.0.1:8080`。lamp-panel 没启动或接口不可达时，页面保持空值 / 演示状态，不伪造实时车况。

## 对接的本地接口

| 接口 | 用途 |
| --- | --- |
| `GET /api/state` | 功能插件列表与开关状态 |
| `POST /api/toggle?id=<id>&action=on/off/pause` | 切换插件开关 / 全部暂停 |
| `GET /api/charging` | 动力电池电量、充电状态、充电功率 |
| `GET /api/vehicle` | 剩余续航、总里程、方位等 |
| `GET /api/brightness` / `POST /api/brightness?v=<n>` | 极智灯光灯带亮度 |
| `GET /api/minlimit` / `POST /api/minlimit?v=<n>` | 超速提醒门槛 |
| `GET /api/scanms` / `POST /api/scanms?v=<n>` | 白框修复扫描周期 |
| `GET /api/version` | 服务版本 |

## 目录与源码位置

| 路径 | 内容 |
| --- | --- |
| `native-agent/src/vwhub/` | `VwhubAgent.java`（agent 主体）、`VwhubPremain.java`（premain 注入）、`PluginPage.java`（原生页面）、`RoundRectCache.java` |
| `native-agent/deploy/` | 部署脚本 `boot.sh`、清单 `MANIFEST.MF`、图标 |
| `plugins/` | 框架下挂的功能插件清单（如 `20-smartlight/manifest`） |
| `bootstrap.sh` / `snapshot.sh` | 引导与快照脚本 |
| `ORIGINAL-README.md` | 上游原始说明（含 Java 编译命令） |

## 上游溯源

- 上游作者：`copyleft-1`
- 上游仓库：https://github.com/copyleft-1/vw-id-vwhub
- 配套网页服务：https://github.com/copyleft-1/vw-id-lamp-panel
- 语言：Shell / Java
- 搬运到 IDBOSS：`jasonchen520520`，源码原样保留。

## 状态与风险

- **未在 ID.4 CROZZ / 3001 实车验证**；编译需自备对应车机版本的 `hmi.jar`、`osgi.jar`（不随仓库提供）。
- 注入后需重启 HMI 生效；lamp-panel 需单独部署并监听 `127.0.0.1:8080`。
- 仅用于个人学习与自有车辆实验，风险自负（见 `DISCLAIMER.md`）。
