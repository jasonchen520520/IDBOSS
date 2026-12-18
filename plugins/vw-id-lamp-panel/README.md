# vw-id-lamp-panel（灯光 / 车况 Web 控制台）

## 这个插件干什么用

跑在车机本地的轻量 Web 控制台（Go 静态单文件二进制 + PWA 网页），在车机热点网段用浏览器打开，集中看车况、调灯光提醒、管功能插件开关。

## 功能清单

- **车辆状态卡片**：动力电池当前电量、充电状态与充电功率、剩余续航、总里程、方位。
- **极智灯光提醒**：灯带亮度调节、超速提醒门槛设置。
- **白框修复扫描周期**：仅当 `borderfix` 功能启用时显示，用于调白框描边插件的扫描间隔。
- **插件开关面板**：功能插件列表、单项开关、全部暂停。
- **界面**：MD3 / 玻璃两套主题，浅色 / 深色切换，支持 PWA 安装到主屏。

## 目录与源码位置

| 路径 | 内容 |
| --- | --- |
| `main.go` / `go.mod` | Go Web 服务源码，`//go:embed` 内嵌网页与静态资源 |
| `page.html` / `sw.js` / `manifest.webmanifest` | 前端页面、PWA 离线缓存、清单 |
| `functions.example.json` | 插件开关对应的 `check/on/off` 命令模板，部署时改车机实际路径 |
| `certs/` | 仅占位证书，不含私钥；上 HTTPS/PWA 需自己生成替换 |
| `ORIGINAL-README.md` | 上游原始英文说明（编译、部署步骤） |

## 上游溯源

- 上游作者：`copyleft-1`
- 上游仓库：https://github.com/copyleft-1/vw-id-lamp-panel
- 语言：HTML / Go
- 搬运到 IDBOSS：`jasonchen520520`，仅做了 IDBoss 安装适配（入口脚本写入 ready、HTTP 端口可用 `LAMP_PANEL_PORT` 覆盖、默认 8095 避开 IDBoss configd 8080），其余逻辑未改。

## IDBoss 商店安装

商店「仓库」→「同步目录」→ 找到「灯光/车况 Web 控制台」→「在线安装」→ 点「启用」。
安装包已内置 arm64 可执行文件 `lamp-panel` 与 `functions.json`（默认列出 IDBoss 现有的极智灯光联动、HUD 三件套、HUD 歌词条、HUD 歌词·CarLife、黑匣子开关）。
启用后浏览器打开 `http://<车机IP>:8095`（HTTPS `8443`）；要改开关命令就编辑插件目录里的 `functions.json`（格式见 `functions.example.json`）。

## 状态与风险

- **未在 ID.4 CROZZ / 3001 实车验证**；上游仅在大众 ID.3 对应车机上跑通过演示。
- 接口、车机路径、服务名因车型 / 固件版本而异，部署前先备份、先核对接口，不要照搬到不匹配车型。
- 仅用于个人学习与自有车辆实验，风险自负（见 `DISCLAIMER.md`）。
