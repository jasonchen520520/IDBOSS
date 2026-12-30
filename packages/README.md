# 安装包下载区

只保留 **IDBOSS ID4 底座 1 个（当前 1.2） + 插件 6 个（商店包） + 2 个 HUD 完整源码包**。旧版/有 bug 的 CarLife 全屏包（V2.2 / V2.8 / 上游 0.1.2）已全部删除，不再提供下载。

> 第一次装先看 [车友安装指南](../docs/车友安装指南.md)，再按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 和每个插件的 `README.md` 做。完整 SHA-256 见 [`CHECKSUMS.txt`](CHECKSUMS.txt)。

## 一、底座（首次必装）

| 文件 | 版本 | 大小 | SHA-256 | 说明 |
|---|---|---|---|---|
| [IDBOSS-ID4-1.2.zip](IDBOSS-ID4-1.2.zip) | **1.2（当前版，2026-12-30）** 商店前端/后端换成 2.2.0 那套（`store.py` 32,870 B、`web/index.html` 61,680 B、`market.py` 8,855 B），插件目录 `catalog/plugins.tsv` 与线上 `index.json` 对齐为 **6 个**；说明文件补上 USB 扩展器、6 个插件清单与前置条件 | 64,566 B | `c916143bb94d70e54beaba3ba19917546cafb9d912a15378482937be95171f87` | 内含 `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`fileman.py`、`watchdog.sh`、`web/index.html`、6 个插件的 `catalog/plugins.tsv`、`scripts/hook.sh`/`scripts/addkey.sh` 关键备份、说明文件；解压到 U 盘根目录，按《车友安装指南》执行。 |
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
| [IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz) | IDBOSS ID4 天气常驻卡片 | **1.0.4（当前版）** | 14,839 B | v10：开机只盯安卓入口（1 秒重试、curl 超时 2 秒）；计时改 `/proc/uptime`、日志带 `[up=Xs]` 可量真实出数秒数；保鲜每秒比内容、变了就回桌面；修 `boot` 把 flock 遗传给 `watch`（boot 死后新 boot 起不来）；看护 30 秒→5 秒 | `0a4ebdb7fa7acf6841a0e469e201cad43e4f169b3210c8f5ecf3eb779863d1a3` |
| [IDBOSS-ID4-天气常驻卡片-1.0.3.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.3.tar.gz) | IDBOSS ID4 天气常驻卡片 | 1.0.3（旧版） | 13,315 B | 开机不判前台、入口 2 秒重试；已被 1.0.4 取代 | `91a9eef7fbf2fc728ce8e9549e8d9e06181ac8e426e2239dd7ec0dc0ce9a8188` |
| [IDBOSS-ID4-天气常驻卡片-1.0.2.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.2.tar.gz) | IDBOSS ID4 天气常驻卡片 | 1.0.2（旧版） | 12,979 B | 出数后立刻回桌面、不再固定空等 5+2 秒；已被 1.0.3 取代 | `a7476154a2dfd7029cc11dafa6cb496e405c598e153e9683d37fdbbd707b461e` |
| [IDBOSS-ID4-天气常驻卡片-1.0.0.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.0.tar.gz) | IDBOSS ID4 天气常驻卡片 | 1.0.0（回退） | 9,423 B | 回退用：出卡 15~30 秒的原始版 | `1af79150ef79715a05430822af91a6fca0d383bf4fea003e5b84d2907586f53a` |
| [IDBOSS-ID4-HUD蓝牙歌词-0.1.2.tar.gz](IDBOSS-ID4-HUD蓝牙歌词-0.1.2.tar.gz) | IDBOSS ID4 HUD 蓝牙歌词 | 0.1.2 | 4,811,973 B | 本体已回流：歌词读取 v6.8 + 统一看守 v5.8，空帧序号递增；2026-12-30 随车实测未通过（AR 反复 failed、看守每 3 分钟被换），待修；仅 3001/HCN1.1.153/AR-HUD；需 Python3.11 | `fe836c6cc3c89d713f3a9144a02a7029dc3fba237682d21d7c6445ce958bfca5` |
| [IDBOSS-ID4-HUD蓝牙歌词-0.1.1.tar.gz](IDBOSS-ID4-HUD蓝牙歌词-0.1.1.tar.gz) | IDBOSS ID4 HUD 蓝牙歌词 | 0.1.1（旧，回退用） | 3,985,940 B | 包里本体仍为 v6.2 + 拆开的小看守，残留问题未根治 | `dd7d4dc4791c7257976b0014a14255728f252cc4eb959d7eb7a4ef6fa3aa271f` |
| [IDBOSS-ID4-HUD-CarLife歌词-0.1.2.tar.gz](IDBOSS-ID4-HUD-CarLife歌词-0.1.2.tar.gz) | IDBOSS ID4 HUD CarLife歌词 | 0.1.2 | 4,807,466 B | 本体已回流：统一看守 v5.8 + daemon/字形表，空帧序号递增；2026-12-30 随车实测未通过（AR 反复 failed、看守每 3 分钟被换），待修；仅 3001/HCN1.1.153/AR-HUD；不需 Python3.11 | `879e91b20c61b1dc6ae6f6048fd33c8e6587f59a106c3d790d3fb818d62b8b0f` |
| [IDBOSS-ID4-HUD-CarLife歌词-0.1.1.tar.gz](IDBOSS-ID4-HUD-CarLife歌词-0.1.1.tar.gz) | IDBOSS ID4 HUD CarLife歌词 | 0.1.1（旧，回退用） | 3,981,648 B | 包里本体仍是旧看守，残留问题未根治 | `cb16278c88e1cfbae986d6a42ef1da99e99dfc64602fc74b8b163ed268dfdf27` |
| [IDBOSS-ID4-联网体检-1.0.0.tar.gz](IDBOSS-ID4-联网体检-1.0.0.tar.gz) | IDBOSS ID4 联网体检 | 1.0.0 | 4,035 B | ⚠️ 只读诊断件，未实车跑过；不改任何规则 | `0dfac4def9bf6a91ac27900b1332a739eda188606abe26ee8fbc2588d49c35cf` |
| [IDBOSS-ID4-底座更新-1.0.4.tar.gz](IDBOSS-ID4-底座更新-1.0.4.tar.gz) | IDBOSS ID4 底座更新 | **1.0.4（当前版）** | 34,346 B | 商店里的第 6 个插件：界面/插件都能在车上点按钮更新；修 python2 导致 8091 打不开 | `20005d084bdde68088fa6d396be2995145e87c1584af119e5c3dfc987a54cda4` |

**安装前提（前 5 个一样）：** 需要 root 权限 + root SSH；**都不需要 ADB**；先装 `IDBOSS-ID4-1.2.zip` 底座（天气卡片也可按 README 纯 SSH 手动装）；HUD 两个歌词插件首次必须由 root SSH 在驻车 P 挡执行插件目录 `install.sh` 装 HUD 注入本体；蓝牙歌词还要先装 `/data/idboss/py311/bin/python3`。
**第 6 个（底座更新）不一样：** 在 8091 商店里点「在线安装」就行，不用另开 SSH；它是拿来把商店和插件都在车上点按钮更新的。

**可共存：**
- CarLife 全屏只留 V14 一版，不要再装任何旧全屏插件（仓库里已全部删除）。
- `HUD 蓝牙歌词` 与 `HUD CarLife歌词` **可同时启用**：0.1.2 起两个插件共用同一个统一看守，装一个就能同时管蓝牙和 CarLife 两种来源，插件页两个插件会显示在同一个进程上，属正常。

## 三、HUD 完整源码包（含 `idboss/` 源目录，SSH 手动用）

| 文件 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| [IDBOSS-ID4-HUD蓝牙歌词-0.1.1-完整源码.tar.gz](IDBOSS-ID4-HUD蓝牙歌词-0.1.1-完整源码.tar.gz) | 3,991,547 B | `d504f0f92a07bd5e88fb6da2a383393c5f8fc8551897b9f79a58ce6972692dea` | 蓝牙歌词完整源码/安装包（含 `idboss/`、`install-py311.sh`、README） |
| [IDBOSS-ID4-HUD-CarLife歌词-0.1.1-完整源码.tar.gz](IDBOSS-ID4-HUD-CarLife歌词-0.1.1-完整源码.tar.gz) | 3,986,928 B | `cf28f65c431e147181590d877e391ad47c0d9ac8fb7a5085cb4e0e6ee70ea26c` | CarLife 歌词完整源码/安装包（含 `idboss/`、README） |

## 四、校验

```sh
cd packages
sha256sum -c CHECKSUMS.txt
```

所有包均由本仓库当前 `plugins/` 源码重新打包；旧包已删。若校验不一致，不要安装，重新下载。
