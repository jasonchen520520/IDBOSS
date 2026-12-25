# IDBOSS vw-id-lamp-panel（灯光 / 车况 Web 控制台）

> **🚫 未上架 IDBOSS 商店：还没通过实车验证，商店「同步目录」搜不到，不要给车友装；本页只留档，等实车逐项验证通过后才上架。**

## 这个插件干什么用

跑在车机本地的轻量 Web 控制台（Go 静态单文件二进制 + PWA 网页），在车机热点网段用浏览器打开，集中看车况、调灯光提醒、管功能插件开关。

## 未上架验证档案（仅内部复验，不提供车友安装）

- **安装包**：[`../../packages/unverified/vw-id-lamp-panel-0.1.0.tar.gz`](../../packages/unverified/vw-id-lamp-panel-0.1.0.tar.gz)（0.1.0，4.7 MB，SHA-256：`e3df9feac421024d29afce70fd4d13f5af5c9302abfec9ef423f226e52e03dd6`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；无额外依赖；本地 Web 默认端口 8095（可用 `LAMP_PANEL_PORT` 改，避开 8080）；PWA/HTTPS 需自己配证书；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未在 ID.4/3001 验证；接口/路径/服务名因车型固件不同，别照搬；`functions.json` 不改成车机实际路径，插件开关不生效；PWA/HTTPS 自备证书。
- **上架状态**：🚫 未上架 IDBOSS 商店（`index.json` 和底座目录都不收录）；本页只留验证记录，不给车友装。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/vw-id-lamp-panel/` 后 `idboss start vw-id-lamp-panel`。
- **验收**：浏览器打开 `http://<车机IP>:8095` 能看到电量、充电功率、续航、里程卡片和 MD3/玻璃主题；灯光提醒和插件开关点击后实际生效。
- **回滚**：商店插件页点「卸载」；或 `idboss stop vw-id-lamp-panel && idboss off vw-id-lamp-panel`，再删 `/data/idboss/plugins/vw-id-lamp-panel`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。上游作者与仓库见下方「上游溯源」。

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
