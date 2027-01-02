> **最新（2027-01-02）**：底座 `IDBOSS-ID4-1.6.18.zip`（97,444 B，sha256 `fb0ed7fde9bb6c58eaf767e27712f1f940f67fdd9df0939522ab17e3444f6849`）；商店 2.3.11 / 界面 `2027-01-02.10`；同步目录多线并发，**下载安装包前先并发探测各镜像首包并自动选最快线路**，慢线/断线立即换下一条，不再逐条等 60 秒；底座更新 `IDBOSS-ID4-底座更新-1.0.16.tar.gz`（61,170 B，sha256 `23f463be8848465a1532644d063cb9939ebc1065f6655c45dca84edcb6d992ce`）。老车机装 1.0.16 即可，不用卸载重装。

# 安装包下载区

只保留 **IDBOSS ID4 底座 1 个（当前 1.6.4） + 插件 7 个（商店包）**。HUD 歌词的完整源码不再单发「完整源码包」，直接看 `plugins/hud-bt-lyric` 与 `plugins/hud-carlife-lyric` 目录。旧版/有 bug 的 CarLife 全屏包（V2.2 / V2.8 / 上游 0.1.2）已全部删除，不再提供下载。

> 第一次装先看 [车友安装指南](../docs/车友安装指南.md)，再按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 和每个插件的 `README.md` 做。完整 SHA-256 见 [`CHECKSUMS.txt`](CHECKSUMS.txt)。

## 一、底座（首次必装）

| 文件 | 版本 | 大小 | SHA-256 | 说明 |
|---|---|---|---|---|
| [IDBOSS-ID4-1.6.4.zip](IDBOSS-ID4-1.6.4.zip) | **1.6.4（当前版，2026-12-31）** 修「同步目录随机卡 16~40 秒」：车机到 CDN 的 TLS 握手忽快忽慢（实测 0.4 / 5.7 / 32.5 秒），旧 market.py 每次请求都新建连接=每次都赌握手；取清单还在关键路径问 GitHub 要 sha（5.8 秒）。现改：连接池复用（复用后 0.14~0.41 秒）、开机后台预热、取清单后台线程+3 秒截止（有缓存先返回）、sha 落盘 15 分钟。实测冷启动首次 1.6 秒、之后 12 次 0.21~0.46 秒、长跑 20 次无一次超 3 秒。1.6.3：清单地址改用 main 最新 sha、最新版本以远程清单为准（不提示降级）；1.6.2：同步不再白等 12 秒、版本缓存 10→2 分钟；1.6.1：HUD 看守 pidfile+cmdline 单实例；1.6：hud_guard 5 秒探活+watchdog 兜底；1.5：版本探测双路、8091 守护不堆实例；1.4/1.3：去 ?t= 慢请求、按版本标签拉清单 | 72,822 B | `3e7f2cbe900f659ae0fc9278f0f63a4fee99ba29fe102096bdb80be367725c1d` | 内含 `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`store_guard.sh`、`hud_guard.sh`、`fileman.py`、`watchdog.sh`、`web/index.html`、6 个插件的 `catalog/plugins.tsv`、`scripts/hook.sh`/`scripts/addkey.sh` 关键备份、说明文件；解压到 U 盘根目录，按《车友安装指南》执行。 |

底座装完提供 root SSH、8091 插件商店、8090 文件管理、开机自启守护。**不是安卓 APK，不会在桌面多图标。**

## 一·补、老车机升级（不用 SSH / U 盘）

| 文件 | 大小 | 用途 |
|---|---|---|
| [IDBOSS-ID4-打转向自动360-1.0.0.tar.gz](IDBOSS-ID4-打转向自动360-1.0.0.tar.gz) | IDBOSS ID4 打转向自动360 | **1.0.0（当前版）** | 19,103 B | 左转向 0~14 km/h 实车 4/4 弹出，高速 81 km/h 零误弹；停灯 10s 自动关；速度锁存 ≤10 km/h 重武装；零 Java attach、零改布局、零重启车机/服务；右向具体出图待肉眼复核 | `6444ca137c24cdb88408c7c7510c6a7393fca2d9e007ff70c4427c3ad8c98670` |
| [IDBOSS-ID4-底座更新-1.0.8.tar.gz](IDBOSS-ID4-底座更新-1.0.8.tar.gz) | 61,170 B | **当前版**：下载前先并发探测各镜像首包，自动走最快线路；某条慢/断/校验不对立即换下一条，不再逐条等 60 秒；同步目录继续多线并发 + 内置目录快照兜底；商店 2.3.11 / 界面 2027-01-02.10。装法：8091 →「同步目录」→「在线安装」，或手机下载本包后在 8091「上传插件包」离线装；装完约 3 秒自动跑一次并重启商店，不用卸载整个底座、不用重启车机。 |
| [IDBOSS-ID4-底座更新-1.0.7.tar.gz](IDBOSS-ID4-底座更新-1.0.7.tar.gz) | 41,040 B | 旧版（保留历史）：去掉同步等 GitHub API，但清单仍串行逐源试、每源 4 秒，慢热点会全超时。 |
| [IDBOSS-ID4-底座更新-1.0.6.tar.gz](IDBOSS-ID4-底座更新-1.0.6.tar.gz) | 39,662 B | 旧版（保留历史）：默认源切 jsDelivr，但取清单前仍会等 GitHub API，国内易卡在“同步目录”。 |
| [IDBOSS-ID4-底座更新-1.0.4.tar.gz](IDBOSS-ID4-底座更新-1.0.4.tar.gz) | 34,346 B | 旧版（保留历史）：修 python2 导致 8091 打不开；新装请用 1.0.16。 |

覆盖前自动备份 `index.html.bak-时间戳`、`store.py.bak-时间戳`；本机版本不比本包旧时自动跳过，不会把新界面打回旧版。只换这两个文件，不碰原厂组件。

**要回退界面/底座**：底座包自带 `rollback` 脚本，在车机 root 控制台 `sh /tmp/swdlusb/rollback` 即可回到安装前的原厂状态；仓库不再单独发旧版回退包（旧包已删除，指向它们会让车友下到死链）。


## 二、IDBOSS ID4 商店包（8 个）

| 文件 | 插件显示名 | 版本 | 大小 | 实车验证状态 | SHA-256 |
|---|---|---|---|---|---|
| [IDBOSS-ID4-语音扩展包-0.3.0.tar.gz](IDBOSS-ID4-%E8%AF%AD%E9%9F%B3%E6%89%A9%E5%B1%95%E5%8C%85-0.3.0.tar.gz) | IDBOSS ID4 语音扩展包 | **0.3.0（当前版）** | 2,580,214 B | WebSocket 实时推送 + alwaysOn 连续对话 + 防闲聊误切；实车订阅/自检/防误触通过，连续切歌口述待验；顶层 `voice-expand/`（旧 0.2.9 包保留未覆盖） | `e9cfd50f7b3f147a60be80cb15f5b05854e4f6958e49d6b10838bf16abfbc287` |
| [IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz](IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz) | IDBOSS ID4 CarLife 全屏 V14 | 14.1 | 56,240 B | 14.1 修复左上角原厂左侧竖栏时间/温度字印（待实车复验）；底层 3001/HCN1.1.153/1560×700 实车跑过；仍有：图标偏小、点进约 0.5 秒拉扯 | `4515665f559b79aaf2170d29505d57969a3d3c719d74455d542557034a16c6b2` |
| [IDBOSS-ID4-HUD蓝牙歌词-0.1.6.tar.gz](IDBOSS-ID4-HUD蓝牙歌词-0.1.6.tar.gz) | IDBOSS ID4 HUD 蓝牙歌词 | **0.1.6（当前版）** | 4,813,279 B | 0.1.6 根治「开播后歌词慢半拍才上来」：真空闲升沿秒认播放（不再白等 2.5 秒去抖）+ 首句直显（连蓝牙点播放 1 秒级出词）；隔夜补发的旧句用上次显示记录（时间戳+sid）比对挡掉，首句直显后 4 秒无推进也撤屏；探测 0.5→0.35 秒。0.1.5 修一闪一灭（去抖 2.5 秒 / CPU 9.4%）；0.1.4/0.1.3 修一下有一下没有、下一句慢一拍；仅 3001/HCN1.1.153/AR-HUD；需 Python3.11 | `0beb23f4c5054998dbeffbbd988ee7b43b5ea779a8cab6344e865734a0ade7df` |
| [IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz](IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz) | IDBOSS ID4 HUD CarLife歌词 | 0.1.3 | 4,808,764 B | 0.1.3 与蓝牙版同步提速：取帧 0.5→0.125 秒、看守 v5.9，实测上屏 127~129 毫秒；install.sh 改换 inode 覆盖；仅 3001/HCN1.1.153/AR-HUD；不需 Python3.11 | `039e2eacebdd005db87e06d34819b3ed7e2f3ce52a481347c2f0df681ac38088` |
| [IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz) | IDBOSS ID4 天气常驻卡片 | **1.0.4（当前版）** | 14,839 B | v10：开机只盯安卓入口（1 秒重试、curl 超时 2 秒）；计时改 `/proc/uptime`、日志带 `[up=Xs]` 可量真实出数秒数；保鲜每秒比内容、变了就回桌面；修 `boot` 把 flock 遗传给 `watch`（boot 死后新 boot 起不来）；看护 30 秒→5 秒 | `0a4ebdb7fa7acf6841a0e469e201cad43e4f169b3210c8f5ecf3eb779863d1a3` |
| [IDBOSS-ID4-联网体检-1.0.0.tar.gz](IDBOSS-ID4-联网体检-1.0.0.tar.gz) | IDBOSS ID4 联网体检 | 1.0.0 | 4,035 B | ⚠️ 只读诊断件，未实车跑过；不改任何规则 | `0dfac4def9bf6a91ac27900b1332a739eda188606abe26ee8fbc2588d49c35cf` |
| [IDBOSS-ID4-底座更新-1.0.8.tar.gz](IDBOSS-ID4-%E5%BA%95%E5%BA%A7%E6%9B%B4%E6%96%B0-1.0.8.tar.gz) | IDBOSS ID4 底座更新 | 1.0.8（旧版） | 59,364 B | 清单多线并发、内置快照兜底；下载仍逐条串行等 60 秒 | `d701db39bae79390aa7f4791888136856a3038af4f7381e26e7474708c6e90e5` |
| [IDBOSS-ID4-底座更新-1.0.16.tar.gz](IDBOSS-ID4-%E5%BA%95%E5%BA%A7%E6%9B%B4%E6%96%B0-1.0.16.tar.gz) | IDBOSS ID4 底座更新 | **1.0.16（当前版）** | 61,170 B | 下载前并发探速自动选最快线路，慢线立即换线；商店 2.3.11 / 界面 2027-01-02.10 | `23f463be8848465a1532644d063cb9939ebc1065f6655c45dca84edcb6d992ce` | `d701db39bae79390aa7f4791888136856a3038af4f7381e26e7474708c6e90e5` |
| [IDBOSS-ID4-底座更新-1.0.7.tar.gz](IDBOSS-ID4-底座更新-1.0.7.tar.gz) | IDBOSS ID4 底座更新 | 1.0.7（旧版） | 41,040 B | 不等 GitHub API，但清单仍串行每源 4 秒，慢热点会超时 | `2a472a44b08c1e972480e140488c02417b44d46c296ae04880aaeb50125edde9` |
| [IDBOSS-ID4-底座更新-1.0.6.tar.gz](IDBOSS-ID4-底座更新-1.0.6.tar.gz) | IDBOSS ID4 底座更新 | 1.0.6（旧版） | 39,662 B | 默认 jsDelivr 主源/GitHub 兜底，支持 302 跳转；取清单前仍会等 GitHub API | `a2ca6f4aed5d183b81c5b9cb07f5e902338911bee003f0eab2f7b0b9b9469971` |
| [IDBOSS-ID4-底座更新-1.0.4.tar.gz](IDBOSS-ID4-底座更新-1.0.4.tar.gz) | IDBOSS ID4 底座更新 | 1.0.4（旧版） | 34,346 B | 修 python2 导致 8091 打不开 | `20005d084bdde68088fa6d396be2995145e87c1584af119e5c3dfc987a54cda4` |

**安装前提（前 5 个一样）：** 需要 root 权限 + root SSH；**都不需要 ADB**；先装 `IDBOSS-ID4-1.6.4.zip` 底座（天气卡片也可按 README 纯 SSH 手动装）；HUD 两个歌词插件首次必须由 root SSH 在驻车 P 挡执行插件目录 `install.sh` 装 HUD 注入本体；蓝牙歌词还要先装 `/data/idboss/py311/bin/python3`。
**「底座更新」插件不一样：** 在 8091 商店里点「在线安装」就行，不用另开 SSH；它是拿来把商店和插件都在车上点按钮更新的。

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
