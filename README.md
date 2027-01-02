# IDBOSS ID4 — 一汽-大众 ID. 车机插件仓库

面向 **ID.4 CROZZ / ID.3 / ID.4 X**（ICAS3 / MEB Gen1 车机，实车验证基线：SW 3001 + HMI HCN1.1.153 + 1560×700 + 原厂 AR-HUD）。

本仓库只保留 **8 个插件 + IDBOSS ID4 底座包（当前 1.6.2）+ 通用文档**；所有旧版、有 bug 的旧包已全部删除。`index.json` 是 IDBOSS ID4 商店在线清单，只列这 8 个。CarLife 全屏只留实车跑过、问题最少的 **V14** 一版，其它全屏版本（V2.2/V2.8/上游 0.1.2）已全部下架删除。

> 刷机有风险，出问题自负；仅个人学习交流，禁止商业用途。详见 [DISCLAIMER.md](DISCLAIMER.md)。

## 保留的 8 个插件

| 插件 | 版本 | 作用 | 适用 / 验证状态 | 完整说明（前置/脚本/安装/验收/回滚/避坑） |
|---|---|---|---|---|
| IDBOSS ID4 CarLife 全屏 V14 | 14.1 | CarLife 投屏铺满 1558×696、盖掉左侧 195px 侧栏，退出恢复原厂；14.1 修字印 | ID.4 CROZZ 3001/HCN1.1.153/1560×700；实车跑过+14.1字印修复待复验；仍有图标偏小、点进约 0.5 秒拉扯 | [plugins/carlife-fullscreen-v14/README.md](plugins/carlife-fullscreen-v14/README.md) |
| IDBOSS ID4 天气常驻卡片 | 1.0.4 | 卡片没数据就拉起天气 App、每秒查状态、一出数立刻回桌面，补数实测 2~3 秒；v10 开机头 90 秒只盯安卓入口（1 秒重试），计时改 `/proc/uptime`、日志带 `[up=Xs]`，修 boot 死后起不来 | ID.4 CROZZ 3001/HCN1.1.153；1.0.0 已实车验证，1.0.4 装机热替换 + `check`/`kick` 实测通过 | [plugins/weather-card-keepalive/README.md](plugins/weather-card-keepalive/README.md) |
| IDBOSS ID4 HUD 蓝牙歌词 | 0.1.4 | 只管手机蓝牙连接/播放的歌词上原厂 AR-HUD | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；0.1.4 修「歌词一下有一 下没有」（上车门槛 5→20 秒、清屏线 12→45 秒）；0.1.3 修「下一句慢一拍」：取词 0.5→0.2 秒、取帧 0.5→0.125 秒，车上实测推一句词到玻璃 127~129 毫秒（改前 104~295 毫秒）；整首全程听感仍待车友确认 | [plugins/hud-bt-lyric/README.md](plugins/hud-bt-lyric/README.md) |
| IDBOSS ID4 HUD CarLife歌词 | 0.1.3 | 只管 CarLife 连车机播放的歌词上原厂 AR-HUD | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；0.1.3 与蓝牙版同步提速：取帧 0.5→0.125 秒、看守升 v5.9，实测上屏 127~129 毫秒；CarLife 全程听感仍待确认 | [plugins/hud-carlife-lyric/README.md](plugins/hud-carlife-lyric/README.md) |
| IDBOSS ID4 联网体检 | 1.0.0 | 只读拍清联网栈：iptables 全表与 ANDROID_ISOLATION 链、白名单候选文件、23002/23003 监听、常用域名连通性，不改任何规则 | ID.4 CROZZ 3001/HCN1.1.153；只读诊断件，待实车跑 | [plugins/net-doctor/README.md](plugins/net-doctor/README.md) |
| IDBOSS ID4 底座更新 | 1.0.6 | 把 8091 商店换成带「↓ 更新」与更新中心的 2.3.1；默认下载源 jsDelivr 加速，失败自动切 GitHub 兜底；界面、插件都能在车上点按钮更新/回滚 | 老底座不用 U 盘、不用 SSH 就能升；1.0.6 支持 jsDelivr 302 跳转并改相对下载地址 | [plugins/selfupdate/README.md](plugins/selfupdate/README.md) |
| IDBOSS ID4 打转向自动360 | 1.0.0 | 低速（≤14 km/h）打左/右转向灯自动弹原厂 360 侧向视图，停灯延时 10s 自动关；手动关后退避不抢开、速度锁存 ≤10 km/h 重武装；纯官方 REST + 只读转向信号 | ID.4 CROZZ 3001/HCN1.1.153；左转向实车 4/4 验证通过，零 Java attach / 零改布局 / 零重启车机；右向出图角度待肉眼复核 | [plugins/turn360-blink/README.md](plugins/turn360-blink/README.md) |
| IDBOSS ID4 语音扩展包 | 0.3.0 | 39 条高频语音口令；0.3.0 改 WebSocket 实时推送防丢防慢、开启原厂 alwaysOn 连续对话免重喊唤醒词、严格整句匹配防闲聊误切 | ID.4 CROZZ 3001；实车 stream_ok=true、alwaysOn=on、自检通过、闲聊不误切；真实连续切歌待口述验收；零重启车机 | [plugins/voice-expand/README.md](plugins/voice-expand/README.md) |

**规则：**
- CarLife 全屏只留 V14 一版，仓库里其它全屏版本已全部删除；不要和任何旧全屏插件同时启用。
- 两个 HUD 歌词插件相互独立、包各自独立，**可同时启用**；0.1.2 起两者共用同一个统一看守（0.1.3 起该看守为 v5.9，装一个即可同时管蓝牙与 CarLife），插件的两份包仍分开，红绿灯倒计时已移除，不抓屏、不落截图。
- 全部插件**都不需要 ADB**；「底座更新」在 8091 商店里点装即可，不用另开 SSH；其余插件（含「打转向自动360」）走底座商店在线安装或 root SSH，「打转向自动360」无需 ADB。
- 首次装底座要 U 盘 + USB 有线键盘 + **USB 扩展器（Type-C 一转多，U 盘和键盘要同时插）**；HUD 安装/回滚必须驻车 P 挡。
- 蓝牙歌词额外需要 `/data/idboss/py311/bin/python3`（包内带 `install-py311.sh`，需另备 `py311.tar.gz`）；CarLife 歌词不需要 Python3.11。

## 从零开始（第一次装看这里）

1. [车友安装指南](docs/车友安装指南.md)：准备 U 盘 + USB 键盘 + 笔记本，装 IDBOSS ID4 底座，验收 SSH/8091/8090，回滚。
2. [IDBOSS商店安装与图标恢复操作步骤](docs/IDBOSS商店安装与图标恢复操作步骤.md)：分两种情况写清——图标消失怎么恢复、从来没装过怎么从零安装，含准备、验收、坑和回滚。
3. [已上架插件操作流程](docs/已上架插件操作流程.md)：6 个插件前置、安装、验收、停用卸载、回滚总览（每个插件细节以各自 README 为准）。
4. [插件清单](docs/插件清单.md) / [插件能不能用总表](docs/插件能不能用总表.md)：6 个保留插件的状态、固件、验证边界。
5. [packages/README.md](packages/README.md)：底座包（1.3）、6 个商店包、2 个完整源码包与校验值。
6. [发布流程与写法](docs/发布流程与写法.md)：每次更新必须写清「问题 / 解决了什么 / 本次更新了什么」，并在同一次提交里同步 IDBOSS 商店清单（`index.json`）与安装包。

最短流程：

```text
U 盘 FAT32 放 IDBOSS-ID4-1.6.18.zip 解压文件 + 自己的 id_ed25519.pub
→ 车机 P 挡通电插 U 盘/键盘，Ctrl+Alt+F1 进 root（用户 root，空密码）
→ sh /tmp/swdlusb/install
→ sh /tmp/swdlusb/addkey.sh
→ 看 U 盘根目录 安装结果.txt，重启车机
→ 连车机热点，ssh root@10.173.189.1 执行 idboss list
→ 浏览器 http://10.173.189.1:8091 → 仓库 → 同步目录 → 在线安装 → 按 README 验收后启用
→ **老车机在线升级**：同步目录里装「IDBOSS ID4 底座更新」（现 1.0.6 / 商店 2.3.1，默认 jsDelivr 主源）→ 点一次「重启」→ 刷新页面，顶栏出现「↓ 更新」；更新中心会写清「当前界面 / 最新」，插件每行都写「本次更新 …」，界面和插件都在车上点按钮更新
```

**红线：**
- **禁止 `systemctl stop/restart vw-hmi`**（本车该服务会触发整车重启）；HMI 重启用下电锁车再上电或长按中控电源键。
- **HUD 插件只允许受控重启 `arcreator.service` 单服务**；不整机重启、不碰原厂 HMI。
- 保留 SSH 或 USB 键盘退路；出问题先停插件再断电重启中控。
- 车机端歌词/抓屏/调试文件第一时间清理，日志不写歌词正文，截图只走 `/dev/shm` 用完即删。

## 整车深度分析帖子

仓库新增 `posts/` 目录，按设备、功能、采集专题分别成篇，共 29 篇，全部中文、标题统一以 `IDBOSS ID4` 开头：

- [帖子总目录](posts/README.md)
- 总览与数据索引：整车接口总览、采集数据全景与字段索引（71 路实时流、37 份静态探测、3,105 份触发快照）。
- 显示与座舱：抬头显示、中控屏、组合仪表、座舱安卓系统、显示窗口/UI 树/输入、HUD 与 360 画面采集实测。
- 行驶与辅助：驾驶辅助与导航、卫星定位、车速行程保养、全景影像与泊车、盲区与变道辅助。
- 底盘与车身：刹车、灯光与灯带、转向灯与方向盘、空调与车身舒适、电池充电与续航。
- 语音与互联：语音助手、音频系统、蓝牙总览、CarLife 手机互联、蓝牙连接与蓝牙歌词、网络/WiFi/电话连接管理。
- 数据与采集：数据接口传输与探测结果、采集工具链/事件/日志、诊断接口与避坑指南、全车部位与配件覆盖清单、低压供电与电源管理。
- 每篇都区分“已实车验证 / 已只读采到 / 服务存在 / 待验证 / 不可行”，不泄露账号、密码、车架号、车牌、里程、年份、位置、曲目等个人信息。

## 目录说明

| 路径 | 内容 |
|---|---|
| `plugins/` | 7 个保留插件目录；每个目录内 README 写清 root/SSH/ADB 前置、脚本、安装、验收、回滚、避坑 |
| `posts/` | 整车各设备/功能深度分析帖子与总目录 |
| `packages/` | `IDBOSS-ID4-1.6.18.zip` 底座、9 个商店包、`CHECKSUMS.txt`、`README.md` |
| `docs/车友安装指南.md` | 底座安装/SSH/验收/回滚 + 6 个插件总览 |
| `docs/已上架插件操作流程.md` | 6 个插件操作流程总览（链接到各插件 README） |
| `docs/插件清单.md`、`docs/插件能不能用总表.md` | 保留插件清单、验证状态 |
| `docs/实跑记录-U盘键盘笔记本SSH.md` | 底座真实上车记录 |
| `docs/持久化-自研说明.md` | 开机自启持久化原理 |
| `docs/无线CarLife.md` | 原厂无线 CarLife 使用说明 |
| `docs/index.html`、`docs/qr.html` | 仓库页面/群二维码页 |

## 底座与持久化

- IDBOSS ID4 底座是 Web 控制台（不是安卓 APK）：`http://<车机IP>:8090/` 文件管理、`http://<车机IP>:8091/` 插件商店；装完带 root SSH、开机自启守护。
- 车机根文件系统只读，持久化走 `/lge/app_rw/wlan/wlan_startup.sh` 注入 + `busybox.suid` 提权 + 原厂 sshd 22 端口，不新建 systemd 单元、不抢 22 端口；详见 [docs/持久化-自研说明.md](docs/持久化-自研说明.md)。

## 群聊

永久链接：<https://jasonchen520520.github.io/IDBOSS-ID4/qr.html>（页面内二维码每周轮换）

<img src="docs/assets/group-qr.png?v=20261228" width="200" alt="微信群二维码（当前批次）">

## English (summary)

VW ID. head-unit plugin repo for ICAS3 / MEB Gen1 (verified baseline: ID.4 CROZZ SW 3001 / HCN1.1.153 / 1560×700 / AR-HUD). 6 plugins listed: CarLife fullscreen V14.1 (the only fullscreen build, other fullscreen versions deleted), weather card keepalive 1.0.4, HUD Bluetooth lyrics 0.1.3, HUD CarLife lyrics 0.1.3 (both share one unified watcher since 0.1.2; 0.1.3 cuts the frame-pick interval from 0.5s to 0.125s, measured 127~129 ms push-to-glass), net-doctor 1.0.0, self-update 1.0.4. No ADB needed; root + SSH required; never run `systemctl stop/restart vw-hmi`. Modding your car can brick the head unit and may void the warranty; use at your own risk.