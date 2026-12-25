# IDBOSS vw-id-dvr-panel（行车记录仪面板）

## 这个插件干什么用

行车记录仪在车机上的预览与回放面板，分两部分：本地 Web 预览端 + 车机原生 HMI 插件。适配盯盯拍 DDPAI mini3s 一类记录仪热点。

## 功能清单

- **实时画面**：连接记录仪热点后在车机屏幕实时预览。
- **文件回放**：记录仪录像文件列表、回放、照片查看。
- **设置**：记录仪相关设置项。
- 原生插件通过 Java agent 注入 HMI JVM，在应用网格注册「行车记录仪」原生页面。

## 目录与源码位置

| 路径 | 内容 |
| --- | --- |
| `main.go` / `go.mod` | Go Web 预览端源码（端口 8090：实时画面、文件列表、设置页） |
| `dvr.html` | Web 端页面模板 |
| `agent/src/dvr/` | `DvrAgent.java`（agent 主体）、`DvrPremain.java`（premain 注入）、`DvrPage.java`（原生页面）、`DdpaiClient.java`（记录仪热点连接/取流）、`DvrAdapter.java`、`RoundRectCache.java` |
| `deploy/` | `install.sh`、`boot.sh`、`run.sh`、清单 `manifest`、`attach-loader.jar` |
| `config.example.json` | 配置模板；记录仪热点 SSID / 密码占位符需替换 |
| `ORIGINAL-README.md` | 上游原始说明（含编译、占位符替换步骤） |

## 需要自己填的占位符

- `DDPAI_MINI3S_XXXX`：记录仪热点 SSID（在 `DdpaiClient.java`、`main.go`、`config.example.json` 中搜索）。
- `CHANGE_ME`：记录仪热点密码。
- 也可在车机 `/data/dvr-panel-agent/dvr.conf` 写 `ssid=` / `pass=`（每行一项，权限 600），`DdpaiClient` 启动时优先读该文件，无需重编 JAR；`deploy/install.sh` 的 `--ssid` / `--pass` 会自动生成。

## 上游溯源

- 上游作者：`copyleft-1`
- 上游仓库：https://github.com/copyleft-1/vw-id-dvr-panel
- 语言：Java / Go
- 搬运到 IDBOSS：`jasonchen520520`，源码原样保留。

## 状态与风险

- **未在 ID.4 CROZZ / 3001 实车验证**；仓库不含原厂 `hmi.jar`、`osgi.jar`、固件或车辆私有数据。
- Java agent 编译需自备对应车机版本的依赖 jar；不要把真实热点密码提交回 Git。
- 仅用于个人学习与自有车辆实验，风险自负（见 `DISCLAIMER.md`）。
