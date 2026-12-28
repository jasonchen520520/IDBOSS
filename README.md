# IDBOSS — 一汽-大众 ID. 车机插件仓库

面向 **ID.4 CROZZ / ID.3 / ID.4 X**（ICAS3 / MEB Gen1 车机，实车验证基线：SW 3001 + HMI HCN1.1.153 + 1560×700 + 原厂 AR-HUD）。

本仓库只保留 **5 个已成功插件 + IDBOSS 底座包 + 通用文档**；所有旧版、未成功、未实车验证的插件与旧包已全部删除。`index.json` 是 IDBOSS 商店在线清单，只列这 5 个。

> 刷机有风险，出问题自负；仅个人学习交流，禁止商业用途。详见 [DISCLAIMER.md](DISCLAIMER.md)。

## 保留的 5 个插件

| 插件 | 版本 | 作用 | 适用 / 验证状态 | 完整说明（前置/脚本/安装/验收/回滚/避坑） |
|---|---|---|---|---|
| IDBOSS CarPlay / CarLife 全屏 V2.8 | 2.8 | CarPlay/CarLife 投屏铺满、隐藏侧栏；V2.8 修复重复刷新导致 CarLife 黑屏、hub 页被拉宽 | ID.4 CROZZ 3001/HCN1.1.153/1560×700；全屏已实车验证，V2.8 改动按实车部署记录，包未单独复测 | [plugins/carplay-carlife-fullscreen-v6/README.md](plugins/carplay-carlife-fullscreen-v6/README.md) |
| IDBOSS CarLife 全屏 | 0.1.2 | 只做 CarLife：连接铺满、隐藏侧栏，退出/停用恢复原厂 | ID.4 CROZZ 3001/HCN1.1.153；已实车验证 | [plugins/carlife-fullscreen/README.md](plugins/carlife-fullscreen/README.md) |
| IDBOSS 天气常驻卡片 | 1.0.0 | 开机自动修网络并拉起天气 App 补数，上车不用手点天气卡 | ID.4 CROZZ 3001/HCN1.1.153；已实车验证 | [plugins/weather-card-keepalive/README.md](plugins/weather-card-keepalive/README.md) |
| IDBOSS HUD 蓝牙歌词 | 0.1.0 | 只管手机蓝牙连接/播放的歌词上原厂 AR-HUD | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；底层 v6.2 已实车验证，拆分包待单独复验 | [plugins/hud-bt-lyric/README.md](plugins/hud-bt-lyric/README.md) |
| IDBOSS HUD CarLife歌词 | 0.1.0 | 只管 CarLife 连车机播放的歌词上原厂 AR-HUD | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；底层 0.2.9 已实车验证，拆分包待单独复验 | [plugins/hud-carlife-lyric/README.md](plugins/hud-carlife-lyric/README.md) |

**规则：**
- 两个全屏插件**只能二选一**启用，不能同时开。
- 两个 HUD 歌词插件相互独立，**可同时启用**，各管各的来源；红绿灯倒计时已移除，不抓屏、不落截图。
- 全部插件**都不需要 ADB**；都需要 **root 权限 + root SSH**；首次装底座需要 U 盘 + USB 有线键盘（救机退路）；HUD 安装/回滚必须驻车 P 挡。
- 蓝牙歌词额外需要 `/data/idboss/py311/bin/python3`（包内带 `install-py311.sh`，需另备 `py311.tar.gz`）；CarLife 歌词不需要 Python3.11。

## 从零开始（第一次装看这里）

1. [车友安装指南](docs/车友安装指南.md)：准备 U 盘 + USB 键盘 + 笔记本，装 IDBOSS 底座，验收 SSH/8091/8090，回滚。
2. [已上架插件操作流程](docs/已上架插件操作流程.md)：5 个插件前置、安装、验收、停用卸载、回滚总览（每个插件细节以各自 README 为准）。
3. [插件清单](docs/插件清单.md) / [插件能不能用总表](docs/插件能不能用总表.md)：5 个保留插件的状态、固件、验证边界。
4. [packages/README.md](packages/README.md)：底座包、5 个商店包、2 个完整源码包与校验值。

最短流程：

```text
U 盘 FAT32 放 IDBOSS-1.1.zip 解压文件 + 自己的 id_ed25519.pub
→ 车机 P 挡通电插 U 盘/键盘，Ctrl+Alt+F1 进 root（用户 root，空密码）
→ sh /tmp/swdlusb/install
→ sh /tmp/swdlusb/addkey.sh
→ 看 U 盘根目录 安装结果.txt，重启车机
→ 连车机热点，ssh root@10.173.189.1 执行 idboss list
→ 浏览器 http://10.173.189.1:8091 → 仓库 → 同步目录（应只看到 5 个）→ 在线安装 → 按 README 验收后启用
```

**红线：**
- **禁止 `systemctl stop/restart vw-hmi`**（本车该服务会触发整车重启）；HMI 重启用下电锁车再上电或长按中控电源键。
- **HUD 插件只允许受控重启 `arcreator.service` 单服务**；不整机重启、不碰原厂 HMI。
- 保留 SSH 或 USB 键盘退路；出问题先停插件再断电重启中控。
- 车机端歌词/抓屏/调试文件第一时间清理，日志不写歌词正文，截图只走 `/dev/shm` 用完即删。

## 目录说明

| 路径 | 内容 |
|---|---|
| `plugins/` | 仅 5 个保留插件目录；每个目录内 README 写清 root/SSH/ADB 前置、脚本、安装、验收、回滚、避坑 |
| `packages/` | `IDBOSS-1.1.zip` 底座、5 个商店包、2 个 HUD 完整源码包、`CHECKSUMS.txt`、`README.md` |
| `docs/车友安装指南.md` | 底座安装/SSH/验收/回滚 + 5 个插件总览 |
| `docs/已上架插件操作流程.md` | 5 个插件操作流程总览（链接到各插件 README） |
| `docs/插件清单.md`、`docs/插件能不能用总表.md` | 保留插件清单、验证状态 |
| `docs/实跑记录-U盘键盘笔记本SSH.md` | 底座真实上车记录 |
| `docs/持久化-自研说明.md` | 开机自启持久化原理 |
| `docs/无线CarLife.md` | 原厂无线 CarLife 使用说明 |
| `docs/index.html`、`docs/qr.html` | 仓库页面/群二维码页 |

## 底座与持久化

- IDBOSS 底座是 Web 控制台（不是安卓 APK）：`http://<车机IP>:8090/` 文件管理、`http://<车机IP>:8091/` 插件商店；装完带 root SSH、开机自启守护。
- 车机根文件系统只读，持久化走 `/lge/app_rw/wlan/wlan_startup.sh` 注入 + `busybox.suid` 提权 + 原厂 sshd 22 端口，不新建 systemd 单元、不抢 22 端口；详见 [docs/持久化-自研说明.md](docs/持久化-自研说明.md)。

## 群聊

永久链接：<https://jasonchen520520.github.io/IDBOSS/qr.html>（页面内二维码每周轮换）

<img src="docs/assets/group-qr.png" width="200" alt="微信群二维码（当前批次）">

## English (summary)

VW ID. head-unit plugin repo for ICAS3 / MEB Gen1 (verified baseline: ID.4 CROZZ SW 3001 / HCN1.1.153 / 1560×700 / AR-HUD). Only 5 working plugins remain: CarPlay/CarLife fullscreen V2.8, CarLife fullscreen 0.1.2, weather card keepalive 1.0.0, HUD Bluetooth lyrics 0.1.0, HUD CarLife lyrics 0.1.0. No ADB needed; root + SSH required; never run `systemctl stop/restart vw-hmi`. Modding your car can brick the head unit and may void the warranty; use at your own risk.