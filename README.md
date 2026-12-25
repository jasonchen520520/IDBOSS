# 一汽-大众 ID. 车机插件实验室

面向 **ID.3 / ID.4 X / ID.4 CROZZ**（2021–2023，ICAS3 车机，SW 2978 / 2995 / 3001）的插件、脚本与实跑记录。

本仓库放**脚本、配置、文档**和**插件包**（`packages/`，版权归原作者）；根目录 `index.json` 是 IDBoss 商店的在线市场清单，**只收录已实车验证通过的插件**；不含固件、厂商二进制、车辆数据。

> **刷机有风险，出问题自负。** 改的是原厂车机，装坏了可能变砖、可能被拒保。详见 [DISCLAIMER.md](DISCLAIMER.md)。仅供个人学习交流，禁止商业用途。

更新记录见 [CHANGELOG.md](CHANGELOG.md)。

---

## 2026-12-25 新增：IDBOSS 底座本车适配 + HUD 歌词 0.1.9 接入 IDBOSS + 亮度控制

| 内容 | 文档 | 包 |
|---|---|---|
| 本车 IDBOSS 底座（Web 控制台 8090/8091 + py311 运行时 + HUD 0.1.9 插件登记 + 8100 亮度面板） | [IDBOSS底座与HUD歌词插件接入-0.1.9.md](docs/IDBOSS底座与HUD歌词插件接入-0.1.9.md) | [idboss-deploy-3001.tar.gz](packages/idboss-deploy-3001.tar.gz) |
| IDBOSS HUD 歌词同步 0.1.9 的 IDBOSS 插件登记包 | [IDBOSS plugins/hud-lyric-sync/idboss/README.md](plugins/hud-lyric-sync/idboss/README.md) | [hud-lyric-sync-0.1.9-idboss.tar.gz](packages/hud-lyric-sync-0.1.9-idboss.tar.gz) |

- IDBOSS 是 Web 控制台，不是车机桌面图标；手机/电脑连车机热点后开 `http://<车机IP>:8091` 看插件，`http://<车机IP>:8100/panel` 调歌词亮度/开关。
- 车机原厂语音不能加自定义亮度指令；最稳是手机浏览器面板「添加到主屏幕」。手机语音快捷方式打开 `/level?level=160` 仅作可选、未实车验证。
- 本车实测：`idboss status` 显示 `hud-lyric-sync 运行`、`fileman 运行`、`store 运行`；电脑直连 8090/8091/8100 均 200。

---

## 2026-12-23 新增：IDBOSS HUD 歌词同步 / IDBOSS HUD 红绿灯倒计时（手动进阶，不进商店）

**车友可以先看、先按文档自测，但不要当成商店一键插件**：这两套不是 IDBOSS 商店包，需要 root + SSH，**驻车操作**。歌词包已在 ID.4 CROZZ（3001）实车验证显示与回滚；红绿灯包是实验性，真实 CarLife 导航红绿灯抓取尚未实车验证。

| 内容 | 方案 + 步骤 + 避坑 | 插件包 |
|---|---|---|
| IDBOSS HUD 歌词同步 0.1.10（最新：新增车机屏原厂 HUD 亮度联动歌词亮度；含 0.1.9 重启自愈） | [IDBOSS plugins/hud-lyric-sync/README.md](plugins/hud-lyric-sync/README.md) | [hud-lyric-sync-0.1.10.tar.gz](packages/hud-lyric-sync-0.1.10.tar.gz) |
| IDBOSS HUD 歌词同步 0.1.9（CarLife 当前播放项投到 AR-HUD，不落盘截图；含重启后播放中 AR 自愈与从零到上完整手册） | [docs/HUD歌词同步-方案步骤与避坑.md](docs/HUD歌词同步-方案步骤与避坑.md) | [hud-lyric-sync-0.1.9.tar.gz](packages/hud-lyric-sync-0.1.9.tar.gz) |
| IDBOSS HUD 红绿灯倒计时（截 CarLife 投屏画面 OCR，圆环+粗体数字） | [docs/HUD红绿灯倒计时-方案步骤与避坑.md](docs/HUD红绿灯倒计时-方案步骤与避坑.md) | [hud-traffic-light-hud-0.1.0.tar.gz](packages/hud-traffic-light-hud-0.1.0.tar.gz) |
| HUD 叠加层排查复盘（本轮踩坑、已判死限制、未闭环项） | [docs/HUD歌词叠加-排查复盘与未决项.md](docs/HUD歌词叠加-排查复盘与未决项.md) | — |

**先看三条红线再动手：**

1. **防无限重启**：原厂 `arcreator.service` 是 `FailureAction=reboot-immediate`，安装脚本会改成 `none` 并在失败时自动回滚；不要删 `/vw/arcreator_override.conf`、`/vw/arcreator_install_override.sh` 和 `/vw/hmiroot.sh` 里的启动钩子。
2. **防占满磁盘**：歌词只在内存，红绿灯截图 `解码后立即删`；`cleanup_cache.sh` 还会清临时 PNG 和过大日志。不要把测试截图存 `/data`。
3. **按顺序装**：先装 `hud-lyric-sync`，看到 `INJECT_OK` 后，再装 `hud-traffic-light-hud`。

这两套包**不改 `index.json`，不占商店 13 个上架插件名额**；等更多车友实车验证后再决定是否上架。

---

## 车友从这里开始（从零安装）

第一次装，按这个顺序，不用猜：

1. **先看上架规则和哪些能用** → [IDBOSS 上架规则与插件总表](docs/插件能不能用总表.md)（**已上架 13 个**：2 个实车验证通过 + 11 个用户确认可上，验证状态和坑都如实标注；其余 8 个不上架，商店搜不到）
2. **看上架插件的具体操作流程** → [已上架插件操作流程](docs/已上架插件操作流程.md)（13 个插件的准备、安装、验收、停用卸载一步一步照做）
3. **看底座安装步骤** → [车友安装指南](docs/车友安装指南.md)（要准备什么、怎么装底座、怎么配 SSH、怎么验收和回滚，全写在一页）
4. **下底座一键包** → [`packages/IDBOSS-1.1.zip`](packages/IDBOSS-1.1.zip)（含 `install`、`addkey.sh`、SSH/商店/文件管理/看门狗；解压后全部放 U 盘根目录）
5. **下上架插件包** → [packages/README.md](packages/README.md)（列底座包和 13 个上架插件包；底座装好后在车机商店 `8091` →「仓库」→「同步目录」在线装）
6. **安卓手机投无线 CarPlay（视频同款 HyperCar，不是车机插件）** → [支持手机清单 + 视频步骤](docs/hypercar/README.md) · [直接下载最新 APK 0.1.0.714](packages/hypercar/HyperCar-0.1.0.714-release.apk)（Android 12+；OPPO/真我走 Car+，小米走 CarWith，vivo/荣耀/三星走系统 CarLife+；本车 3001 未实车验证）

最短流程（详细和验收点看安装指南）：

```text
U 盘放 IDBOSS-1.1.zip 解压文件 + 自己的 id_ed25519.pub
→ 车机 Ctrl+Alt+F1 进 root
→ sh /tmp/swdlusb/install
→ sh /tmp/swdlusb/addkey.sh
→ 重启，连车机热点，浏览器开 http://<车机IP>:8091
→ 仓库 → 同步目录（显示 13 个上架插件）→ 在线安装 → 回插件页启用
```

---

## 车型与项目入口

| 车型 | 年款 | 车机平台 | 状态 |
|---|---|---|---|
| ID.4 CROZZ | 2021–2023 | ICAS3（MEB Gen1） | ✅ 本仓库的流程在此验证（SW 3001） |
| ID.3 | 2021–2023 | ICAS3（同代） | 平台同代，未逐项验证 |
| ID.4 X | 2021–2023 | ICAS3（同代） | 平台同代，未逐项验证 |
| ID.3 / ID.4 **Gen2** | 2024 起 | ICAS3 + ID.S 5.0（MEB Gen2） | ❌ 不适用 |

两步确认你是不是这一代：

1. **看是不是 ICAS3 家族** —— `uname -r` 为 `4.14.137-*`，且 `/lge/app_ro/network/firewall_rules.IPv4` 存在；
2. **看软件版本** —— 车机「系统信息 → 软件版本」，**2xxx / 3xxx = Gen1，ID.S 5.0 系列 = Gen2（不适用）**。

平台构成：MEB Gen1 / ICAS3 / Exynos Auto V9，QNX + AGL(Linux) + Android 三 guest 跑在 hypervisor 上。我们 SSH 进去的是 AGL 那层（Java HMI + CarLife 等服务）。

---

## 联网问题（网关 / 白名单）

**这里给一套车友收紧出来的 3001 联网补丁，但不是我们实车验证的，风险自担。**

内容是「网关补丁 + 应用联网白名单管理器」单文件夹精简版，含一键安装、状态查询、换 DNS、一键回滚。用法与回退见 [IDBOSS plugins/vw-http-3001-net-suite](plugins/vw-http-3001-net-suite/README.md)，包在 [`packages/vw-http-3001-net-suite.tar.gz`](packages/vw-http-3001-net-suite.tar.gz)。

**上车前必须知道的四件事：**
1. 它**直接改联网栈**（网关二进制 + 白名单拦截层），改错会把自己锁在外面、连不上网也连不进 SSH；
2. 只对 **3001 固件**的原厂基线做过差量校验（`targets.tsv` 里锁死 input_sha），**其他固件千万别装**；
3. 装完先把 `sh deploy.sh status` 跑通、确认能上网，**再动别的**；去 4S 维保前先 `sh deploy.sh rollback`；
4. 我们**没在这台车上完整验过全流程**，所以标「未验证」，出事不兜底。

---

## 已有特性

按用途分四类，状态见后面的总表。

**显示 / HUD**

- **HUD 抬头显示三件套** —— HUD 三件套：歌词、红绿灯读秒、转向盲区小窗
- **HUD 画面读写测试** —— HUD 帧读写最小测试
- **360 影像车速门限探测** —— 只读探测：360 影像的车速门限卡在哪一层
- **手机歌词上 HUD** —— 手机取歌词投 HUD 两行
- **蓝牙歌词上 HUD / CarPlay 歌词上 HUD / CarLife 歌词上 HUD** —— 蓝牙 / CarPlay / CarLife 三个来源的歌词上 HUD

**互联 / 投屏**

- **CarPlay 全屏显示** —— CarPlay 连接后隐藏侧栏、内容铺满
- **CarLife 全屏显示 / CarLife 全屏优化版** —— CarLife 铺满屏（含退出还原）
- **CarLife 投屏分辨率调整** —— 探测与修改 CarLife 投屏分辨率，带回滚
- **CarLife 无线自动连接** —— 手机发起无线 CarLife 后自动连
- [无线 CarLife 连接](docs/无线CarLife.md) —— 原厂功能，车机开热点零成本无线（不用盒子）；CarPlay/HiCar 纯软件做不到，别踩坑
- [HyperCar 手机端无线 CarPlay（安卓 12+，OPPO/真我 Car+、小米 CarWith、系统 CarLife+）](docs/hypercar/README.md) —— 视频同款方法：手机 App 走无线 CarPlay 通道；支持手机清单、步骤+截图、最新 APK 0.1.0.714 下载见内；本车 3001 未实车验证

**灯效 / 操作**

- **日夜模式自动切换** —— 跟随日夜信号切主题
- **导航转弯灯光联动（ID.Light）** —— 导航转弯时 ID.Light 灯带联动
- **方向盘按键增强** —— 方向盘语音键接听挂断、OK 键控 CarLife
- **长按 OK 清零小计里程** —— 长按 OK 清零「自启动起」里程

**诊断 / 运维**

- **车机环境一键采集** —— 一次抓全车机环境（固件、进程、端口、屏幕）
- **车机状态黑匣子** —— 每 5 分钟写车机状态，查「过一夜入口没了」
- **应用网格终端入口** —— 应用网格里加终端入口
- **微信发地点不弹窗修复** —— 修微信发地点后车机不弹窗
- **高德定位漂移修正** —— 高德定位漂移修正（思路版）

---

## 上架规则与状态怎么标

**规则：没核实能上车的插件，一律不上架 IDBOSS 商店。** 商店清单 `index.json`、底座目录 `catalog/plugins.tsv`、商店代码三层都只放行 `status=verified`；未验证插件不会出现在车机商店「同步目录」，包已移到 `packages/unverified/` 只留验证档。

| 标记 | 含义 | 能不能上架 IDBOSS |
|---|---|---|
| ✅ **已实车验证通过** | 在自己车上真跑通并逐项验收 | ✅ 能上架 |
| ⚠️ **装过车，功能未逐项验证** | 界面能看到，但功能没验完 | ❌ 不上架，只留档 |
| ❌ **未实车验证** | 只有思路/代码，没在车上跑过 | ❌ 不上架，只留档 |

**只有 ✅ 才能上架；⚠️ 和 ❌ 车友在商店里看不到。**

---

## IDBOSS 商店上架插件（13 个）

车机商店「仓库」→「同步目录」会看到下面 13 个插件：2 个已实车验证通过，11 个是用户确认上架（**验证状态不虚标，装前先看状态和坑**）。两个全屏插件只能二选一启用，不能同时开。

| 插件 | 版本 | 验证状态 | 干什么 | 操作流程 |
|---|---|---|---|---|
| [IDBOSS 日夜自动模式](plugins/auto-day-night/README.md) | 0.2.6 | ⚠️ 装过车未逐项验证（用户确认上架） | 跟随原厂日夜信号自动切主题，0.5 秒渐变、3 分钟冷却。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS 极智灯光联动](plugins/smartlight-agl/README.md) | 0.5.5 | ⚠️ 装过车未逐项验证（用户确认上架） | 导航转弯时 ID.Light 灯带按车速提前提醒方向。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS CarLife 白圆角描边去除](plugins/vw-id-carlife-white-border-fix/README.md) | 0.1.0 | ❌ 未实车验证（用户确认上架） | 去掉 CarLife 投屏外圈白色圆角描边。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS 终端控制台](plugins/bench-console/README.md) | 1.0.3 | ❌ 未实车验证（用户确认上架） | 应用网格加终端入口，USB 键盘在车机屏敲 shell 命令。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS CarLife 自动连接](plugins/carlife-autoconnect/README.md) | 0.1.2 | ❌ 未实车验证（用户确认上架） | 手机发起无线 CarLife 后车机自动请求连接，不用手点。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS 方向盘按键增强](plugins/steering-key-enhance/README.md) | 1.0.1 | ❌ 未实车验证（用户确认上架） | 语音键接听/挂断来电，OK 键控制 CarLife 播放暂停。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS OK 触摸重置里程](plugins/ok-trip-reset/README.md) | 0.1.0 | ❌ 未实车验证（用户确认上架） | P 挡轻触 OK 约 2 秒抬手，清零自启动起或累计里程。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS 电子声浪](plugins/nsport-studio/README.md) | 1.0.6 | ❌ 未实车验证（用户确认上架） | 电子声浪：音色/驾驶风格/音量/时长可调，虚拟转速挡位显示。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS 腾讯我的车定位弹窗修复](plugins/favw-tencent-mycar-fix/README.md) | 0.1.0 | ❌ 未实车验证（用户确认上架） | 修微信发地点到车机后不弹窗、不提示。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS 黑匣子](plugins/blackbox/README.md) | 1.0.1 | ❌ 未实车验证（用户确认上架） | 每 5 分钟记录车机状态，查入口消失与冷启动异常。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS 高德联网与定位修复](plugins/gaode-location-fix/README.md) | 0.1.0 | ❌ 未实车验证（用户确认上架） | 诊断高德联网/定位，按配置低风险修复校时、GPS 权限和 DNS。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS CarPlay / CarLife 全屏 V2.2](plugins/carplay-carlife-fullscreen-v6/README.md) | 2.2 | ✅ 已实车验证 | 投屏铺满全屏，隐藏侧栏，宽度自适应不再抖动变形。 | [详细步骤](docs/已上架插件操作流程.md) |
| [IDBOSS CarLife 全屏（元宝上游 0.1.2）](plugins/carlife-fullscreen/README.md) | 0.1.2 | ✅ 已实车验证 | 只用 CarLife 时可用的上游全屏旧版；新装优先选 V2.2 全屏。 | [详细步骤](docs/已上架插件操作流程.md) |

底座包是 [`packages/IDBOSS-1.1.zip`](packages/IDBOSS-1.1.zip)；上架插件包在 [`packages/`](packages/README.md)。

## 未上架验证档案（8 个，不在 IDBOSS 商店）

以下 8 个**没有上架**，商店同步不到，**不要给车友装**；只在 `plugins/` 和 `packages/unverified/` 里留档：

- `recon`（全车侦察）、`hud3`（HUD 三件套）、`hud-frame`（HUD 抬头显示）、`hud-lyric`（HUD 歌词条）、`hud-lyric-bt`（HUD 歌词·蓝牙）、`hud-lyric-cp`（HUD 歌词·CarPlay）、`hud-lyric-cl`（HUD 歌词·CarLife）、`vw-id-lamp-panel`（灯光/车况 Web 控制台）

每个未上架插件的限制和坑见 [IDBOSS 上架规则与插件总表](docs/插件能不能用总表.md) 和各自 README 顶部横幅；HUD 注入底座 [`packages/hud-inject-1.0.tar.gz`](packages/hud-inject-1.0.tar.gz) 目前没有上架插件依赖，普通车友不用装。

不在在线市场的目录：`vw-id-vwhub`、`vw-id-dvr-panel` 缺原厂 `hmi.jar` / `osgi.jar` 编不出可运行包，只保留源码；`vw-http-3001-net-suite` 是系统联网补丁，按目录说明手动部署（未验证，风险自担）；其余 `carlife-res`、`hud360`、`carlife-fullscreen-opt`、`traffic-countdown` 是脚本/探针/文档，不是插件包。

---

## 唯一在车上真跑通的流程

**[实跑记录：U 盘 + 键盘 + 转接头 + 笔记本 → SSH 通](docs/实跑记录-U盘键盘笔记本SSH.md)**

ID.4 CROZZ / 3001 固件，实际走了一遍：`Ctrl+Alt+F1` 进 root 控制台 → `sh /tmp/swdlusb/install` → `addkey.sh` → 重启 → 笔记本连车机热点 → SSH 登入 → `idboss list`。每步带验收点，末尾 10 条坑都是真踩的。

> 插件框架底座已经公开：下载 [`packages/IDBOSS-1.1.zip`](packages/IDBOSS-1.1.zip)，按 [车友安装指南](docs/车友安装指南.md) 安装；源码和设计说明留在本地开发目录，不单独公开源文件。

---

## 持久化：开机自动恢复入口（本仓库自研原创）

车机根文件系统受 **dm-verity** 保护、只读，`/etc/systemd/system` 写不进去，所以"新建一个开机自启的服务"这条路天生不通。能写的只有 `/data` 和 `/lge/app_rw`。

我们自己的做法（三处，全部自研）：

1. **注入点**：`/lge/app_rw/wlan/wlan_startup.sh`（`wlanmgr.service` 的 `ExecStart`，可写分区、每次开机必被执行）；
2. **提权**：`busybox.suid su root -c`，只走固件自带接口，不改任何二进制；
3. **拉起对象**：**固件自带的 sshd**，密钥在 `/data/lge/ssh`。

与常见公开做法的关键差异：**我们不 mask 厂商 sshd、不新建 systemd 单元、不抢 22 端口**。这样就没有"自己的服务占着 22、厂商服务起不来"的窗口期，失败面少一层。

细节、时间证据和风险见 **[持久化-自研说明](docs/持久化-自研说明.md)**。

> 再次强调风险：注入的那一行必须后台执行（`&`），不能影响厂商脚本退出码——那个 unit 的 `FailureAction=reboot-immediate`，写错就是重启循环，只能靠 USB 键盘进控制台救。

---

## 效果图说明

HUD 预览图（`plugins/hud3/hud3_preview.png`、`plugins/hud-lyric/preview-*.png`）都是**在电脑上按 1120×780 渲染的布局示意图，不是实车拍摄**。上车后亮度、对比、透视完全不同，只能看布局，不能当效果承诺。

---

## 群聊

**进群（永久链接，不会过期）：** <https://jasonchen520520.github.io/IDBOSS/qr.html>

这个页面里放的是当周有效的群二维码。微信群码本身只有 7 天有效期、满 200 人也会失效，所以**换码只换页面里的那张图，链接和这里这句话永远不动**。手头这张是当前批次，以链接页为准：

<img src="docs/assets/group-qr.png" width="200" alt="微信群二维码（当前批次）">

---

## 转载与衍生作品

欢迎转载、欢迎基于这里的思路做衍生。**请注明来源（本仓库链接）**，别把别人的踩坑记录当成自己的成果发出去。

插件均为自研或第三方公开分享，第三方部分只做索引，版权归原作者。

---

## English

**VW ID. Head-unit plugins (ICAS3 / MEB Gen1)**

Plugins, scripts and field notes for ID.3 / ID.4 X / ID.4 CROZZ (2021–2023, ICAS3 head unit, software 2978 / 2995 / 3001).

- **Scope**: scripts, configs and docs only — no firmware, no vendor binaries, no vehicle data, no third-party packages.
- **Platform**: MEB Gen1 / ICAS3 / Exynos Auto V9; QNX + AGL + Android guests under a hypervisor. What we SSH into is the AGL layer (Java HMI, CarLife service).
- **Status marks**: ✅ verified on our own car · ⚠️ installed, not item-by-item verified · ❌ design/notes only, never run in a car.
- **Networking (gateway + app whitelist)**: a community-trimmed 3001 patch is mirrored at [`packages/vw-http-3001-net-suite.tar.gz`](packages/vw-http-3001-net-suite.tar.gz). It rewrites the networking stack (gateway binary + whitelist interception) and is **not verified on our car** — wrong build can lock you out of both internet and SSH. 3001 firmware only, rollback via `sh deploy.sh rollback`.
- **Verified procedure**: [U-disk + keyboard + SSH](docs/实跑记录-U盘键盘笔记本SSH.md) — the only flow we actually ran end to end on a 3001-firmware ID.4 CROZZ.
- **Persistence (our own implementation)**: injecting one call into the vendor's `/lge/app_rw/wlan/wlan_startup.sh`, elevated via `busybox.suid`, reusing the vendor sshd on port 22 — no masked socket, no self-created systemd unit. See [docs/持久化-自研说明.md](docs/持久化-自研说明.md).
- **Community**: <https://jasonchen520520.github.io/IDBOSS/qr.html> — permanent URL, the WeChat QR image inside is rotated every 7 days.
- **Modding your car can brick the head unit and may void the warranty. You do it at your own risk.**
</content>
