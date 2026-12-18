# 更新日志

## 2026-12-18 — 仓库插件补齐，IDBoss 商店直连仓库在线安装

### 商店与仓库接入
- IDBoss 商店默认市场地址改为本仓库：`https://raw.githubusercontent.com/jasonchen520520/IDBOSS/main`，不再依赖 BetterMEB 商店，也不用手动上传安装包。
- 市场清单 `index.json` 升级为市场 v3：21 个插件条目，带中文名、分类、版本、包下载地址、SHA-256、大小、说明、安装指引、风险提示、验证状态和主页链接。
- 修正 `file_url` 缺少 `packages/` 目录导致线上 404 的问题；`main` 分支清单已刷新并复核。
- 按实际情况标明验证状态：仅「CarPlay/CarLife 全屏 V6 2.2」「CarLife 全屏 0.1.2」标为已实车验证，其余 19 个标为未实车验证，不虚标。

### IDBoss 商店 2.1.0
- 新增联网市场同步：商店可直接拉取仓库清单，显示可安装和可更新的插件。
- 新增远程清单缓存（5 分钟）、失败退避（25 秒），网络异常不阻塞商店其他功能。
- 新增在线下载安装接口 `/api/market/install`：下载安装包、校验 SHA-256、检查入口文件后再安装；入口缺失的包拒绝安装。
- 新增强制同步接口 `POST /api/market`；`/api/state` 返回可安装列表、联网状态和错误提示，并合并远程插件信息。
- 商店页面新增统计行、插件详情抽屉、联网状态显示，仓库页支持「在线安装」「更新安装」，已装插件可点击查看详情。
- 插件目录 `catalog/plugins.tsv` 改为 21 个中文插件名；发布包 `IDBOSS-1.1.zip` 已包含 `market.py`、新版 `store.py`、新版页面和目录。

### 插件安装包补齐与修正
- 21 个插件全部补齐为真实可安装的 `.tar.gz` 包，并逐个校验 `manifest.json`、入口脚本和版本。
- 9 个自研插件改为 IDBoss 入口约定（`run.sh` 写入就绪标记并前台常驻）：`recon`、`hud3`、`hud-frame`、`hud-lyric`、`hud-lyric-bt`、`hud-lyric-cp`、`hud-lyric-cl`、`gaode-location-fix`、`blackbox`。
- 新增/重打 `carlife-fullscreen-0.1.2.tar.gz`、`favw-tencent-mycar-fix-0.1.0.tar.gz`、`carplay-carlife-fullscreen-v6-2.2.tar.gz`、`vw-id-carlife-white-border-fix-0.1.0.tar.gz`、`vw-id-lamp-panel-0.1.0.tar.gz`。
- `carplay-carlife-fullscreen-v6-2.2` 补 `manifest.json`/`run.sh`，修正 `watch.sh` 默认 jar 指向问题。
- `vw-id-carlife-white-border-fix-0.1.0` 增加开机自动注入，兼容 `assets/agent` 路径。
- `vw-id-lamp-panel-0.1.0` 交叉编译 arm64 程序，支持 `LAMP_PANEL_PORT`（默认 8095，避开 configd 8080），内置插件开关配置，运行包只放程序与入口文件。
- 4 个第三方插件显示名改为中文：「极智灯光联动」「方向盘按键增强」「电子声浪」「终端控制台」，并重新计算包校验值。
- `hud-lyric-cl` 升级为 0.2.0，删除旧版无法安装的 0.1.0 包，补齐 `hud_render.py`、`lyric_core.py`、`lrc/`、`tools/` 等源码。
- 同步更新各插件 README 中因重打包变化的 SHA-256。

### 文档
- 重写 `README.md` 插件总表、`packages/README.md`、`plugins/README.md`、`docs/插件清单.md`，统一改为中文插件名和在线安装流程。
- 更新投屏、CarPlay 全屏、CarLife 全屏、方向盘修复、灯光面板等插件说明。
- 新增本更新日志 `CHANGELOG.md`。

### 验证结果
- 本地逐个安装 21 个安装包：全部成功。
- 本地启动商店接口测试：`/api/state` 返回 21 个可安装插件，`/api/market` 同步成功，`/api/market/install` 逐个在线安装 21 个包全部成功。
- 使用 GitHub 真实地址在线下载安装 `blackbox` 成功；`main` 清单刷新后再次确认包地址与校验信息正确。

### 未打包说明
- `vw-id-vwhub`、`vw-id-dvr-panel` 缺少原厂 `hmi.jar`/`osgi.jar`，无法编译，仅保留源码，不提供假包。
- `vw-http-3001-net-suite` 属手动系统补丁，`carplay-fullscreen` 属旧版归档，`carlife-res`/`hud360`/`carlife-fullscreen-opt`/`traffic-countdown` 属脚本、探针或文档，均不在在线市场内。

> 提示：GitHub raw 有最长 5 分钟缓存，更新清单后可能短时间读到旧版；需要立即生效可按提交号地址读取。
