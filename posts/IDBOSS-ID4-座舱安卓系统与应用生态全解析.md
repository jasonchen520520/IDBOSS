# IDBOSS ID4 座舱安卓系统与应用生态全解析

## 一句话结论

座舱里有一套完整的安卓客机系统：**安卓 9、API 28、arm64-v8a、58 个包、160 个系统服务、180 项设置**。它不是简单投屏盒，里面有车机桌面、应用商店、语音、音乐、视频、输入法、设置和车辆服务桥。能装第三方应用，但系统是 `user` 构建、`ro.debuggable=0`，不能把它当成随意改系统分区的开发机。

## 一、系统底座

| 项目 | 值 | 说明 |
|---|---|---|
| 系统版本 | Android 9 | API 28 |
| 架构 | arm64-v8a | 64 位 |
| 设备模型 | Full Android on SADKHR80 | 三星车载平台 |
| 硬件 | exynosauto9 | 车载芯片平台 |
| 构建类型 | user / test-keys | 不是工程调试版 |
| 可调试 | `ro.debuggable=0` | 不能直接改系统分区 |
| ADB | `init.svc.adbd=running` | 安卓侧 ADB 是开的 |
| 语言/时区 | 中文、本地时区 | 和车机本地化一致 |
| 安装未知来源 | `install_non_market_apps=1` | 允许侧载安装 |

## 二、应用清单：58 个包

### 1. 第三方安装的应用（3 个）

| 包名 | 类型 |
|---|---|
| `com.qiyi.video.iv` | 爱奇艺车载版 |
| `com.tencent.qqlive.audiobox` | 腾讯视频车载版 |
| `com.tencent.qqmusiccar` | QQ 音乐车载版 |

这三个包放在 `/data/app`，说明是后装或应用商店安装的，不是系统只读分区。

### 2. 车机/主机厂应用

- `com.android.car.carlauncher`：安卓车机桌面；
- `com.fawvw.cns30.appstore`：应用商店；
- `com.fawvw.cns30.smarthome`：车家互联/智能家居；
- `com.svw.vehicle.online.qmusic`：在线音乐；
- `com.jpcc.vw.*`：日历、经销商维保、在线电台、支付、个人中心、用户手册、网页容器；
- `com.archermind.weatheronline`：在线天气；
- `cn.kuwo.kwmusiccar`：酷我音乐车机版；
- `com.iflytek.autofly.autospark`、`com.iflytek.cutefly.speechclient.hmi`：科大讯飞语音和车载语音客户端；
- `com.hanvon.inputmethod.callaime`：汉王输入法；
- `com.neusoft.rsiservice`、`com.ts.rsiservices`、`com.neu.commonserver`：座舱服务桥和通用服务；
- `com.lge.media.screenshotservice`：截图服务；
- `com.lge.appmanager`：应用管理；
- `com.neusoft.oru`、`com.neu.logandroid`：升级和日志。

### 3. 安卓系统自带

包括 `systemui`、`settings`、`providers.contacts`、`providers.media`、`packageinstaller`、`inputmethod.latin`、`webview`、`bluetooth` 相关系统服务等。

**没有看到 Google 服务框架和 Google Play**，所以不要假设可以依赖谷歌服务。

## 三、权限和系统服务

| 项目 | 数量 | 说明 |
|---|---:|---|
| 包列表 | 58 条 | 含 55 个系统/内置包和 3 个 `/data/app` 包 |
| 包权限转储 | 50 个包记录 | 记录了 userId、版本、flag、权限组 |
| 系统服务 | 160 个 | 包括车机、显示、音频、输入、电话、网络、电源等 |
| 设置项 | 180 项 | 包括安装未知来源、亮度、字体、自动时间、WiFi/蓝牙开关等 |
| 运行时权限 | 有分发包 | 具体权限需要按包核对，不能只看包名 |

设置里能明确看到：

- `install_non_market_apps=1`：允许安装未知来源应用；
- `wifi_on=0`、`bluetooth_on=0`：安卓客机的 WiFi 和蓝牙默认关闭；
- `screen_brightness=102`、`font_scale=1.0`；
- `auto_time=1`、`auto_time_zone=1`，使用本地时间；
- `device_provisioned=1`、`user_setup_complete=1`，系统已经完成初始化。

## 四、安卓和车机是什么关系

| 关系 | 说明 |
|---|---|
| 安卓是客机 | 跑在座舱 Linux/QNX 主系统之上，通过显示面投到中控屏 |
| 车机主系统负责整车 | 灯光、空调、车窗、泊车、充电、HUD 等不在安卓里，走主机 RSI 服务 |
| 安卓负责应用 | 桌面、应用商店、音乐/视频、语音客户端、设置、部分在线服务 |
| 应用可见区域 | 安卓报告真实屏幕 1560×700，应用区域 1560×588，左侧有 195 像素导航栏 |
| 输入归属 | 安卓输入转储里只看到虚拟输入设备，实际触控在主机输入服务上处理 |

## 五、能做什么，不能做什么

| 方向 | 可行性 | 说明 |
|---|---|---|
| 安装第三方 APK | **中，有证据待实测** | 未知来源已允许，`/data/app` 已有 3 个第三方包；但要看签名、权限和车机策略 |
| 做自己的车机应用/桌面 | **中** | 有车机桌面和启动器，但要遵守显示区域和输入限制 |
| 调用车辆数据 | **中** | 可通过 `rsiservice` 等服务桥，但要按主机接口权限走 |
| 替换原厂桌面 | **高风险** | 原厂桌面、导航、设置不能被停用；做自己的入口可以，别删原厂 |
| 改系统分区/删除系统应用 | **禁止** | `ro.debuggable=0`，不是工程版；删了可能起不来 |
| 依赖 Google 服务 | **不可行** | 没看到 GMS/Play |
| 把安卓蓝牙当整车蓝牙 | **不可行** | 安卓蓝牙默认关闭，整车蓝牙在主机 `btapp` |
| 用安卓 WiFi 当车机联网 | **不可行** | 安卓 WiFi 默认关闭，车机联网在主机侧 |

## 六、可行性与落地路线

### 先做的

1. **只读盘点应用和权限**：先确认目标 APK 的签名、权限、targetSdk 和车机策略；
2. **做独立应用入口**：不替换原厂桌面，只在应用抽屉或桌面卡片里加入口；
3. **用主机服务桥读车辆数据**：车辆状态不要从安卓系统属性里猜，走 `rsiservice`、`com.ts.rsiservices`；
4. **遵守显示区域**：应用界面按 1560×700 设计，但要避开左侧 195 像素导航栏和底部区域；
5. **准备回滚**：安装前记录包列表，安装后可卸载，不覆盖系统包。

### 不建议做的

- 不要停用或卸载 `com.android.car.carlauncher`、`com.android.car.settings`、`com.lge.appmanager`；
- 不要改 `ro.debuggable`、`ro.build.type` 等启动属性；
- 不要把第三方音乐/视频应用设为默认占用全部音频通道；
- 不要在安卓里尝试直接读整车 CAN 或安全件。

## 七、避坑清单

1. **不要把安卓客机当整车主机**：整车服务在主机，安卓只是应用层。
2. **不要看安卓电池电量当动力电池电量**：安卓电池是客机虚拟电池，动力电池在主机 `BAT`。
3. **不要把安卓蓝牙关闭当蓝牙故障**：整车蓝牙由主机 `btapp` 负责。
4. **不要忽略 195 像素左侧栏**：应用窗口从 195 像素开始，满屏布局会被挡住。
5. **不要随意删系统应用**：系统是 `user` 构建，没有调试版兜底。
6. **不要给第三方应用过度授权**：联系人、定位、麦克风、存储要按需给。
7. **不要在车机上留调试 APK 和日志**：测试完立即卸装、清数据。
8. **不要用 `adb root` 当必然可用**：`ro.debuggable=0`，普通 adb 是 shell 权限，不能假设能 root。

## 八、还缺什么

- 第三方 APK 实际安装、启动、权限弹窗和卸载的实测；
- 应用商店的安装来源限制和签名校验；
- `rsiservice` 暴露给安卓应用的权限边界；
- 安卓客机的内存、存储和长时间运行占用；
- 原厂桌面和第三方桌面并存的切换方案。

---

## 搜索关键词

**相关搜索词**：车机安卓、车机 APK、第三方应用安装、车机应用市场、安卓虚拟机、车机桌面、中控桌面、应用生态、车机软件安装、ADB 安装应用、车机越狱、车机破解、ID.4 CROZZ、ID.4 X、ID4、一汽-大众 ID.4、上汽大众 ID.4、大众 ID4、MEB 平台、ICAS3、MIB3、SW3001、HCN1.1.153、原厂车机、车机接口、车机数据、车机调试、车机 root、车机 SSH、车机 ADB、隐藏功能、IDBOSS、IDBOSS ID4、1560×700、大众车友、刷隐藏

**标签**：#ID4CROZZ #大众ID4 #IDBOSS #车机接口 #车机安卓 #车机APK #第三方应用安装 #车机应用市场 #安卓虚拟机 #车机桌面 #中控桌面 #应用生态 #车机软件安装 #ADB安装应用 #车机越狱 #车机破解 #ID4X #ID4 #一汽大众ID4
