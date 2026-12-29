# IDBOSS ID4 音频系统与媒体播放全解析

## 一句话结论

座舱音频由主机 **49253 端口的音频管理服务**统一调度，不是安卓自己管：有 42 个音量项、音源、输出端、连接、音效参数、音效预设和焦点控制。当前前台连接是 CarLife 媒体通道 `ENT_AMP_CARLIFE_MEDIA`。媒体播放则由手机互联播放项和安卓 `AndroidControl` 两套状态共同描述。**音频服务能读能控，但电话、导航、警告、诊断音量都有锁定和上下限，不能乱改。**

## 一、音频管理服务结构

| 资源 | 作用 |
|---|---|
| `globals` | 全局焦点、当前娱乐连接、前景连接、设置焦点 |
| `sources` | 所有音源 |
| `sinks` | 所有输出端，如娱乐、导航、电话、系统提示 |
| `routes` | 音源到输出端的路由 |
| `ports` | 音频端口 |
| `connections` | 音源、音效、输出端的连接关系 |
| `controls` | 音频控制对象 |
| `volumesettings` | 42 个音量项，含当前值、上下限、增益、热限制、锁定 |
| `soundsettings` | 各音效场景配置 |
| `soundpresets` | 音效预设 |
| `soundparameters` | 音效参数 |

端口 `49252` 是旧接口，访问 `/audiomanagement/` 返回 404；当前有效的是 `49253`。

## 二、42 个音量项分组

| 分组 | 代表音量项 | 说明 |
|---|---|---|
| 娱乐 | `VolumeEntertainment`、`VolumeEntertainmentLimit`、`VolumeEntertainmentMaxOnvol`、`VolumeEntertainmentMinOnvol` | 媒体音量，带最大/最小开机音量 |
| 导航 | `VolumeNavigation`、`VolumeNavigationMenu`、`VolumeNavigationMax`、`VolumeNavigationMin`、`VolumeNavigationMaxOnvol`、`VolumeNavigationMinOnvol` | 导航播报和菜单 |
| 电话 | `VolumePhone`、`VolumePhoneECall`、`VolumePhoneMax`、`VolumePhoneMin`、`VolumePhoneMaxOnvol`、`VolumePhoneMinOnvol` | 普通电话和紧急呼叫 |
| 语音 | `VolumeSDS`、`VolumeSDSMenu`、`VolumeSDSMax`、`VolumeSDSMin`、`VolumeSDSMaxOnvol`、`VolumeSDSMinOnvol` | 语音助手和语音菜单 |
| 系统 | `VolumeSystem`、`VolumeSystemMax`、`VolumeSystemMin`、`VolumeICC` | 系统提示和仪表提示 |
| 路况 | `VolumeTA`、`VolumeTAMenu`、`VolumeTAMax`、`VolumeTAMin`、`VolumeTAMaxOnvol`、`VolumeTAMinOnvol` | 交通广播/路况 |
| 其他 | `VolumeRingtone`、`VolumeExitWarning`、`VolumeLeavingSound`、`VolumeDiagnostic`、`VolumeMax`、`VolumeMin` | 铃声、离车提示、诊断等 |

其中很多项是 `locked=true`，比如诊断、娱乐最大值、娱乐限值、部分系统和电话项。**锁定的音量不是给第三方调的**，只读展示即可。

## 三、当前连接与焦点

### 1. 全局焦点

`globals` 里有：

- `entertainmentConnection`：当前娱乐连接；
- `foregroundConnection`：当前前台连接；
- `settingFocus`：当前设置焦点；
- `usesFactorySettings`：是否使用出厂设置。

本次前台和娱乐连接都指向 `ENT_AMP_CARLIFE_MEDIA`，说明当时 CarLife 媒体占着主娱乐通道。

### 2. 连接对象

每条连接包含：

- `name`：连接名；
- `source`：音源；
- `sink`：输出端；
- `soundsetting`：音效设置；
- `volumesetting`：对应音量项；
- `status`：运行/停止；
- `stopOn`：停止条件。

能看到 CarLife 媒体、Android Auto 公告、导航、电话、语音等不同连接。连接名里的 `ENT_AMP_`、`ANN_AMP_` 前缀表示娱乐放大器和公告放大器。

## 四、手机互联与安卓媒体状态

### 1. 手机互联播放项

`PB`、`PBITEM`、`SESS` 里有：

- 曲名 `title`；
- 歌手 `artist`；
- 专辑 `album`；
- 封面地址 `cover`，指向音频服务 CDN；
- 当前播放位置 `currentPlayPosition`；
- 总时长 `duration`；
- 流派 `genre`；
- 播放状态 `playing`/`paused`。

这些字段里的真实曲名、歌手、封面属于用户隐私，**公开文档不能写具体值**。

### 2. AndroidControl 媒体对象

`ACINFO`、`ACPROG`、`ACAPP`、`ACSTATE`、`ACLIST` 里有：

- `playingItem`：当前播放项；
- `playlist`：播放列表；
- `lyricInfo`：歌词信息字段；
- 上一首、下一首、播放/暂停、收藏、下载、列表、循环模式等按钮状态；
- 当前进度、总时长、缓冲区时间；
- 当前运行应用、安卓状态、日夜模式、页面可见性。

`ACINFO` 虽然前缀是 AC，但它不是空调，是安卓控制/娱乐信息对象。不要把它归到空调数据里。

## 五、能做什么，不能做什么

| 方向 | 可行性 | 说明 |
|---|---|---|
| 读取当前媒体曲目、进度、播放状态 | **高** | 已实测；只本地用，不写日志 |
| 读取 42 个音量项 | **高** | 只读展示没问题 |
| 调节娱乐音量 | **中** | 走非锁定项，但不要绕过最大值 |
| 读取音频焦点和当前通道 | **高** | 能判断 CarLife/蓝牙/原生谁在播 |
| 读取 `lyricInfo` 做歌词同步 | **中，待验证** | 字段在，但有没有逐行时间要实测 |
| 改导航/电话/诊断/系统音量 | **不建议** | 有锁定和安全上下限 |
| 改音效预设/声场 | **不建议** | 影响原厂提示音和电话清晰度 |
| 接管音频焦点 | **禁止/高风险** | 会打断导航、电话、紧急呼叫 |

## 六、可行性与落地路线

### 先做的

1. **只读媒体状态**：优先读 `SESS`、`PB`、`PBITEM`、`ACINFO`；
2. **播放状态卡片**：显示歌名/进度只在本地，日志只记“播放/暂停/曲目变化”；
3. **音频焦点监测**：只读 `foregroundConnection`，别抢焦点；
4. **音量只读展示**：做诊断页可以列出 42 项，但标出锁定项；
5. **歌词链路单独验**：`lyricInfo` 有字段不等于有逐行时间，蓝牙歌词和 CarLife 歌词要分开测。

### 不能越过的线

- 不改 `VolumePhoneECall`、`VolumeDiagnostic`、`VolumeSystemMin` 等安全项；
- 不把 CarLife 音量提到超过上限；
- 不抢占 `foregroundConnection`；
- 不在停车/行车切换时反复重建音频连接；
- 不保存曲名、歌手、专辑、封面等个人信息。

## 七、避坑清单

1. **不要把 49252 当有效端口**：旧端口 404，当前用 49253。
2. **不要把 `ACINFO` 当空调**：它是安卓娱乐信息对象。
3. **不要把 42 个音量项全当可调**：很多 `locked=true`。
4. **不要把 `VolumeMax`/`VolumeMin` 当用户音量**：这是全局边界。
5. **不要用音量键直接改音频服务**：原厂音量策略会管最大值和开机音量。
6. **不要把 CarLife 的 `PB` 当蓝牙播放**：当前会话是 CarLife。
7. **不要把 `lyricInfo` 当完整歌词**：可能只有字段或当前行，逐行时间要实测。
8. **不要在音频服务里频繁轮询全部连接**：42 个音量项加连接列表，按事件或低频读。

## 八、还缺什么

- `ACINFO.lyricInfo` 实际内容格式和更新频率；
- 蓝牙 A2DP/AVRCP 的独立播放项字段；
- 电话、导航、警告音在真实触发时的音量变化；
- 音源切换时的焦点切换时序；
- CarLife 全屏时音频通道是否变化；
- 锁车/休眠后音频服务恢复状态。

---

## 搜索关键词

**相关搜索词**：音频系统、媒体播放、车载音乐、音响、音量控制、音源切换、电台、USB 音乐、功放、音效、音频焦点、蓝牙音频、ID.4 CROZZ、ID.4 X、ID4、一汽-大众 ID.4、上汽大众 ID.4、大众 ID4、MEB 平台、ICAS3、MIB3、SW3001、HCN1.1.153、原厂车机、车机接口、车机数据、车机调试、车机 root、车机 SSH、车机 ADB、隐藏功能、IDBOSS、IDBOSS ID4、1560×700、大众车友、刷隐藏

**标签**：#ID4CROZZ #大众ID4 #IDBOSS #车机接口 #音频系统 #媒体播放 #车载音乐 #音响 #音量控制 #音源切换 #电台 #USB音乐 #功放 #音效 #音频焦点 #蓝牙音频 #ID4X #ID4 #一汽大众ID4
