# 一汽-大众 ID. 车机插件实验室

面向 **ID.3 / ID.4 X / ID.4 CROZZ**（2021–2023，ICAS3 车机，SW 2978 / 2995 / 3001）的插件、脚本与实跑记录。

本仓库放**脚本、配置、文档**，以及第三方插件安装包的**离线镜像**（`packages/`，版权归原作者）；不含固件、厂商二进制、车辆数据。

> **刷机有风险，出问题自负。** 改的是原厂车机，装坏了可能变砖、可能被拒保。详见 [DISCLAIMER.md](DISCLAIMER.md)。仅供个人学习交流，禁止商业用途。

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

内容是「网关补丁 + 应用联网白名单管理器」单文件夹精简版，含一键安装、状态查询、换 DNS、一键回滚。用法与回退见 [plugins/vw-http-3001-net-suite](plugins/vw-http-3001-net-suite/README.md)，包在 [`packages/vw-http-3001-net-suite.tar.gz`](packages/vw-http-3001-net-suite.tar.gz)。

**上车前必须知道的四件事：**
1. 它**直接改联网栈**（网关二进制 + 白名单拦截层），改错会把自己锁在外面、连不上网也连不进 SSH；
2. 只对 **3001 固件**的原厂基线做过差量校验（`targets.tsv` 里锁死 input_sha），**其他固件千万别装**；
3. 装完先把 `sh deploy.sh status` 跑通、确认能上网，**再动别的**；去 4S 维保前先 `sh deploy.sh rollback`；
4. 我们**没在这台车上完整验过全流程**，所以标「未验证」，出事不兜底。

---

## 已有特性

按用途分四类，状态见后面的总表。

**显示 / HUD**

- `hud3` —— HUD 三件套：歌词、红绿灯读秒、转向盲区小窗
- `hud-frame` —— HUD 帧读写最小测试
- `hud360` —— 只读探测：360 影像的车速门限卡在哪一层
- `hud-lyric` —— 手机取歌词投 HUD 两行
- `hud-lyric-bt` / `hud-lyric-cp` / `hud-lyric-cl` —— 蓝牙 / CarPlay / CarLife 三个来源的歌词上 HUD

**互联 / 投屏**

- `carplay-fullscreen` —— CarPlay 连接后隐藏侧栏、内容铺满
- `carlife-fullscreen` / `carlife-fullscreen-opt` —— CarLife 铺满屏（含退出还原）
- `carlife-res` —— 探测与修改 CarLife 投屏分辨率，带回滚
- `carlife-autoconnect` —— 手机发起无线 CarLife 后自动连
- [无线 CarLife 连接](docs/无线CarLife.md) —— 原厂功能，车机开热点零成本无线（不用盒子）；CarPlay/HiCar 纯软件做不到，别踩坑
- [HyperCar 手机端无线 CarPlay（OPPO/真我 Car+）](docs/hypercar/README.md) —— 安卓手机 App 走无线 CarPlay 通道；本车 3001 未实车验证，步骤+截图+APK 镜像见内

**灯效 / 操作**

- `auto-day-night` —— 跟随日夜信号切主题
- `smartlight-agl` —— 导航转弯时 ID.Light 灯带联动
- `steering-key-enhance` —— 方向盘语音键接听挂断、OK 键控 CarLife
- `ok-trip-reset` —— 长按 OK 清零「自启动起」里程

**诊断 / 运维**

- `recon` —— 一次抓全车机环境（固件、进程、端口、屏幕）
- `blackbox` —— 每 5 分钟写车机状态，查「过一夜入口没了」
- `bench-console` —— 应用网格里加终端入口
- `favw-tencent-mycar-fix` —— 修微信发地点后车机不弹窗
- `gaode-location-fix` —— 高德定位漂移修正（思路版）

---

## 状态怎么标

每个插件目录的 README 第一段就是这个，三种：

| 标记 | 含义 |
|---|---|
| ✅ **已实车验证通过** | 在我们自己的车上真跑通了，有验收记录 |
| ⚠️ **已装上车，功能未逐项验证** | 装进车机了、界面能看到，但功能没一项一项验 |
| ❌ **未实车验证** | 只有设计思路和代码，没在车上跑过 |

**别看错：❌ 那些不是成品，是草稿。**

---

## 插件总表

| 插件 | 状态 | 来源 | 干什么 |
|---|---|---|---|
| [auto-day-night](plugins/auto-day-night/README.md) | ⚠️ 已装上车 | 第三方 官方 | 跟随日夜信号切主题 |
| [smartlight-agl](plugins/smartlight-agl/README.md) | ⚠️ 已装上车 | 第三方 官方 | 导航转弯 ID.Light 灯带联动 |
| [carplay-fullscreen](plugins/carplay-fullscreen/README.md) | ⚠️ 已装上车 | 自研（基于元宝逻辑改） | CarPlay 连接后隐藏侧栏铺满屏 |
| [hud3](plugins/hud3/README.md) | ❌ 未验证 | 自研 | HUD 三件套：歌词 / 红绿灯 / 盲区窗 |
| [hud-frame](plugins/hud-frame/README.md) | ❌ 未验证 | 自研 | HUD 帧读写最小测试 |
| [hud360](plugins/hud360/README.md) | ❌ 未验证 | 自研 | 只读探测 360 的车速门限卡在哪一层 |
| [hud-lyric](plugins/hud-lyric/README.md) | ❌ 未验证 | 自研 | 手机取歌词 → HUD 两行显示 |
| [hud-lyric-bt](plugins/hud-lyric-bt/README.md) | ❌ 未验证 | 自研 | 蓝牙放歌来源的歌词上 HUD |
| [hud-lyric-cp](plugins/hud-lyric-cp/README.md) | ❌ 未验证 | 自研 | CarPlay 来源的歌词上 HUD |
| [hud-lyric-cl](plugins/hud-lyric-cl/README.md) | ❌ 未验证 | 自研 | CarLife 来源的歌词上 HUD |
| [carlife-res](plugins/carlife-res/README.md) | ❌ 未验证 | 自研 | 探测/修改 CarLife 投屏分辨率（带回滚） |
| [carlife-fullscreen](plugins/carlife-fullscreen/README.md) | ❌ 未验证 | 第三方 元宝 | CarLife 投屏铺满屏 |
| [carlife-fullscreen-opt](plugins/carlife-fullscreen-opt/README.md) | ❌ 未验证 | 自研优化 | 全屏方案的改进版 |
| [carlife-autoconnect](plugins/carlife-autoconnect/README.md) | ❌ 未验证 | 第三方 jackyyc | 手机发起无线 CarLife 后自动连 |
| [steering-key-enhance](plugins/steering-key-enhance/README.md) | ❌ 未验证 | 第三方 svw-skoda | 方向盘语音键接听挂断、OK 键控 CarLife |
| [ok-trip-reset](plugins/ok-trip-reset/README.md) | ❌ 未验证 | 第三方 jackyyc | 长按 OK 清零「自启动起」里程 |
| [favw-tencent-mycar-fix](plugins/favw-tencent-mycar-fix/README.md) | ❌ 未验证 | 第三方 AlieZ777 | 修微信发地点后车机不弹窗 |
| [gaode-location-fix](plugins/gaode-location-fix/README.md) | ❌ 未验证 | 自研 | 高德定位漂移修正（思路版） |
| [bench-console](plugins/bench-console/README.md) | ❌ 未验证 | 第三方 Kingman | 应用网格里加终端入口 |
| [nsport-studio](plugins/nsport-studio/README.md) | ❌ 未验证 | 第三方 兔 | N-SPORT 电子声浪（3001 音频未验） |
| [recon](plugins/recon/README.md) | ❌ 未验证 | 自研 | 一次抓全车机环境 |
| [blackbox](plugins/blackbox/README.md) | ❌ 未验证 | 自研 | 每 5 分钟写状态日志 |

第三方插件安装包在 [`packages/`](packages/README.md) 做离线镜像留存（附 SHA-256 校验，版权归原作者）；能上网时建议优先去原作者仓库 Releases 取最新版。各插件说明、前置、避坑、回退见对应目录 README。

---

## 唯一在车上真跑通的流程

**[实跑记录：U 盘 + 键盘 + 转接头 + 笔记本 → SSH 通](docs/实跑记录-U盘键盘笔记本SSH.md)**

ID.4 CROZZ / 3001 固件，实际走了一遍：`Ctrl+Alt+F1` 进 root 控制台 → `sh /tmp/swdlusb/install` → `addkey.sh` → 重启 → 笔记本连车机热点 → SSH 登入 → `idboss list`。每步带验收点，末尾 10 条坑都是真踩的。

> 插件框架本体（`install`、`idboss.sh`、应用商店、文件管理）不在公开区。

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
