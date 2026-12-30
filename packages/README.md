# 安装包下载区

只保留 **IDBOSS ID4 底座 1 个（当前 1.2） + 插件 6 个（商店包）**。HUD 歌词的完整源码不再单发「完整源码包」，直接看 `plugins/hud-bt-lyric` 与 `plugins/hud-carlife-lyric` 目录。旧版/有 bug 的 CarLife 全屏包（V2.2 / V2.8 / 上游 0.1.2）已全部删除，不再提供下载。

> 第一次装先看 [车友安装指南](../docs/车友安装指南.md)，再按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 和每个插件的 `README.md` 做。完整 SHA-256 见 [`CHECKSUMS.txt`](CHECKSUMS.txt)。

## 一、底座（首次必装）

| 文件 | 版本 | 大小 | SHA-256 | 说明 |
|---|---|---|---|---|
| [IDBOSS-ID4-1.3.zip](IDBOSS-ID4-1.3.zip) | **1.3（当前版，2026-12-31）** 修两件事：① `market.py` 先问 jsDelivr 数据接口要仓库最新版本号，按版本标签（如 `@v0.1.4`）拉清单，绕开 `@main` 约 12 小时 CDN 缓存，拉不到再回 `@main`；② 新增 `store_guard.sh`（每 5 秒看 8091，不在就拉起，实测 1 秒内回），`watchdog.sh` 每轮保证它活着。商店仍是 2.2.0，插件目录仍 6 个 | 67,396 B | `f9b0d15bca68fc4a34c8cb6ec474f74c85d321d42a8e56e02d897264387bd256` | 内含 `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`store_guard.sh`、`fileman.py`、`watchdog.sh`、`web/index.html`、6 个插件的 `catalog/plugins.tsv`、`scripts/hook.sh`/`scripts/addkey.sh` 关键备份、说明文件；解压到 U 盘根目录，按《车友安装指南》执行。 |
| [IDBOSS-ID4-1.1.zip](IDBOSS-ID4-1.1.zip) | 1.1（2026-12-29，**旧版，别再用它新装**）商店是旧前端，`catalog` 只有 5 个插件且版本全是老的（CarLife 14.0 / 天气 1.0.0 / 歌词 0.1.0），装完还得再点一次底座更新 | 62,672 B | `d167fea92a464fe2a7239195aa9ff37e9050e0cc2fe5c917a9819bd676a3ee2f` | 只作已装车友回退留存 |

底座装完提供 root SSH、8091 插件商店、8090 文件管理、开机自启守护。**不是安卓 APK，不会在桌面多图标。**

## 一·补、老车机升级（不用 SSH / U 盘）

| 文件 | 大小 | 用途 |
|---|---|---|
| [IDBOSS-ID4-底座更新-1.0.4.tar.gz](IDBOSS-ID4-底座更新-1.0.4.tar.gz) | 34,346 B | **当前版**：修复底座更新后补拉商店误用系统 python2、导致 8091 短暂打不开的问题；内容就是 1.2 底包里的同一套 `store.py`/`index.html`/`market.py`。装法：8091 →「同步目录」→「在线安装」，装完 3 秒自动跑一次并重启商店，30 秒后刷新页面即可。 |
| [IDBOSS-ID4-底座更新-1.0.2.tar.gz](IDBOSS-ID4-底座更新-1.0.2.tar.gz) | 34,295 B | 旧版：换 2.2.0 界面（无 python2 修复）。已被 1.0.4 取代，别新装 |
| [IDBOSS-ID4-底座更新-1.0.0.tar.gz](IDBOSS-ID4-底座更新-1.0.0.tar.gz) | 32,308 B | 回退版：只换「更新中心」旧界面（界面无「本次更新了什么」、更新中心不比远端版本）。新版界面出问题时装这个回去。 |

覆盖前自动备份 `index.html.bak-时间戳`、`store.py.bak-时间戳`；本机版本不比本包旧时自动跳过，不会把新界面打回旧版。只换这两个文件，不碰原厂组件。


## 二、IDBOSS ID4 商店包（6 个，天气另有 1.0.3 / 1.0.2 / 1.0.0 回退包）

| 文件 | 插件显示名 | 版本 | 大小 | 实车验证状态 | SHA-256 |
|---|---|---|---|---|---|
| [IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz](IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz) | IDBOSS ID4 CarLife 全屏 V14 | 14.1 | 56,240 B | 14.1 修复左上角原厂左侧竖栏时间/温度字印（待实车复验）；底层 3001/HCN1.1.153/1560×700 实车跑过；仍有：图标偏小、点进约 0.5 秒拉扯 | `4515665f559b79aaf2170d29505d57969a3d3c719d74455d542557034a16c6b2` |
| [IDBOSS-ID4-HUD蓝牙歌词-0.1.4.tar.gz](IDBOSS-ID4-HUD蓝牙歌词-0.1.4.tar.gz) | IDBOSS ID4 HUD 蓝牙歌词 | 0.1.4 | 4,810,631 B | 0.1.4 修「歌词一下有一 下没有」（上车门槛 5→20 秒、清屏线 12→45 秒）；0.1.3 修「下一句慢一拍」：取词扫描 0.5→0.2 秒、取帧节流 0.5→0.125 秒，车上实测推一句词到玻璃 127~129 毫秒；install.sh 改 .new+mv 换 inode 覆盖注入库；仅 3001/HCN1.1.153/AR-HUD；需 Python3.11 | `e6f5cb57748b2c5fa9fc85be90a4eff0170e043bc6f6e67a1f3e69f00e4a7169` |
| [IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz](IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz) | IDBOSS ID4 HUD CarLife歌词 | 0.1.3 | 4,808,764 B | 0.1.3 与蓝牙版同步提速：取帧 0.5→0.125 秒、看守 v5.9，实测上屏 127~129 毫秒；install.sh 改换 inode 覆盖；仅 3001/HCN1.1.153/AR-HUD；不需 Python3.11 | `039e2eacebdd005db87e06d34819b3ed7e2f3ce52a481347c2f0df681ac38088` |
| [IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz) | IDBOSS ID4 天气常驻卡片 | **1.0.4（当前版）** | 14,839 B | v10：开机只盯安卓入口（1 秒重试、curl 超时 2 秒）；计时改 `/proc/uptime`、日志带 `[up=Xs]` 可量真实出数秒数；保鲜每秒比内容、变了就回桌面；修 `boot` 把 flock 遗传给 `watch`（boot 死后新 boot 起不来）；看护 30 秒→5 秒 | `0a4ebdb7fa7acf6841a0e469e201cad43e4f169b3210c8f5ecf3eb779863d1a3` |
| [IDBOSS-ID4-天气常驻卡片-1.0.3.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.3.tar.gz) | IDBOSS ID4 天气常驻卡片 | 1.0.3（旧版） | 13,315 B | 开机不判前台、入口 2 秒重试；已被 1.0.4 取代 | `91a9eef7fbf2fc728ce8e9549e8d9e06181ac8e426e2239dd7ec0dc0ce9a8188` |
| [IDBOSS-ID4-天气常驻卡片-1.0.2.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.2.tar.gz) | IDBOSS ID4 天气常驻卡片 | 1.0.2（旧版） | 12,979 B | 出数后立刻回桌面、不再固定空等 5+2 秒；已被 1.0.3 取代 | `a7476154a2dfd7029cc11dafa6cb496e405c598e153e9683d37fdbbd707b461e` |
| [IDBOSS-ID4-天气常驻卡片-1.0.0.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.0.tar.gz) | IDBOSS ID4 天气常驻卡片 | 1.0.0（回退） | 9,423 B | 回退用：出卡 15~30 秒的原始版 | `1af79150ef79715a05430822af91a6fca0d383bf4fea003e5b84d2907586f53a` |
| [IDBOSS-ID4-联网体检-1.0.0.tar.gz](IDBOSS-ID4-联网体检-1.0.0.tar.gz) | IDBOSS ID4 联网体检 | 1.0.0 | 4,035 B | ⚠️ 只读诊断件，未实车跑过；不改任何规则 | `0dfac4def9bf6a91ac27900b1332a739eda188606abe26ee8fbc2588d49c35cf` |
| [IDBOSS-ID4-底座更新-1.0.4.tar.gz](IDBOSS-ID4-底座更新-1.0.4.tar.gz) | IDBOSS ID4 底座更新 | **1.0.4（当前版）** | 34,346 B | 商店里的第 6 个插件：界面/插件都能在车上点按钮更新；修 python2 导致 8091 打不开 | `20005d084bdde68088fa6d396be2995145e87c1584af119e5c3dfc987a54cda4` |

**安装前提（前 5 个一样）：** 需要 root 权限 + root SSH；**都不需要 ADB**；先装 `IDBOSS-ID4-1.3.zip` 底座（天气卡片也可按 README 纯 SSH 手动装）；HUD 两个歌词插件首次必须由 root SSH 在驻车 P 挡执行插件目录 `install.sh` 装 HUD 注入本体；蓝牙歌词还要先装 `/data/idboss/py311/bin/python3`。
**第 6 个（底座更新）不一样：** 在 8091 商店里点「在线安装」就行，不用另开 SSH；它是拿来把商店和插件都在车上点按钮更新的。

**可共存：**
- CarLife 全屏只留 V14 一版，不要再装任何旧全屏插件（仓库里已全部删除）。
- `HUD 蓝牙歌词` 与 `HUD CarLife歌词` **可同时启用**：0.1.2 起两个插件共用同一个统一看守，装一个就能同时管蓝牙和 CarLife 两种来源，插件页两个插件会显示在同一个进程上，属正常。

## 三、HUD 歌词源码（不再单独发包）

源码就在仓库里，SSH 手动用直接取 `plugins/hud-bt-lyric/`（含 `idboss/`、`install-py311.sh`、`install.sh`、README）与 `plugins/hud-carlife-lyric/`。0.1.1 时代的「完整源码」包已删除，内容和现在的插件目录重复。

## 四、校验

```sh
cd packages
sha256sum -c CHECKSUMS.txt
```

所有包均由本仓库当前 `plugins/` 源码重新打包；旧包已删。若校验不一致，不要安装，重新下载。
