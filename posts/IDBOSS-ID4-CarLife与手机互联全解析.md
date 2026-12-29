# IDBOSS ID4 CarLife 与手机互联全解析

## 一句话结论

手机互联不是单独一个 App，而是主机里一整套 `smartlink` 进程：**`carlife`、`carplay`、`dcmanager`、`spi-service`、`mirrorlink`、`mdnsd`、`iAP2d`**，由 49533 的 `smartphoneintegration` 和 `simplenavigation` 对外提供会话、播放项、按键、导航和通话状态。本次实际连的是 **百度 CarLife**，会话名 `Session-baiducarlife`，屏幕归属手机，播放状态 `playing`。

## 一、CarLife 在车机里的组成

| 组件 | 文件/进程 | 作用 |
|---|---|---|
| 手机互联主程序 | `/lge/app_rw/smartlink/carlife/carlife` | 百度 CarLife 协议和音视频 |
| 连接管理 | `/lge/app_rw/smartlink/dcmanager/sdcm` | 设备发现、连接状态 |
| SPI 服务 | `/lge/app_rw/smartlink/spi_service/spi-service` | 对外 49533 服务 |
| CarPlay | `/lge/app_rw/smartlink/carplay/carplay` | 苹果 CarPlay |
| CarPlay 辅助 | `iAP2d`、`mdnsd` | 苹果设备识别和发现 |
| MirrorLink | `/lge/app_rw/smartlink/mirrorlink/mirrorlink` | 旧手机投屏协议 |
| 蓝牙 | `/lge/app_rw/bt/infi/btapp` | 蓝牙电话和音频，独立于 CarLife |
| USB 事件 | `usbapp`、`spi-service` | USB 插入/拔出和通道建立 |

本次进程表里这些进程都在运行，说明 CarLife、CarPlay、MirrorLink 是并存的，只是当前会话落在 CarLife。

## 二、端口和通道

| 端口 | 进程 | 作用 |
|---:|---|---|
| 49533 | `spi-service` | 手机互联、简化导航、播放项、按键 |
| 7000 | `carplay` | CarPlay 监听 |
| 13337 | `btapp` | 蓝牙应用 |
| 5555 | `socat` | 转发安卓客机 ADB |
| 49530 | 电话/通讯录服务 | 电话、通话栈、蓝牙语音识别 |

`appconnect` 是中控屏的投屏渲染面，属于显示管理的一部分；CarLife 画面通过它投到中控屏。

## 三、当前 CarLife 会话读到了什么

### 1. 会话状态

| 字段 | 含义 | 本次状态 |
|---|---|---|
| `generalInformation` | 连接技术 | `baiduCarlife` |
| `name` | 会话名 | `Session-baiducarlife` |
| `deviceTrusted` | 设备是否可信 | 是 |
| `deviceLocked` | 手机是否锁屏 | 否 |
| `deviceBatteryLevelLow` | 手机是否低电 | 否 |
| `screenOwner` | 屏幕归属 | 手机 |
| `playbackState` | 播放状态 | `playing` |
| `playbackMode` | 播放模式 | 随机/循环关闭状态 |
| `availableResolutions` | 可用分辨率 | `availresCL` |
| `currentResolution` | 当前分辨率 | `availresCL` |
| `smartphoneRouteGuidanceActive` | 手机导航是否激活 | 否 |
| `currentContentIsUncertified` | 内容是否未认证 | 否 |
| `mediaAudioStartRequest` | 媒体音频启动请求 | `none` |

### 2. 媒体播放项

`playbackItems` 和 `PB`/`PBITEM` 里有：

- 当前曲名、歌手、专辑；
- 封面地址，指向主机音频服务的 CDN；
- 当前播放位置、总时长；
- 流派；
- 播放项唯一标识。

真实曲名和歌手属于用户隐私，不能写进公开帖子。

### 3. 按键事件

`keyEvents` 里有 7 个按键：

- `media` 媒体；
- `navigation` 导航；
- `play` 播放；
- `playPause` 播放/暂停；
- `search` 搜索；
- `skipNext` 下一首；
- `skipPrevious` 上一首。

这些按键状态都是 `released`，说明当前没有按下，但接口存在。

### 4. 语音

语音激活控制器里能看到 `baiducarlife` 和 `baiducarlifeState`，说明 CarLife 语音是独立助手；它会和原生语音、蓝牙语音切换麦克风。

### 5. 导航

49533 的 `/simplenavigation/` 有：

- `destinations` 目的地；
- `drivingContexts` 驾驶上下文；
- `maneuvers` 引导动作。

CarLife 导航走这套简化导航，不走原厂 1337 导航。

## 四、显示与全屏

- 中控屏是 1560×700，`appconnect` 是投屏渲染面；
- 原厂 CarLife 画面不是全屏，左侧 195 像素导航栏仍存在；
- 之前已经做过 CarLife 全屏 V14 插件：只在 CarLife 显示时把画布固定为 1366×700，保持 1560×700 原厂分辨率和原厂界面不动；
- 全屏插件不能停用原厂 HMI，也不能拉高原厂分辨率；
- 退出 CarLife 后要恢复原厂布局和侧栏。

## 五、能做什么，不能做什么

| 方向 | 可行性 | 说明 |
|---|---|---|
| 判断 CarLife 是否连接 | **高** | 读会话对象 |
| 读当前曲目/进度/播放状态 | **高** | 本地用，不写日志 |
| 做 CarLife 歌词到 HUD | **已打通底层** | 蓝牙歌词和 CarLife 歌词已拆成两个独立插件 |
| 做 CarLife 简化导航提示 | **中** | 读 `simplenavigation`，不能改原厂导航 |
| 做 CarLife 全屏 | **已做 V14** | 只改 CarLife 画布，不动原厂界面 |
| 读取 CarLife 原始视频流 | **不可行** | 只有投屏合成画面 |
| 停用 `carlife` 或 `sdcm` 来修连接 | **禁止** | 会打断手机互联和语音 |
| 改 CarLife 分辨率/方向 | **高风险** | 容易退出后原厂界面错位 |

## 六、可行性与落地路线

### 先做的

1. **只读会话**：订阅 `SESS`，判断连接类型、屏幕归属、播放状态；
2. **歌词链路分开**：CarLife 歌词和蓝牙歌词各自独立插件，互不覆盖；
3. **全屏退出恢复**：每次退出 CarLife 都检查原厂布局、侧栏、分辨率是否恢复；
4. **手机断开兜底**：连接断开后清掉 CarLife 歌词和 HUD 残留，不把旧曲目留在 HUD；
5. **导航提示只读**：只读 `simplenavigation` 的引导动作和距离，不接管原厂导航。

### 不能越过的线

- 不改原厂分辨率；
- 不停用原厂 HMI、`sdcm`、`spi-service`；
- 不把 CarLife 画面当行车记录仪；
- 不把手机联系人、曲目、账号写入仓库。

## 七、避坑清单

1. **不要把 CarLife 和 CarPlay 混在一起**：两套进程、两套端口，当前会话是 CarLife。
2. **不要把 `screenOwner=phone` 当屏幕全屏**：屏幕归属手机只是协议状态。
3. **不要把 `PB` 当蓝牙播放**：本次 PB 属于 CarLife 会话。
4. **不要改 CarLife 分辨率**：全屏插件只固定画布 1366×700，不动原厂分辨率。
5. **不要停 `carlife` 进程**：退出全屏和恢复原厂界面会受影响。
6. **不要忽略退出恢复**：全屏退出后要把侧栏、原厂界面、图标恢复。
7. **不要在 CarLife 断开后留歌词**：必须清屏，避免旧歌词卡在 HUD。
8. **不要把 CarLife 画面截图外发**：截图含手机内容和位置。

## 八、还缺什么

- CarLife 无线连接的完整时序；
- CarLife 歌曲切换、暂停、断开时的歌词同步延迟；
- CarLife 全屏 V14 在多次进出后的稳定性；
- 手机锁屏、低电、来电时的会话变化；
- CarPlay 实际连接后的会话和显示状态；
- 连接失败时的自动重连和回退。

---

## 搜索关键词

**相关搜索词**：百度 CarLife、CarLife 全屏、CarLife 全屏 V14、CarLife 1558×696、CarLife 投屏、CarLife 连接、CarLife 无线、CarLife 有线、CarLife 连接失败、CarLife 卡顿、手机互联、手机投屏车机、CarPlay、MirrorLink、smartlink、sdcm、spi-service、49533、App-Connect、投屏全屏、车机投屏、ID.4 CROZZ、ID.4 X、ID4、一汽-大众 ID.4、上汽大众 ID.4、大众 ID4、MEB 平台、ICAS3、MIB3、SW3001、HCN1.1.153、原厂车机、车机接口、车机数据、车机调试、车机 root、车机 SSH、车机 ADB、隐藏功能、IDBOSS、IDBOSS ID4、1560×700、大众车友、刷隐藏

**标签**：#ID4CROZZ #大众ID4 #IDBOSS #车机接口 #百度CarLife #CarLife全屏 #CarLife全屏V14 #CarLife1558x696 #CarLife投屏 #CarLife连接 #CarLife无线 #CarLife有线 #CarLife连接失败 #CarLife卡顿 #手机互联 #手机投屏车机 #CarPlay #MirrorLink #smartlink #sdcm
