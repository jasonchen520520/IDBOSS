# 安装包下载区

这里放**底座一键包**和**已上架 IDBOSS 商店的 17 个插件包**。未上架的 8 个插件包在 `packages/unverified/` 留档，**不上架、不提供车友安装**。

> **规则：** `status=verified` = 实车逐项验证通过；`status=listed` = 用户确认上架（验证状态照实标注）。商店清单和底座目录只放行 `verified` / `listed`；同步目录会看到 17 个插件，两个全屏只能二选一，不能同时启用。
> **第一次装、不知道从哪一步开始：先看 [车友安装指南](../docs/车友安装指南.md)，再按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 一步一步做。**
> 版权归原作者；刷机有风险，保留 SSH/键盘退路。

## 最新：HUD 歌词拆成两个独立插件 0.1.0（IDBOSS HUD 蓝牙歌词 / IDBOSS HUD CarLife歌词）

| 包 | 说明 |
|---|---|
| [hud-bt-lyric-0.1.0.tar.gz](hud-bt-lyric-0.1.0.tar.gz) | **IDBOSS 商店包**：「IDBOSS HUD 蓝牙歌词」独立插件①，只管手机蓝牙连接/蓝牙媒体播放歌词上 AR-HUD；不会抢 CarLife 歌词。 |
| [hud-carlife-lyric-0.1.0.tar.gz](hud-carlife-lyric-0.1.0.tar.gz) | **IDBOSS 商店包**：「IDBOSS HUD CarLife歌词」独立插件②，只管 CarLife 连接播放歌词上 AR-HUD；不管蓝牙。 |
| [IDBOSS-HUD蓝牙歌词-0.1.0.tar.gz](IDBOSS-HUD蓝牙歌词-0.1.0.tar.gz) | 蓝牙歌词完整源码/安装包（含 `idboss/`）。 |
| [IDBOSS-HUD-CarLife歌词-0.1.0.tar.gz](IDBOSS-HUD-CarLife歌词-0.1.0.tar.gz) | CarLife 歌词完整源码/安装包（含 `idboss/`）。 |

> 0.1.0 把原合并版「IDBOSS HUD 歌词同步 0.4.0」拆成上面两个独立插件（显示名均带 `IDBOSS` 前缀），红绿灯倒计时保持移除，不抓屏。装过旧合并版的先在插件页停用并卸载旧插件，再安装/启用新插件；两个新插件可同时启用，各管各的来源。

## 零、首次必装：IDBoss 底座（不含插件）

| 文件 | 版本 | 大小 | SHA-256 | 里面有什么 |
|---|---|---|---|---|
| [IDBOSS-1.1.zip](IDBOSS-1.1.zip) | 1.1（已更新：商店放行 verified + listed，目录 13 个） | 见 CHECKSUMS | 见 [`CHECKSUMS.txt`](CHECKSUMS.txt) | `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`fileman.py`、`watchdog.sh`、`web/index.html`、含 13 个上架插件的 `catalog/plugins.tsv`、安装说明 |

**这是车友从零开始的第一步，不是插件**：装完才有 root SSH、8091 商店、8090 文件管理和开机自启守护。把 zip 解压后全部文件放到 U 盘根目录，再按 [车友安装指南](../docs/车友安装指南.md) 执行 `sh /tmp/swdlusb/install` 和 `sh /tmp/swdlusb/addkey.sh`。

## 一、IDBOSS 商店已上架插件包（17 个）

| 文件 | 插件 | 版本 | 大小 | 标称最低固件 | 验证状态 | SHA-256（完整见 CHECKSUMS.txt） |
|---|---|---|---|---|---|---|
| [auto-day-night-0.2.6.tar.gz](auto-day-night-0.2.6.tar.gz) | 日夜自动模式 | 0.2.6 | 3932 KB | 2995 | ⚠️ 装过车未逐项验证（用户确认上架） | `544d7b30…58c1` |
| [smartlight-agl-0.5.5.tar.gz](smartlight-agl-0.5.5.tar.gz) | 极智灯光联动 | 0.5.5 | 2657 KB | 2995 | ⚠️ 装过车未逐项验证（用户确认上架） | `071d1308…5675` |
| [vw-id-carlife-white-border-fix-0.1.0.tar.gz](vw-id-carlife-white-border-fix-0.1.0.tar.gz) | CarLife 白圆角描边去除 | 0.1.0 | 60 KB | 2976 | ❌ 未实车验证（用户确认上架） | `306c9194…409e` |
| [bench-console-1.0.3.tar.gz](bench-console-1.0.3.tar.gz) | 终端控制台 | 1.0.3 | 25 KB | 3001 | ❌ 未实车验证（用户确认上架） | `1c2635e2…3afe` |
| [carlife-autoconnect-0.1.2.tar.gz](carlife-autoconnect-0.1.2.tar.gz) | CarLife 自动连接 | 0.1.2 | 10 KB | 2995 | ❌ 未实车验证（用户确认上架） | `084aa08f…dea1` |
| [steering-key-enhance-1.0.1.tar.gz](steering-key-enhance-1.0.1.tar.gz) | 方向盘按键增强 | 1.0.1 | 10 KB | 2995 | ❌ 未实车验证（用户确认上架） | `d310ac23…fc13` |
| [ok-trip-reset-0.1.0.tar.gz](ok-trip-reset-0.1.0.tar.gz) | OK 触摸重置里程 | 0.1.0 | 3745 KB | 2995 | ❌ 未实车验证（用户确认上架） | `9a41dbfd…1daf` |
| [nsport-studio-1.0.6.tar.gz](nsport-studio-1.0.6.tar.gz) | 电子声浪 | 1.0.6 | 6596 KB | 2961 | ❌ 未实车验证（用户确认上架） | `b52007ea…6e62` |
| [favw-tencent-mycar-fix-0.1.0.tar.gz](favw-tencent-mycar-fix-0.1.0.tar.gz) | 腾讯我的车定位弹窗修复 | 0.1.0 | 655 KB | 3001 | ❌ 未实车验证（用户确认上架） | `6ba3bc3a…3db1` |
| [blackbox-1.0.1.tar.gz](blackbox-1.0.1.tar.gz) | 黑匣子 | 1.0.1 | 4 KB | 2978 | ❌ 未实车验证（用户确认上架） | `139d5fac…823c` |
| [gaode-location-fix-0.1.0.tar.gz](gaode-location-fix-0.1.0.tar.gz) | 高德联网与定位修复 | 0.1.0 | 8 KB | 2978 | ❌ 未实车验证（用户确认上架） | `95f34826…1cd9` |
| [carplay-carlife-fullscreen-v6-2.2.tar.gz](carplay-carlife-fullscreen-v6-2.2.tar.gz) | CarPlay / CarLife 全屏 V2.2 | 2.2 | 54 KB | 3001 | ✅ 已实车验证 | `0e12349c…d072` |
| [carlife-fullscreen-0.1.2.tar.gz](carlife-fullscreen-0.1.2.tar.gz) | CarLife 全屏（元宝上游 0.1.2） | 0.1.2 | 16 KB | 3001 | ✅ 已实车验证 | `98534b7c…9d27` |
| [weather-card-keepalive-1.0.0.tar.gz](weather-card-keepalive-1.0.0.tar.gz) | 天气常驻卡片 | 1.0.0 | 9 KB | 3001 | ✅ 已实车验证 | `dd8708d5…113c` |
| [voice-expand-0.2.0.tar.gz](voice-expand-0.2.0.tar.gz) | 语音扩展包 | 0.2.0 | 2484 KB | 3001 | ❌ 未实车验证（用户确认上架） | `9cf40f02…2750` |
| [hud-bt-lyric-0.1.0.tar.gz](hud-bt-lyric-0.1.0.tar.gz) | HUD 蓝牙歌词 | 0.1.0 | 3883 KB | 3001 | ⚠️ 装过车未逐项验证（用户确认上架） | `e6e9f7f9…d019` |
| [hud-carlife-lyric-0.1.0.tar.gz](hud-carlife-lyric-0.1.0.tar.gz) | HUD CarLife歌词 | 0.1.0 | 3881 KB | 3001 | ⚠️ 装过车未逐项验证（用户确认上架） | `009cbde2…819c` |
- 在线安装：车机 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 应看到 17 个 → 选插件先看风险/固件限制 →「在线安装」→ 回「插件」页先别开自启 → 按流程验收后再「启用」。
- 具体步骤、验收、停用/卸载看 [已上架插件操作流程](../docs/已上架插件操作流程.md) 和每个插件 README。
- 两个全屏插件只能二选一启用，不要同时开；两个 HUD 歌词插件（蓝牙 / CarLife）是独立插件，可同时启用但各管各的来源。

## 二、未上架验证档案（8 个，不进商店，不给车友装）

`recon`、`hud3`、`hud-frame`、`hud-lyric`、`hud-lyric-bt`、`hud-lyric-cp`、`hud-lyric-cl`、`vw-id-lamp-panel` 均未实车验证。**全部不在 `index.json` 和底座目录，商店同步不到**，包只留在 [`unverified/`](unverified/) 供内部继续验证；每个的限制和坑见 [插件能不能用总表](../docs/插件能不能用总表.md)。

HUD 注入底座 [`hud-inject-1.0.tar.gz`](hud-inject-1.0.tar.gz) 也只供未上架的 HUD 验证用；**当前 13 个上架插件都不依赖它，普通车友不用装**。

## 三、手动工具 / 旧包（不进在线市场）

| 文件 | 用途 | 说明 |
|---|---|---|
| [hud-lyric-sync-0.1.7.tar.gz](hud-lyric-sync-0.1.7.tar.gz) | IDBOSS HUD 歌词同步 0.1.7（历史包） | 修复歌词横跳，仅留档。 |
| [idboss-deploy-3001.tar.gz](idboss-deploy-3001.tar.gz) | IDBOSS 底座本车适配包（2026-12-25） | 含 IDBOSS 1.1 核心、py311 安装脚本、`boot-root.sh` 的 IDBOSS-CORE 钩子安装、HUD 0.1.9 插件 manifest；按 [接入文档](../docs/IDBOSS底座与HUD歌词插件接入-0.1.9.md) 安装。 |
| [hud-lyric-sync-0.1.9-idboss.tar.gz](hud-lyric-sync-0.1.9-idboss.tar.gz) | HUD 歌词 0.1.9 的 IDBOSS 插件登记包 | 仅 manifest/run/README，需先装 `hud-lyric-sync-0.1.9.tar.gz` 本体；装进 `/data/idboss/plugins/hud-lyric-sync/`。 |
| [hud-lyric-sync-0.1.10.tar.gz](hud-lyric-sync-0.1.10.tar.gz) | **IDBOSS HUD 歌词同步插件 0.1.10（最新，原创）** | 在 0.1.9 基础上新增歌词亮度跟随原车 HUD 亮度（车机屏「车辆→内部→抬头显示→亮度」可直接调），新接口 `/level?level=follow`；其余同 0.1.9。 |
| [hud-lyric-sync-0.1.9.tar.gz](hud-lyric-sync-0.1.9.tar.gz) | **IDBOSS HUD 歌词同步插件 0.1.9 实车终态包（最新，原创）** | 修复车机重启后 CarLife 放歌无歌词：播放中 AR 服务 failed 时由看守受控重启单服务（未播放绝不拉）；保留 0.1.8 开机钩子/空白欢迎图修复与歌词固定 X=560。 |
| [hud-lyric-sync-0.1.8.tar.gz](hud-lyric-sync-0.1.8.tar.gz) | IDBOSS HUD 歌词同步 0.1.8（历史包） | 修复开机钩子不执行；仅留档。 |
| [hud-lyric-sync-0.1.6.tar.gz](hud-lyric-sync-0.1.6.tar.gz) | IDBOSS HUD 歌词同步 0.1.6（历史包） | 首次补齐版，仅留档；新装用 0.1.7。 |
| [hud-traffic-light-hud-0.1.0.tar.gz](hud-traffic-light-hud-0.1.0.tar.gz) | IDBOSS HUD 红绿灯倒计时（手动进阶包） | **未上架、不进商店、实验性**。依赖上面的歌词底座；真实 CarLife 导航红绿灯抓取未实车验证，先按 [HUD红绿灯倒计时-方案步骤与避坑](../docs/HUD红绿灯倒计时-方案步骤与避坑.md) 自测。 |
| [vw-http-3001-net-suite.tar.gz](vw-http-3001-net-suite.tar.gz) | 3001 联网补丁 + 应用白名单管理 APK | **未实车验证、不是插件包**，无 manifest，不能由商店安装。按 [IDBOSS 说明](../plugins/vw-http-3001-net-suite/README.md) 手动部署，改错会断网，风险高。 |
| [carplay-carlife-fullscreen-2.2.tar.gz](carplay-carlife-fullscreen-2.2.tar.gz) | V2.2 全屏手动旧版 | 只保留给 `/vw/carplay-fs` 手动部署对照；车友请用上架包 `carplay-carlife-fullscreen-v6-2.2.tar.gz`。 |
| [carplay-fullscreen-0.1.0.tar.gz](carplay-fullscreen-0.1.0.tar.gz) | 旧 CarPlay 全屏 | 已被 V2.2 接替，不推荐安装。 |

## 四、只有源码、不能在线安装的搬运目录

| 目录 | 原因 |
|---|---|
| `plugins/vw-id-vwhub` | 缺原厂 `hmi.jar`、`osgi.jar`，编不出可运行 agent jar；不伪造安装包，留源码与编译步骤。 |
| `plugins/vw-id-dvr-panel` | 同样缺原厂 `hmi.jar`、`osgi.jar`，Java agent 无法编译；只留源码。 |
| `plugins/carlife-res`、`plugins/hud360`、`plugins/carlife-fullscreen-opt` | 诊断脚本/构建脚本/只读探针，不是插件包。 |
| `plugins/traffic-countdown` | 仅说明文档，无安装包。 |

## 五、手机端工具（不是车机插件，不进 IDBOSS 商店）

| 文件 | 用途 | 说明 |
|---|---|---|
| [HyperCar-0.1.0.714-release.apk](hypercar/HyperCar-0.1.0.714-release.apk) | 安卓手机走无线 CarPlay 通道投车机（视频同款） | **装在手机上，不是车机插件**；Android 12+、arm64-v8a，车机需支持无线 CarPlay；OPPO/一加/真我走 Car+，小米/Redmi 走 CarWith，vivo/iQOO、荣耀、三星等走系统 CarLife+；本车 3001 未实车验证。教程、支持手机清单、直链见 [docs/hypercar/README.md](../docs/hypercar/README.md)，旧版见 [hypercar/](hypercar/README.md)。 |

直链（复制到浏览器下载）：
<https://raw.githubusercontent.com/jasonchen520520/IDBOSS/main/packages/hypercar/HyperCar-0.1.0.714-release.apk>

## 校验

所有包的 SHA-256 在 [`CHECKSUMS.txt`](CHECKSUMS.txt)。校验方法：

```sh
cd packages
sha256sum -c CHECKSUMS.txt
```
