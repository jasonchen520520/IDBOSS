# IDBOSS ID4 语音扩展包（0.3.5）

> 适用：一汽-大众 ID.4 CROZZ / 车机软件 3001 / 原厂语音。只补原厂语音没做或执行不了的句子，不改原厂语音、TTS、固件和原厂文件。
> 状态：**2026-12-31 已在 ID.4 CROZZ 3001 实车安装 0.2.6，用 `/simulate execute:true` 逐条实测 39/39 全部成功、空调对话残留 0（含 0.2.6 修复的关闭自动空调、打开/关闭前挡除雾，均读回状态确认）；0.2.8 只同步验收文档和版本号，功能同 0.2.6。媒体 4 条只确认接口调用成功，未独立确认实际切歌/播放；真实开口语音（原厂 engine2dm 旁听链路）仍待用户口述验收，不能拿 `/simulate` 冒充真实语音**。上车先跑 `/selftest`，再按第 5 节验收。

## 0.3.5 根治说明（先看这条）

- **问题**：纯手机蓝牙 A2DP 下语音「上一首/下一首」有时完全没用（说下一首无反应或只回原厂“不会操作”），有时又碰巧能切；遮阳帘已正常。
- **根因**：非投屏时 `actMedia` 优先调 `androidcontrol/mflKeyEvents`，该接口对蓝牙音乐只返回 HTTP 200 假成功，插件误以为已执行便不再试别的通道。
- **本次更新**：`media.next` / `media.prev` 在非投屏场景第一优先走 `btapp` 原厂 KIPC `1011`（`src=0x8000 dst=0x100`），包体与 HMI 手动点媒体卡按钮逐字节一致，200ms 后补发 `1019` 刷新媒体详情；只有这条失败才回退安卓/投屏键，且不再重复双发。投屏前台仍 SMI 优先，暂停/播放其余动作不变。

## 0.3.4 根治说明（历史）

0.3.0-0.3.3 改用 WebSocket 订阅 `engine2dm` 后语音全哑，0.2.8 却能让遮阳帘/切歌执行。实车 10 秒双通道对比证实：WS 带 `interval:50` 虽每秒推 20 帧，但 202 帧内容全是同一个冻结的空闲快照（99999），而 HTTP GET 同窗口抓到了全部真实变化。0.3.4 **彻底停用 WS，固定 HTTP 每 40ms 直查**，同时保留对实车 `20055`/`20018` 报文的解析和 6 条 360 口令，并去掉旧版 2 分钟原文指纹去重造成的“重复说第二遍没反应”。

## 1. 0.3.1 改了什么（大白话）

在 0.3.0 切歌与连续对话修复的基础上，新增 **6 条 360 泊车影像语音口令**（规则总数 39 → 45）：

| 口令举例（支持“你好大众，请…”前缀和语气尾词） | 作用 |
|---|---|
| 打开360 / 开启360全景 / 把360打开 / 打开全景影像 | 激活 360 并回读确认 `parkingState` 已激活 |
| 关闭360 / 把360关了 / 退出360 / 收起360 | 发送 `notActive` 收回 360 并回读确认（说“关闭”才关） |
| 看左边 / 看左侧 / 360切左视 / 左视图 | 切左视图 `sideViewLeft`（自动先确保 360 激活） |
| 看右边 / 看右侧 / 360切右视 / 右视图 | 切右视图 `sideViewRight`（同上） |
| 看前面 / 看前方 / 切前视 / 前视图 | 切前视图 `frontView`（同上） |
| 看3D全景 / 3D视角 / 切3D全景 / 看鸟瞰图 | 请求 3D 鸟瞰 `vpsBirdView=3D_BirdView` |

- **为什么也要“先激活再切视角”**：原厂泊车规范要求不能对不可用视角发切换请求。0.3.1 和打转向 360 1.1.0 一致，先把 360 激活并读回确认，再发 `viewSwitches`，减少“说了切视角但没切过去”的情况。
- **防误触**：360 口令和切歌一样严格整句匹配（去掉唤醒词和“吧/啊”语气词后必须整句等于口令），像“360 怎么打开看左边”“为什么右转向 360 不出来”这类聊天不会触发。
- **不卡切歌**：360 指令走独立 `parkingJobs` 队列（不拿空调锁 `hvacMu`），切歌和 360 口令互不排队。
- **实车状态说明**：0.3.1 尚未装车；接口调用与顺序已在离线假服务测试和 `-race` 测试全部通过。切视角成功后日志如实记录 `viewSwitches` 已受理和 `views` 回读值，但最终屏幕画面以你肉眼看到的为准。

## 2. 历史版本：0.3.0 改了什么

针对实车反馈的三个切歌问题根治：

1. **说完等好几秒、有时没反应**：旧版每 120ms 拉一次 `engine2dm` 单槽覆盖资源，密集报文几十毫秒就被覆盖，且插件同步执行慢动作（空调对话最长数秒）时停止拉取。0.3.0 改用 WebSocket 实时订阅（变化即推），接收协程只做内存匹配与去重后立即投递队列；媒体指令走独立队列串行执行，不再被空调指令卡住。
2. **跟闲聊说“下一首”也误切歌**：`media.*` 改为严格整句匹配（去掉“你好大众/请/帮我”前缀和“吧/呀/啊”尾缀后必须与关键词完全一致），像“那个语音切换下一首的问题”这种闲聊不再触发切歌。
3. **只能单条、第二条必须重叫“你好大众”**：一是旧代码按 `sha1(raw)` 去重 2 分钟（实车证明 `requestId` 在同一会话内多条口令相同，同一句说两次报文完全一样，第二次必被吞），现改为内容+时间窗去重（`51002` 同文本 600ms、随后 `51000/20009` 同规则 1200ms 回声只执行一次），后一次真说立即生效；二是启动时开启原厂 `alwaysOn`（连续对话/免重复唤醒）并在正常停止插件时自动恢复原值。另修复投屏短暂 `paused` 时在 SMI 与安卓媒体间乱跳、按键目录每次重查、SMI 失败不回退的问题。

### 历史版本说明（0.2.8 / 0.2.6）

0.2.8 相对 0.2.6 不改功能，只把 0.2.6 在 3001 实车的 39/39 验收结果写回文档并升版本。

### 0.2.6 改了什么

0.2.6 修复 0.2.5 实车暴露的 3 个遗留问题：① 车机明确反馈 `functionnotinstalled` 的空调命令（实测「关闭自动空调」「打开/关闭前挡除雾」）自动回退直控开关，不再当失败；② 实车直写 AutoMode 开关为 off 不会退出 AUTO，现在读回发现还是 on 时，按当前手动风量补发一次 `airVolumeAbsoluteValue` 绝对值让车机退出自动模式，再读回确认；前挡除雾回退到除雾开关 `DefoggingSwitchControlObject` 并读回确认；③ 对话对象清理等待由约 1 秒延长到最多 3 秒，避免上一条刚结束、下一条读到残留对象。

### 0.2.5 改了什么（大白话）

0.2.5 修复实车发现的空调语音大坑：`/hvac/voiceControlDialogues/` 每次命令结束后必须发 `clientAction:"discardDialogue"` 关闭对话对象，否则残留对象会让下一条空调/风量/座椅/方向盘/除霜指令都报 HTTP 400；现在成功/拒绝/超时都会关闭并等待对象消失，发现遗留对象先清再重试，且空调指令串行执行。0.2.4 还修了 hvac/window 固定入口（::1:49207）。


0.2.4 修复实车发现的 `/selftest` 两项误报：3001 的 hvac 和 window 都由 `carservice_app` 托管在 `[::1]:49207`（`/hvac/`、`/window/`），`baseFor` 增加固定入口，不再依赖注册表名称导致 `registry miss HVAC/Window`。其余同 0.2.3：


0.2.2 已把空调/风量/座椅/方向盘改走原厂 `/hvac/voiceControlDialogues/`，0.2.3 继续对碰 3001 原厂 `speechclimate` 代码后修了 7 类会“看着成功、实际不对”的问题：

1. **档位要乘 2**：3001 原厂 `CommandValueConverter.java` 第 51-55 行把 `ClimateLevel` 乘 2 再发给 RSI。插件原来把风量 1~7、座椅/方向盘 1~3 直接填进 `commandValue`，车机语义只到一半或不对；现在对话接口改发 `档位×2`（风量 2..14，座椅/方向盘 2/4/6）。直控 `valueControls.currentValue` 保持原档位，不乘 2。
2. **打开/关闭不再改档位**：原厂 `FUNCTION_TOGGLE_*` 只发 `switchValue=active/inactive`；插件原来“打开座椅/方向盘加热”还多发一条绝对值=1，会把车机记忆档位改成 1 档，现在只有明确说“调到 N 档”才发绝对值，打开/关闭只发开关。
3. **二次绝对值调用失败也回退**：座椅、方向盘先发开关再发绝对值；如果第二次绝对值调用返回 404/405/501，原来直接报错不回退，现在和第一次一样回退直控控件。
4. **遮阳帘半开失败不再变全开**：3001 `window-1.1.1` 规范写明 `motionState=opening/closing` 等价于全开/全关（`targetValue=100/0`）。原来 `targetValue=50` 失败后会补发 `{"targetValue":50,"motionState":"opening"}`，可能把帘子全开；现在只有 0/100 才允许 `motionState` 或 `rsi-send` 兜底，中间值失败直接报错。
5. **`commandIsPending/init` 不再当成功**：原厂 HMI 收到 `functionalFeedback` 就 resolve，但 `pending/init` 只是待确认；现在继续轮询元素最多约 1.5 秒，拿到 `commandExecuted/commandAlreadyGiven/heatUpActive` 才算成功，一直 pending/init 报“等待车机确认超时”。`/selftest` 的 hvac detail 也会把全部子项错误拼出来，不再只显示第一个错误。
6. **音频 controls 时间改 UTC**：`audiomanagement-1.2.2` 规范 `controls.time` 要求 UTC `date-time`，原来用本地时间无时区；现改 `time.Now().UTC().Format(time.RFC3339)`（在静音连接缺失、或音量写 volumesettings 失败时的 controls 兜底用到）。
7. **自检和失败判定收紧**：服务根地址只认 HTTP 2xx（之前 404 也被当成服务可达，会缓存错误地址并让 `/selftest` 误报 ok）；`/selftest` 的 HUD `/state` 返回非 JSON 现在报失败；`全车座椅加热` 直控只剩一侧成功时不再报“已打开”，而是报“只成功 1/2 侧”；清掉规则里 2 个重复关键词。

其余（分页取全、遮阳帘百分比、fogRisk/未知反馈判失败、媒体双通道、HUD 歌词、音量）保持 0.2.2 行为，并补了对应测试。

## 2. 每条口令到底接哪个接口（3001 原厂依据）

| 口令 / 动作 | 插件实际请求 | 3001 原厂依据 / 说明 |
|---|---|---|
| 打开/关闭/半开/遮阳帘调到 N% | `POST /window/motionControls/<roofBlindSlideMotionControl id>`，写 `{"targetValue":0..100}` | `viwi.service.window-1.1.1.json` 第 6、42-50、68-75、81-105 行：`targetValue` 为 0..100 百分比；`motionState` opening/closing 等价全开/全关。只有 0/100 失败才试 `motionState` 或 `/lge/app_ro/bin/rsi-send`。实车 `window_motionControls.json` 控件 id `2943eece-7269-4920-b4d8-485130d0a49d`、name `roofBlindSlideMotionControl` |
| 下一首 / 上一首 / 暂停 / 继续播放 / 播放音乐 | 投屏前台或手机媒体在播：`POST /smartphoneintegration/keyEvents/<id>` 发 `{"state":"pressed"}` → 45ms → `{"state":"released"}`；否则：`POST /androidcontrol/mflKeyEvents/` 发 `{"type":"next|previous|playPause","status":"down|up","timeStamp":10位秒}` | 投屏：`smartphoneintegration-0.3.3` 第 400-436 行 keyId 枚举含 `play/pause/stop/playPause/skipNext/skipPrevious`，第 447-456/505-508 行 element/resource POST 必填 `state`；第 1095-1112 行 `playbackState=playing`、`screenOwner=native|phone`；会话路径第 947-951 行 `smartphoneIntegrationSessions`（2026-12-23 `probe_results.tsv` 第 119-120 行该路径和 keyEvents 均 200）。安卓：`androidcontrol-3.8.4` 第 1213-1291 行 `mflKeyEvents` 必填 `type/status/timeStamp`，type 枚举 `playPause/next/previous`，status `down/up`；`timeStamp` 规范只写 integer，实车验证只接受 10 位秒级 Unix 时间戳，13 位毫秒会报 500 Out of range |
| 暂停/继续（安卓车机媒体） | 先 `GET /androidcontrol/entertainmentInfos/`，再按 `playBtnState` 引用里的 `uri` 取 `playerButtonState` 元素的 `visualization`（`pause`=正在播放，`play`=已暂停），再决定发不发 `playPause` | `androidcontrol-3.8.4` 第 638-642、730-737 行 `entertainmentInfos.playBtnState` 引用 `playerButtonState` 且有 `visualization` 枚举；**2026-12-23/12-30 实车只读探测没有直接拉到 `androidcontrol/entertainmentInfos`（12-23 只确认 49703 是 androidcontrol 进程端口），所以这段只有规范依据+假服务端测试，实车未验证**；读不到状态时仍发一次 playPause 切换 |
| 打开/关闭空调 | `POST /hvac/voiceControlDialogues/` `{"command":"aC","switchValue":"active|inactive"}` | `hvac-3.2.1` 第 2040-2187 行可写 `voiceControlDialogues`，命令枚举第 2093 行 `aC`、switchValue 第 2160-2169 行；原厂 `RsiClimateHandler.java` 第 85-89 行创建对话、第 119-126 行收到 `functionalFeedback` 且无 `clientAction` 时 resolve；`VoiceControlDialogue.java` 第 16 行 `@RsiElement(service="hvac", resource="voiceControlDialogues")`；`ClimateServiceImpl.java` 第 174-188 行 `executeCommand` 把 command/switchValue/commandValue 传给 RSI |
| 自动空调 开/关 | 开：`command:"activateAutoMode"`，`switchValue:"active"`；关：先走对话 `inactive`，实车报 `functionnotinstalled` 时 0.2.6 回退直控 AutoMode 开关，仍为 on 再补发当前手动风量绝对值退出 AUTO 并读回确认 | `hvac-3.2.1` 命令枚举行 2090；`AslClimateCommand.java` 第 46 行；2026-12-31 实车确认 `activateAutoMode` 仅 active 成功、inactive 未安装 |
| 内循环 / 外循环 | `command:"airCirculation"`，`switchValue:"active|inactive"` | `hvac-3.2.1` 命令枚举行 2092；`AslClimateCommand.java` 第 45 行 `airCirculation` |
| 前挡除雾 开/关 | 先走对话 `command:"frontWindowHeater"`；实车报 `functionnotinstalled`（或 404/405/501）时 0.2.6 回退直控 `frontRowFullRowClimatisationZoneIntelligentFunctionObjectDefoggingSwitchControlObject` 并读回确认 | `hvac-3.2.1` 命令枚举行 2098；`AslClimateCommand.java` 第 47 行；实车 generalSettings 没有该字段，switchControls 名称含 Defogging 的开关可用；控件 UUID 每次服务重启会变，按名称查找 |
| 后窗除霜 开/关 | `command:"rearWindowHeater"`，`switchValue:"active|inactive"` | `hvac-3.2.1` 命令枚举行 2099；`AslClimateCommand.java` 第 53 行；实车 2026-12-30 `hvac_generalSettings`/`switchControls` 无真正后窗加热字段（只有驻车加热器的 `parkHeaterSettingsWindowHeatingSwitchControlObject`），直控回退会找不到并如实报错，不冒充 |
| 最大除霜 | `command:"maxDefrost"`，`switchValue:"active"` | `hvac-3.2.1` 命令枚举行 2102；`AslClimateCommand.java` 第 49 行；实车 2026-12-30 无 `maxDefrost` 直控字段，直控回退会如实报错 |
| 风量 N 档 / 风大一点 / 风小一点 | 先读 `hvac/valueControls` 风量控件当前档位（1..7）算目标档位，再 `POST /hvac/voiceControlDialogues/` `{"command":"airVolumeAbsoluteValue","commandValue":目标档位×2,"zone":["frontRowLeftSide","frontRowRightSide"]}` | `hvac-3.2.1` 命令枚举行 2108、`commandValue` 范围第 2128-2133 行；`CommandValueConverter.java` 第 51-55 行档位×2、第 69-73 行反向÷2；`ClimateDataConverter.java` 第 70-74 行执行前把 ODP 档位转 ASL commandValue；实车风量控件 id `897b8187-91a0-4c8b-b622-88c2c1ac82fb`，current=1，min=1，max=7 |
| 主驾/副驾/全车座椅加热 1~3 档 / 打开 / 关闭 | 开/关：`command:"seatHeating"` `switchValue:"active|inactive"`（zone 主驾 `frontRowLeftSide`、副驾 `frontRowRightSide`、全车两侧都发）；档位：再发 `command:"seatHeatingAbsoluteValue"` `commandValue:档位×2` | `hvac-3.2.1` 第 2103/2110 行；`AslClimateCommand.java` 第 26、54 行；`CommandValueConverter.java` 第 51-55 行；原厂 `FUNCTION_TOGGLE_SEAT_HEATER` 只发开关，所以开/关不发绝对值；实车座椅档位控件左 `b0b34738-44c0-4142-a599-19547d519e38`、右 `0cba0e0e-5798-452b-aaa3-f0e825ac564a`，min=0，max=3 |
| 方向盘加热 开/关 / 1~3 档 | 开/关：`command:"steeringWheelHeater"` `switchValue:"active|inactive"`，`zone:["frontRowLeftSide"]`；档位：再发 `steeringWheelHeaterAbsoluteValue` `commandValue:档位×2` | `hvac-3.2.1` 第 2101/2114 行；`AslClimateCommand.java` 第 30、56 行；原厂 `FUNCTION_TOGGLE_STEERING_WHEEL_HEATER` 只发开关；实车方向盘强度控件 `198b2e96...` min=1、max=3，智能级别 `01bfafd9...` min=1、max=3；仅“调到 N 档”写强度，写失败如实报错 |
| 打开/关闭/亮一点/暗一点/最亮/自动歌词 | `http://127.0.0.1:8100/state`、`/on`、`/off`、`/level?level=N`（N=0..255，`auto` 或 `follow` 为自动） | 3001 原厂 `actionArHud` 没有歌词能力，这是 IDBOSS HUD 歌词插件的私有接口；源码 `hud_daemon.go` 第 1180-1305 行确认路由与参数；未装 HUD 歌词插件时返回失败，不影响其他口令 |
| 声音大点/小点/音量调到 N 或 N% | 读 `/audiomanagement/volumesettings/` 找到 `VolumeEntertainment`，写 `{"value":目标}` | `audiomanagement-1.2.2` 第 1313-1319 行 `value` 0..60；12-23 `probe_results.tsv` 第 132-135 行只证明 49253 根/globals/volumesettings/connections 均 HTTP 200（响应摘要只保留前约300字节，未见完整对象），全量文本扫描 `MIB3_Audiotable_ICAS3*.xml` 中有 `VolumeEntertainment` 名称；插件按该名称查找，写入未实车验证 |
| 静音 / 取消静音 | 读 `/audiomanagement/connections/` 找 `FCT_AMP_USER_MUTE`，写 `{"status":"started"|"stopped"}` | `audiomanagement-1.2.2` 第 56-64、96-117 行 `status` 枚举 `started/paused/stopped`，element POST 必填 `status`；实车 connections 返回 74KB 列表（`probe_results.tsv` 第 135 行），插件已按 name 查找；找不到时才用 `controls/` 兜底（只发规范 required 的 `type:mute|volumeIncrease|volumeDecrease`、`time` UTC RFC3339、`domain:"hmi"`、`buttonstate:"pressed"`，不填没有依据的占位按钮名，按规范第 221-225、296-323 行；该兜底未实车验证） |

## 3. 原厂语音怎么旁听、怎么避免重复

- 0.3.0 起优先通过本机 `49670` WebSocket（`ws://[::1]:49670/`，发送 `{"type":"subscribe","event":"/sdsandroid/engine2dm/","interval":50}`）按 50ms 周期接收 `engine2dm` 推送（实车验证不带 interval 只推 1 帧快照后静默，0.3.2 已修正）；首帧只建基线不执行，按槽位值变化触发去重，仅收到订阅应答未收到数据帧时不算在线并自动回退 HTTP 轮询兜底。全程不向 `engine2dm` POST，不发 `msgHandled=20009` 回执。该路径是 2026-12-23 实车日志/探针确认的，`sdsandroid-1.3.3` VIWI 规范里没有 `engine2dm` 定义，不要把规范里的 `appInfos/applists/openappActions/onlineControls` 当成它。
- 事件样本（2026-12-23 `voice_rsi_changes_final.tsv`）：51002 例 `{"normal_text":"关闭座椅加热","text":"关闭座椅加热"}`；51000 例含 `intent.service="airControl"`、`normal_text="空调风1挡"`、`ttsText="好的，空调风速已调节到1档。"`；20009 例 `service="cmd"`、`demand_semantic.insType="VOLUME_PLUS"`、`normal_text="声音大点"`；20055 是中间片段。
- 放行规则：20009 原厂已接管时，除歌词/遮阳帘外跳过本插件动作；51000 只有 `volume.up/down/mute/unmute`、`wind.up/down` 等非幂等动作放行原厂，防止双触发；**51000 媒体下一首/上一首即使 TTS 说成功，插件仍发媒体键**（原厂媒体执行链在 3001 HMI 里只查到 `playEntry`/电台 `nextStation`，未找到切歌执行器；这是有意兜底，实车若发现原厂也切了导致跳两首，需要改放行名单）。
- `/sds/voiceControlDialogues/` 是原厂 SDS 自己的只读资源（`viwi.service.sds-mp2022-v11.json` 第 1704-1710 行 element 只有 get，resource 为空；`SdsClimateRsiAccess.java` 只读它），不是本插件写入口；本插件写的是 `/hvac/voiceControlDialogues/`。

## 4. 能不能用，说实话

- **代码层面**：`go vet` 无告警；39 条规则逐条走假 RSI 端到端匹配+执行+校验请求体；另覆盖分页、遮阳帘百分比、fogRisk/未知反馈、async pending→executed、pending 超时、语音接口 404/405/501 或 functionnotinstalled 回退直控、媒体双通道、暂停状态保护、引用对象 playBtnState、HUD 自检非 JSON 判失败等；`go test ./...` 全过。
- **实车层面（2026-12-31，ID.4 CROZZ 3001，0.2.6 安装到车机）**：通过 `/simulate execute:true` 逐条实测 39 条口令，**39/39 成功，每条执行后空调对话残留查询均为 0**。此前 0.2.5 失败的 3 条已复测：`关闭自动空调` 读回 AutoMode 开关为 off；`打开前挡除雾` / `关闭前挡除雾` 读回 `DefoggingSwitchControlObject` 分别为 on / off；`风量调到 3 档` 后立即查询对话集合为 0。其余空调/除霜/风量/座椅/方向盘/遮阳帘/音量/HUD 歌词均执行成功；`/selftest` 6 项 ok、`voice_dialogues=0`。
- **没验到的部分（不吹牛）**：① 真实开口语音（「你好大众」触发、原厂 engine2dm 旁听链路）仍未经用户口述验收；`/simulate` 是直接给插件喂文本，不等于原厂语音识别一定命中，也不等于原厂 TTS 播报已验证。② 媒体 4 条只确认插件调用的 `skipNext/skipPrevious/playPause/play` 接口返回成功，未独立确认车机音源真的切歌/暂停/播放。③ 安卓媒体 `entertainmentInfos/playBtnState` 状态读取仍只有规范依据+假服务端测试，实车未验证；读不到时仍发一次 playPause 切换。④ 实车为左舵，区域固定 `frontRowLeftSide/frontRowRightSide`，其他配置需实测。
- 只读项证据日期：**2026-12-30** 探测确认 `/hvac/*`（含 switchControls 分页 total=33、valueControls、seats、generalSettings）、`/window/motionControls/`（roofBlindSlideMotionControl）、`/audiomanagement/sources/` 等；**2026-12-23** `probe_results.tsv` 确认 `/smartphoneintegration/smartphoneIntegrationSessions/` 和 `/smartphoneintegration/keyEvents/` 在 49533 都是 200、`/audiomanagement/`（49253）可达，`01-network.txt` 确认 androidcontrol 监听 49703。

## 5. 安装与验收

```sh
# 方式 A：商店上传
# http://<车机IP>:8091 → 上传插件包 → 选 IDBOSS-ID4-语音扩展包-0.2.8.tar.gz → 安装 → 启用

# 方式 B：SSH（root）
mkdir -p /data/idboss/plugins/voice-expand
tar -xzf /tmp/IDBOSS-ID4-语音扩展包-0.2.8.tar.gz -C /data/idboss/plugins/voice-expand
idboss start voice-expand
```

只读自检：

```sh
curl -s http://127.0.0.1:47700/health
curl -s http://127.0.0.1:47700/selftest
```

重点看 `media.detail`（`smi_key_events`、`android_base/android_ok`、`smi_projection_active`）和 `hvac.detail`（`voice_dialogues_ok:true`、`voice_dialogues` 元素数、`err` 为空）；`/state` 的 `version` 应为 `0.2.8`。

不开口只验匹配：`curl -s -X POST http://127.0.0.1:47700/simulate -d '{"text":"打开前挡除雾","execute":false}'`；`execute:true` 会真的执行，先确保驻车 P 挡。

真口令每类说一句：
- 遮阳帘：「你好大众，打开遮阳帘」「关闭遮阳帘」「遮阳帘开到一半」
- 媒体：投屏前台说「下一首」「上一首」「暂停」「继续播放」；切到汽水音乐再说一遍
- 空调：「打开空调」「关闭空调」「打开内循环」「打开前挡除雾」「后窗除霜」「最大除霜」
- 风量：「空调风 3 档」「风大一点」
- 座椅/方向盘：「主驾座椅加热 2 档」「关闭座椅加热」「方向盘加热 2 档」「关闭方向盘加热」
- HUD 歌词：「打开歌词」「歌词亮一点」「关闭歌词」
- 音量：「声音大点」「静音」「取消静音」

每句后看 `/state` 的 `last_rule/last_action/last_result/last_ok` 和实际车控效果。

## 6. 停用 / 卸载 / 回滚

- 停用：商店插件页停用，或 `idboss stop voice-expand`（只杀本插件二进制）。
- 重新启用：`idboss on voice-expand && idboss start voice-expand`。
- 卸载：停用后 `rm -rf /data/idboss/plugins/voice-expand`；不改 `/data` 以外、不改原厂语音。
- 回滚：停用本插件即回到原厂语音行为，无补丁要还原。

## 7. 红线

- 不杀、不重启 `vw-hmi`、`speech-cn`、`sds-cn`，不重启车机；`cleanup.sh` 只匹配本插件 `bin/voice-expand`。
- 不改原厂语音/TTS/APK/配置；日志不写歌词正文、不抓屏、不落临时文件。
- HUD 歌词口令需要车机已装并启用「IDBOSS HUD 歌词」插件（8100）；没装只影响歌词口令。
- 本包尚未上架仓库 `index.json`，按要求走仓库发布流程后再同步；当前以 tar 包安装验证。

## 8. 文件清单

```
manifest.json        # 插件清单（0.3.1）
run.sh               # 启动脚本
cleanup.sh           # 停用脚本（只杀本插件）
rules.json           # 45 条可读规则（version=0.3.1）
bin/voice-expand     # ARM64 静态二进制（Go，无依赖）
README.md
CHANGELOG.md
```
