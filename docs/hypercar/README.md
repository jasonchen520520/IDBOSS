# HyperCar：安卓手机走无线 CarPlay 通道投车机（视频同款，OPPO / 真我 Car+ 实操）

> HyperCar 是一个安卓手机端 App（开源，Kotlin + Rust），让安卓手机通过**无线 Apple CarPlay（iAP2）通道**把画面投到支持无线 CarPlay 的车机上。它不是车机插件，装在**手机**上。
>
> 本页整理自原作者仓库文档 + 抖音 @James Tom《OPPO 手机完美连接 Carplay》视频实操，截图全部来自该视频。最新 APK（0.1.0.714）和全部旧版在 [`packages/hypercar/`](../../packages/hypercar/README.md)。

## 先说清楚：本车能不能用

| 前提 | 说明 |
|---|---|
| 通道 | 无线 Apple CarPlay（iAP2），**车机本身必须支持无线 CarPlay**，HyperCar 只是手机端把手机画面塞进这个通道 |
| 本车 Gen1 / 3001 | 原厂**没有 CarPlay 协议栈**（见 [无线 CarLife 连接](../无线CarLife.md)），HyperCar 的大众档案（VW4131/VW4211，参考 ID.7、帕萨特 2025）**不代表本车已验证** |
| 结论 | 本车 3001 **未实车验证，别抱必成预期**；以下步骤是照视频和上游文档记录，供同车车友试连和参考 |

> 一句话：这是给「车机本来就支持无线 CarPlay」的安卓手机用的；我们这台车属于要先试、试不通正常的情况。

## 支持哪些安卓手机（0.1.0.714）

**硬条件：Android 12 及以上、arm64-v8a 手机；车机本身支持无线 Apple CarPlay。** 所有手机共用一个 APK，不按机型分包；不支持 Android 11 及以下、32 位或 x86 手机、iPhone。

| 手机品牌 / 系统 | 画面来源选什么 | 手机必须有什么 |
|---|---|---|
| **OPPO / 一加 / 真我**（ColorOS / realme UI，带 Car+ 车联） | **Car+** | 系统自带并启用 Car+ 车联；基础投屏不用 Shizuku，视频同款路线 |
| **小米 / Redmi**（带 CarWith） | **CarWith** | 系统 CarWith 已启用，并安装 CarLife+ 插件（设置 → 更多连接 → CarWith → CarLife 连接） |
| **vivo / iQOO**（Jovi InCar） | **系统 CarLife+** | Jovi 智能车载里选百度 CarLife+ Wi-Fi Direct；HyperCar 有 Jovi 专用打开入口 |
| **荣耀**（荣耀车联） | **系统 CarLife+** | 荣耀车联 → 连接车辆 → 我的车支持 CarLife → 无线 WLAN 连接 |
| **三星**（系统 CarLife+） | **系统 CarLife+** | 系统自带可用的 CarLife+ 无线连接入口 |
| **其他 Android 12+ / arm64 手机** | **系统 CarLife+** | 系统必须自带可用的无线 CarLife+；系统没有就用不了，HyperCar 自身不带这个引擎 |

> 自绘车机 UI、浏览器投屏、从车联应用提取仪表地图需要 Shizuku；Car+ / CarWith / 系统 CarLife+ 基础投屏不需要 Shizuku。实际能否跑通仍取决于手机 ROM 和车机，尤其本车 3001 未实车验证。

## 它能干嘛

- 把手机导航 / 音乐画面投上车机，走无线 CarPlay 通道，不用插线、不用盒子；
- 三种画面来源：**自绘车机 UI**（要 Shizuku）、**小米 CarWith**、**OPPO / 真我 Car+**（基础投屏不用 Shizuku）、**系统 CarLife+**；
- 音乐卡片、切歌、音量控制；支持高德/百度/Google 地图；部分车机出仪表地图、HUD 文字转向提示；
- 0.1.0.691 起加入**应用内更新安装**和**歌词、红绿灯**功能（见文末「歌词与红绿灯说明」）。

## 手机要求

- Android 12 及以上、arm64-v8a；
- 蓝牙、Wi-Fi 保持开启；停车时完成配对，分别确认画面、触摸、声音；
- OPPO / 真我手机走 **Car+** 通道，基础投屏**不需要 Shizuku**。

## 安装

1. **直接下载本仓最新包**：[`HyperCar-0.1.0.714-release.apk`](../../packages/hypercar/HyperCar-0.1.0.714-release.apk)（14.81 MB，SHA-256 `a3bd9bedc30783b9fb43379e91a34590011420cb82f51820ab5a8385dc853a34`）；手机下载直链：<https://raw.githubusercontent.com/jasonchen520520/IDBOSS/main/packages/hypercar/HyperCar-0.1.0.714-release.apk>；全部版本和校验见 [`packages/hypercar/`](../../packages/hypercar/README.md)；
2. 推荐最新版 **0.1.0.714**（2026-12-22 上游发布：新增高德车机版导航与车机定位，完善宝马仪表复用、切歌和入网恢复）；0.1.0.691 起带歌词+红绿灯功能；
3. 也可以去原作者 Releases 取最新：<https://github.com/fw867/hypercar/releases>；
4. 所有版本同一个 APK，不按机型分包，OPPO / 真我 / 小米 / vivo / 荣耀 / 三星等符合上表条件的手机直接装；
5. 装完先别开自启，连通过再开。

## 视频实操七步（OPPO / 真我走 Car+）

> 来源：抖音 @James Tom《OPPO手机完美连接Carplay》。按视频顺序，每步配截图。

### 1. 进 HyperCar 设置主页

装好打开，底部「设置」。主页六项：我的车机、画面与声音、自定义投屏应用、主题与外观、权限与后台、高级设置。

![HyperCar 设置主页六项](assets/01-settings-home.jpg)

### 2. 画面来源选 Car+

「画面与声音 → 画面来源」三选一：自绘界面 / **Car+** / CarLife+。OPPO、真我选 **Car+**（视频里作者用的就是它，基础投屏不用 Shizuku）。

![画面来源选 Car+](assets/02-source-carplus.jpg)

### 3. 高级设置：填本机蓝牙 MAC，清旧配对身份

「高级设置 → 设备身份」里**填本机蓝牙 MAC 地址**（填错连不上），再点「清除全部配对身份」，把旧的配对记录清掉。

![高级设置-蓝牙MAC填写+清除配对身份](assets/03-advanced-mac.jpg)

### 4. 权限与后台：权限全给、自启动，勾选走 Car+ 通道

「权限与后台」里：必需权限已授、自启动、电池优化白名单、悬浮窗、音乐卡片通知使用权、车机通话通知收藏全部给到位。**勾选走 Car+ 通道，不需要 Shizuku**（Shizuku 那一段保持未启动即可）。

![权限与后台：全给，走Car+不需Shizuku](assets/04-permissions.jpg)

> 自启动要到手机系统设置里搜「自启动」，把 HyperCar 勾上，别让系统杀后台。

### 5. 手机系统设置搜「设备快连」

回到手机系统设置，搜索框输入「设备快连」。

![系统设置搜索设备快连](assets/05-search-quickconnect.jpg)

### 6. 在「增强服务 / 互联服务」里关掉「设备快连」开关

点进「增强服务 → 互联服务 → 设备快连」，**把这个开关关掉**。它会占用通道导致连不上（视频评论区车友提供的关键招，作者称「你真的是教父」）。

![互联服务里关闭设备快连](assets/06-quickconnect-off.jpg)

### 7. 应用管理里清掉 Car+ 和 CarLife+ 组件的旧数据

系统设置 → 应用管理 → 右上角三点 → 显示系统应用，分别找到：

- **Car+ 车联**（视频里 v17.331.9695f27_20260124，约 215MB）；
- **智能车载百度 CarLife+ 组件**（视频里 v8.9.1/8.9.7，约 200MB）；

各点「清除数据」+「清除缓存」，把旧配对和缓存重置干净。

![应用管理入口](assets/07-app-management.jpg)

![Car+车联 清除数据/缓存](assets/08-carp-clear.jpg)

![CarLife+组件 清除数据/缓存](assets/09-carlife-clear.jpg)

## 车机端连接

1. 先在 HyperCar 点「启动连接」（或确认「上车自动连接」已开）；
2. 车机进「连接新的设备」列表；

![车机连接新设备](assets/10-headunit-newdevice.jpg)

3. 列表里显示的可能是**旧配对名**（视频里显示 HUAWEI MATE80，实际还是这台 OPPO / 真我，别被名字骗）；

![列表显示旧设备名，别被骗](assets/11-device-name.jpg)

4. 点进设备详情，勾选 **Apple CarPlay**（电话、蓝牙音频也可勾）；

![设备详情勾选Apple CarPlay](assets/12-carplay-entry.jpg)

5. 手机端连接阶段会出绿/红指示灯和参数列表，绿勾即连上；

![手机端连接阶段绿勾](assets/13-connected.jpg)

6. 成功后车机出 CarPlay 地图界面，分别确认画面、触摸、声音。

![车机全屏地图出来](assets/14-map-on-screen.jpg)

> 上游标准首连流程：旧配对要**手机蓝牙设置和车机移动设备列表两边都删**；车机找不到手机时，首页点「允许蓝牙可发现 30 秒」，或把手机停在系统蓝牙设置页让车机搜；解锁车辆前开「上车自动连接」，下次自动连。

## 连不上排查

- 手机没开蓝牙 / Wi-Fi，或网络不在同一通道；
- 「设备快连」开关没关，占着通道（本视频最关键一步）；
- Car+ / CarLife+ 组件旧数据没清；
- 设备身份蓝牙 MAC 填错；
- HyperCar 后台被系统杀（自启动、电池优化白名单没给）；
- 车机档案选成了不匹配的车型；
- 诊断页导出 TXT 日志给原作者看（提 issue 要附完整脱敏日志）。

## 歌词与红绿灯说明（别搞错预期）

- **歌词**：只在自绘 UI 的音乐卡上显示（点封面在「歌曲信息 / 歌词」间切换，当前句居中放大、前后各两句），支持 QQ 音乐 / 网易云 / 酷狗 / 酷我 / 汽水；**不改写 iAP2 曲名，不投 HUD，也不写日志**；
- **红绿灯倒计时**：取高德 Link type12 灯色+剩余秒数、type13 撤销，前方 120m 内最近路口，格式「左转 新城路 · 红灯23秒」追加进 0x5202 描述；**车机是否显示该字段需实车确认**。

## 版本镜像与校验

8 个版本 APK 的文件、大小、SHA-256、更新要点见 [`packages/hypercar/README.md`](../../packages/hypercar/README.md)。能上网请优先从原作者 Releases 下载最新版，本仓版本可能落后，版权归原作者。

## 上游

- 原仓库：<https://github.com/fw867/hypercar>
- Releases：<https://github.com/fw867/hypercar/releases>
- Wiki 使用指南：<https://github.com/fw867/hypercar/wiki>
- 视频来源：抖音 @James Tom《OPPO手机完美连接Carplay》
