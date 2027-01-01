## 0.3.5 (2027-01-01)\n\n- 修复：纯手机蓝牙 A2DP 下「上一首/下一首」无效——旧版在非投屏时走 `androidcontrol/mflKeyEvents` 假成功通道。\n- 新增：`src/kipc.go` 原厂 KIPC 发包（`/dev/css` ioctl 0，40B 头 `src=0x8000, dst=0x100`），发送 `apiId=1011`（next `10 01`、prev `08 01 10 01`）并在 200ms 后补 `apiId=1019` 详情刷新。\n- 逻辑：非投屏先 KIPC 蓝牙通道（成功即返回，不双发安卓键）；投屏前台仍先 SMI，失败回退 KIPC 蓝牙通道。遮阳帘与其余媒体/360 规则保持 0.3.4 原样。\n\n## 0.3.3（2027-01-01，实车报文类型根治：口令全丢修复）

- **实车铁证（3001 原样抓包）**：用户说「下一首/上一首/语音功能没用」时，车机 `engine2dm` 推送的是 `20055`（ASR 流式听写，`text.ls:true` 为最终句，文字在 `filtered` 或 `text.ws[].cw[].w`）和 `20018`（本地语义，`intent.normal_text`/`intent.text`/`intent.demand_semantic`），完全不发 0.3.2 只认的 `51002`。因此 0.3.2 虽然 WebSocket 50ms 数据流正常，真实口令仍被解析层全部丢弃，`last_heard` 一直为空。
- **修复**：
  1. 解析器新增 `20055`（仅 `ls:true` 定稿触发，提取 `filtered` 或拼接 `text.ws` 文本）与 `20018`（提取 `intent.normal_text`/`intent.text`，补充 `demand_semantic.insType=NEXT/PAST` → `下一首/上一首` 兜底），保留 `51002/51000/20009` 兼容。
  2. `20055` 定稿作为快速主触发（600ms 同文本去重），随后 150ms-1s 到达的 `20018`/`20009` 回声由 1.2s 规则/文本去重拦截，既不慢切也不连跳两首。
  3. 实车 `20009`/`20018` 中 `intent.rc>=4`（如 `rc:4` 未识别/未接管）标记 `Unsupported`，不再因“原厂已接管”误拦插件自身车控；识别“不会/没学会/暂不支持”等拒绝话术。`demand_semantic.answer.text` 纳入 TTS 解析。
- **测试**：新增 `car3001_types_test.go` 使用实车原样 JSON 验证 `20055` 中间句不触发、最终句触发、`20018` 语义与兜底、连说两次相同原文两次都执行、`rc:4` 不误拦；`go test ./...` 与 `-race` 通过。版本串统一 0.3.3。

# 0.3.4（2027-01-01，根治 WS 冻结快照导致的全哑）

- **实车铁证（10 秒 WS+HTTP 同步对比）**：同一时段 WebSocket `interval:50` 订阅收到 202 帧 `data`，但每一帧 `engineToDM` 都是同一个冻结的 `MsgType:99999`（内容从不更新）；而同期 HTTP GET `/sdsandroid/engine2dm/` 抓到 5 次真实变化（含 4 条非空闲业务报文）。0.3.0-0.3.3 正是因为信了 WS 并把 HTTP 轮询停掉，导致全部口令失灵；0.2.8 能执行遮阳帘/切歌正是因为走 HTTP 直查。
- **修改**：
  1. 彻底停用 `streamLoop` WebSocket 监听，移除 `pollLoop` 中 `isStreamOK()` 让位暂停逻辑；HTTP 直查间隔固定为 40ms（`run.sh` 显式传 `-poll 40ms`）。
  2. 继续走 `consumeRawList`（槽位值变化触发 + 600ms/1200ms 短回声去重），不走 0.2.8 的 2 分钟 sha1 指纹去重，解决旧版“同一句 2 分钟内再说一次被吞”的偶发不响应。
  3. 保留 0.3.3 的 `20055`/`20018` 解析及 6 条 360 口令（45 条规则），切歌独立 `mediaJobs` 队列异步执行。

# 更新日志

## 0.3.2（2027-01-01，实车验证订阅协议修复）

- **根因（已在 3001 实车复现证实）**：0.3.0/0.3.1 的 WebSocket 订阅写成 `{"type":"subscribe","event":"/sdsandroid/engine2dm"}`，未带 `interval`。实车测试不带 `interval` 时服务端只回 1 帧 `data` 快照后永远不再推送（4 秒仅 1 帧），而代码把这唯一一帧当“旧快照”跳过、又因收到订阅 `subscribe` 应答就置 `streamOK=true` 关闭了 HTTP 轮询，导致 0.3.0 起所有真实语音口令一句都进不来。
- **修复**：
  1. 订阅报文改为 `{"type":"subscribe","event":"/sdsandroid/engine2dm/","interval":50}`（实车验证带 `interval:50` 时 4 秒收到 81 帧数据）。
  2. `streamOK` 只有在最近 2 秒内持续收到真实 `data` 帧才为真；只收到订阅应答不算在线。
  3. 读超时改为 3 秒（50ms 周期下 3 秒无帧说明推送僵死），超时立即断开重连，重连期间 HTTP 轮询自动接管。
  4. 去重改为按 `engineToDM` 槽位值变化触发（同一快照周期重推多少次都只执行一次；中间经过其他消息后再次说同样口令照常执行），叠加 51002/51000/20009 回声窗口去重；WebSocket 与 HTTP 轮询共用同一把锁，不会重复执行。
- **测试**：`go test ./...` 与 `CGO_ENABLED=1 go test -race ./...` 全部通过（新增周期重推去重、相同口令二次触发、只回订阅应答不推数据时 HTTP 兜底接管三组测试）；ARM64 静态 ELF、manifest、rules.json、二进制版本串均为 0.3.2。

更新记录

## 0.3.1（2027-01-01，本地测试打包完成，未装车）

**问题**
用户希望在原有切歌/车控语音之外，能用语音开关 360 和切换 360 视角（左/右/前/3D），与 1.1.0 右转向 360 修复配套；要求闲聊不误触、不能拖慢切歌。

**解决了什么**
- 新增 6 条 `parking360.*` 规则：打开 360、关闭 360、看左边（`sideViewLeft`）、看右边（`sideViewRight`）、看前面（`frontView`）、看 3D 全景（`vpsBirdView=3D_BirdView`，备选带 `rearView` 重试一次）；规则总数 39 → 45。
- 与 turn360 1.1.0 统一的调用顺序：切视角前先 `POST systemStates` `activeNormal` 并轮询读回确认激活，再 `POST /parking/viewSwitches/`（附 `parkingClient` 引用，只复用已有客户端、不新建不删除），随后读 `/parking/views/` 把 ECU 回写值写入结果日志；关闭 360 发 `notActive` 并读回确认。
- 防误触与防卡顿：360 口令纳入与 `media.*` 相同的严格整句匹配（剥“你好大众/请/帮我”前缀与“吧/呀/啊/呢”尾缀后完全相等且不含排除词）；新增独立 `parkingJobs` 队列与 `p360Mu` 串行锁，不占用 `hvacMu`；全部为幂等绝对指令，因此 20009 误报已接管时不拦截。
- `/selftest` 新增 `parking` 只读检查项（连 `::1:49666` 或注册表泊车服务读 `systemStates` 状态，不做任何写动作）。

**本次更新了什么**
- 新增 `src/parking360.go`；修改 `src/rules.go`、`src/actions.go`、`src/main.go`、`src/rsi.go`、`src/stream.go`；`main_test.go` 补齐假泊车服务端、45/45 端到端用例、规则覆盖、闲聊负例、20009 幂等放行与同 requestId 不同口令不吞测试。
- 验证结果：`go test ./...` 通过，`CGO_ENABLED=1 go test -race ./...` 通过；重新 `-dump-rules` 生成 `plugin/rules.json`（version=0.3.1，45 条）并通过 `TestPluginRulesJSONMatchesBuiltin` 一致性校验。
- 交叉编译 ARM64 静态二进制 `plugin/bin/voice-expand`（ELF aarch64，静态链接），版本号 `0.3.1` 在 manifest/rules/binary 三处一致。
- 新包 `IDBOSS-ID4-语音扩展包-0.3.1.tar.gz`（tar 顶层单一目录 `voice-expand/`），不覆盖 0.3.0 包；未装车、未推商店仓库。
- 边界：右视与 3D 的最终屏幕效果待装车后用户肉眼验收（`viewSwitches` 接口受理≠肉眼画面已确认切换）。


## 0.3.0（2026-12-31）

**问题**
实车使用 0.2.8/0.2.9 语音扩展包时，切歌存在三个问题：①“下一首/上一首”有时能切有时不能，且说完要等好几秒；②只能执行单条指令，想再说上一首/下一首必须重新喊“你好大众”；③跟豆包聊天提到“语音切换下一首的问题”也会误触发改切歌。另查实车日志发现 51000 回声（原厂 TTS 播报）与 51002 的 requestId 在多条口令间重复，旧版按整包 sha 去重 2 分钟会把第二次相同口令直接吞掉。

**解决了什么**
- 实时性：用纯 Go 标准库实现 RFC6455 WebSocket 客户端直连 `ws://[::1]:49670/` 订阅 `/sdsandroid/engine2dm`，变化即推（实车已验证不带 interval 为事件驱动而非周期推送）；跳过首帧快照、支持 ping/pong 与分片、断线 1 秒重连；WS 正常时 HTTP 轮询退为休眠兜底，WS 断开自动恢复 120ms 轮询。
- 去重与防丢：媒体口令走独立 `mediaJobs` 队列，不被空调/座椅等慢对话阻塞；`51002` 同文本 600ms 去重，后续同规则 `51000/20009` 在 1200ms 内作回声忽略，超过窗口再说一遍“下一首”立即执行；`requestId` 不再作为去重依据。
- 连续对话：启动读取并设置 `/sds/services` 的 `alwaysOn=on`（原本已是 on 不改，wakeupWordFlag 不动），SIGTERM 退出时 800ms 内恢复原值（适配 cleanup.sh 的 1 秒优雅退出窗口）。不调用 `/sds/controls/` 集合 POST（该集合会永久新增不可删除元素）。
- 严格匹配与通道稳定：`media.*` 严格整句匹配拦截闲聊误触发；SMI `keyEvents` 目录缓存 5 分钟、按下间隔 45ms、失败强制刷新重试一次；`smiProjectionActive` 加 20 秒粘性避免短暂 paused 乱跳通道；SMI 失败自动回退安卓 `mflKeyEvents`（45ms 间隔、10 位秒 timeStamp）。

**本次更新了什么**
- 新增 `src/ws.go`、`src/stream.go`、`src/stream_ws_test.go`，修改 `src/main.go`、`src/rsi.go`、`src/rules.go`、`src/actions.go`；新增/更新测试覆盖严格整句匹配、闲聊不触发、同会话重复口令不被吞、回声不双切、WS 握手/订阅/快照忽略/ping-pong/取消立即退出、alwaysOn 开启与恢复；`go test ./...` 与 `go test -race ./...` 全部通过。
- 版本统一升级 0.2.9 → 0.3.0（manifest/rules/二进制内建版本串保持一致，修正 0.2.9 包内二进制仍为 0.2.8 的版本串不一致）。
- 新包 `IDBOSS-ID4-语音扩展包-0.3.0.tar.gz`（tar 顶层单一目录 `voice-expand/`），不覆盖旧包。
- 说明：WebSocket 订阅协议与 `alwaysOn` 读写/恢复已在 3001 实车单独验证；0.3.0 整包安装后的健康检查与非语音执行以实车复核为准，真实开口连续切歌效果仍需用户在车里口述验收。

## 0.2.8（2026-12-31）

- 问题：实车说“下一首/上一首”不切歌，插件 /state 显示 last_skipped=原厂已接管(20009)，实际媒体键没发出去。
- 修复：`skipByOriginal` 在 20009 时不再跳过 `media.*`，媒体键由插件兜底执行；`/androidcontrol/mflKeyEvents` 的 `timeStamp` 由 13 位毫秒改为 10 位秒级（毫秒会被车机 500 Out of range 拒绝）。
- 更新内容：版本号、清单、说明同步到 0.2.8；媒体键执行链路同 0.2.7 其它 36 条无改动。

## 0.2.7（2026-12-31）

**问题**
0.2.6 安装到 3001 实车后已用 `/simulate execute:true` 完成 39 条口令全量验收，但包内 README、manifest 与 CHANGELOG 仍写着「待复测 / 还没验过」，文档与实车结果不一致。

**解决了什么**
- 把 2026-12-31 实车验收结果写回 README、manifest、CHANGELOG：39/39 条通过，空调对话残留 0。
- 明确区分：`/simulate execute:true` 实车执行通过；媒体 4 条只确认接口调用成功；真实开口语音（原厂 engine2dm 旁听链路）仍待用户口述验收，不冒充真实语音。

**本次更新了什么**
- 不改功能代码；只升级版本号 0.2.6 → 0.2.7（`src/main.go`、`src/rules.go`、`plugin/rules.json`、`plugin/manifest.json`、`plugin/run.sh`、`plugin/README.md`）并重新编译 ARM64 静态二进制。
- 新包 `IDBOSS-ID4-语音扩展包-0.2.7.tar.gz`，不覆盖 0.2.6。
- 0.2.6 实车复测明细：打开/关闭自动空调读回 AutoMode on/off；打开/关闭前挡除雾读回除雾开关 on/off；风量调到 3 档后对话集合立即为 0；其余 36 条（HUD 歌词 6、遮阳帘 4、媒体 4、音量 5、风量 3、座椅 3、方向盘 3、其余空调/除霜 8）逐条执行成功、对话残留均为 0。测试后已恢复状态：关闭座椅/方向盘/前挡除雾/后窗除霜/自动空调/空调/内循环/遮阳帘，音量回 6，HUD 歌词关闭，`voice_dialogues=0`。

## 0.2.6（2026-12-31）

**问题**
0.2.5 上 3001 实车逐条验收 39 条口令时发现 3 个遗留问题：①「关闭自动空调」返回 `functionnotinstalled`；「打开前挡除雾」「关闭前挡除雾」也返回 `functionnotinstalled`。原因是原厂对话接口 `activateAutoMode` 只支持打开、`frontWindowHeater` 在实车未安装，而插件只在 404/405/501 时回退直控；② 实测直写 `frontRowFullRowClimatisationZoneAutoModeSwitchControlObject` 为 off 后车机仍保持 AUTO，不能只靠开关写回；③「风量调到 3 档」完成后偶发对话集合仍有 1 个残留对象（约 1 秒后才删完），原等待 12×80ms 不够稳。

**解决了什么**
- 空调对话命令收到 `functionnotinstalled` 时自动回退直控（与 404/405/501 同一套直控逻辑）；已覆盖风量、座椅、方向盘的同类回退。
- `ac.auto_off` 直控先写 AutoMode 开关 off 并读回；若仍为 on，按当前手动风量补发一次 `airVolumeAbsoluteValue` 绝对值（原厂实测该动作会让车机退出 AUTO），再读回确认 off 才报成功。
- 前挡除雾直控回退到 `frontRowFullRowClimatisationZoneIntelligentFunctionObjectDefoggingSwitchControlObject`，写入后读回 `on/off` 确认生效才报成功。
- `closeHvacDialogue` 等待对象消失由 12×80ms 延长到最多 30×100ms（3 秒），对象删完立刻返回，不等满。
- 新增回归测试 `TestHvacFunctionNotInstalledFallsBackDirect`：前挡除雾回退除雾开关且关闭失败对话；关闭自动空调在 AutoMode 开关不生效时补发手动风量绝对值并确认退出。

**本次更新了什么**
- 修改 `src/actions.go`、`src/main_test.go`；版本号统一升到 0.2.6（`src/main.go`、`src/rules.go`、`plugin/rules.json`、`plugin/manifest.json`、`plugin/run.sh`、`plugin/README.md`）。
- 重新编译 ARM64 静态二进制；新包 `IDBOSS-ID4-语音扩展包-0.2.6.tar.gz`，不覆盖 0.2.5。
- 实车验收结果（2026-12-31，车机 3001，通过 `/simulate execute:true` 驱动）：39 条口令全部逐条执行成功、对话残留 0；此前失败的 3 条（关闭自动空调、打开/关闭前挡除雾）在 0.2.6 修复后均已复测通过并读回状态确认。媒体 4 条只确认接口调用成功，未独立确认实际切歌/播放；真实开口语音（engine2dm 原厂链路）仍待用户口述验收，不以 `/simulate` 冒充真实语音。详见 0.2.7 条目。

## 0.2.5（2026-12-30）

**问题**
0.2.4 实车测试发现第一条“打开空调”成功并生效，但插件没有向 `/hvac/voiceControlDialogues/<id>` 发送 `clientAction` 关闭对话对象；下一条“关闭空调”提交后残留下一个未回执对象，之后所有空调/除霜/风量/座椅/方向盘语音指令全部返回 HTTP 400 `invalid request`。原厂 `RsiClimateHandler.cancelCurrentDialog()` 在结束/取消时会发 `discardDialogue`，我们的插件漏了这一步。

**解决了什么**
- `hvacDialogue` 在每条命令结束（成功、拒绝、轮询失败、超时）后向新建对话元素发 `{"clientAction":"discardDialogue"}`，并轮询集合确认对象消失，避免残留阻塞下一条命令。
- 创建对话若返回 HTTP 400，先列出集合并对遗留对象发 `discardDialogue`，等待 300ms 重试一次创建，可自愈插件重启/异常遗留的对话对象。
- HVAC 语音对话加互斥锁，避免语音轮询和 `/simulate` 并发创建重叠对话。
- 新增回归测试：成功必发 `discardDialogue`、遗留对象 400 后能清理重试。

**本次更新了什么**
- 修改 `src/actions.go`、`src/main.go`、`src/main_test.go`；版本号统一升到 0.2.5（`src/rules.go`、`plugin/rules.json`、`plugin/manifest.json`、`plugin/run.sh`、`plugin/README.md`）。
- 重新编译 ARM64 静态二进制；新包 `IDBOSS-ID4-语音扩展包-0.2.5.tar.gz`，不覆盖 0.2.4。

# 更新记录

## 0.2.4（2026-12-30）

**问题**
0.2.3 上车安装后 `/selftest` 报 `hvac: registry miss HVAC`、`window: registry miss Window`，两项误判不可用；实车 `netstat` 和 `wget` 确认 3001 的 `/hvac/` 与 `/window/` 都由 `carservice_app` 监听在 `[::1]:49207`，`baseFor` 只查注册表没列固定入口。

**解决了什么**
- `src/rsi.go` 的 `baseFor` 为 `hvac` 增加 `http://[::1]:49207/hvac/`、为 `window` 增加 `http://[::1]:49207/window/` 固定候选，仍保留注册表兜底和 2xx 校验。

**本次更新了什么**
- 修改 `src/rsi.go`；版本号统一升到 0.2.4（`src/main.go`、`src/rules.go`、`plugin/rules.json`、`plugin/manifest.json`、`plugin/run.sh`、`plugin/README.md`）。
- 重新编译 ARM64 静态二进制；新包 `IDBOSS-ID4-语音扩展包-0.2.4.tar.gz`，不覆盖 0.2.3。

## 0.2.3（2026-12-30）

**问题**
把 3001 全部原厂 VIWI 规范、HMI jar 反编译类、2026-12-23 语音采集和 2026-12-30 实车 VIWI 探测逐项对碰后，确认 0.2.2 有 6 个实证问题：① 原厂 `CommandValueConverter.java` 第 51-55 行把风量/座椅/方向盘档位乘 2 才发给 RSI，0.2.2 直接传 1~7/1~3，对话接口档位只有一半；② 原厂 `FUNCTION_TOGGLE_*` 只发 `active/inactive`，0.2.2“打开座椅/方向盘加热”多发绝对值=1，会改掉原厂记忆档位；③ 座椅/方向盘第二次 `seatHeatingAbsoluteValue`/`steeringWheelHeaterAbsoluteValue` 返回 404/405/501 时未回退直控；④ 遮阳帘半开 `targetValue=50` 失败后补发 `motionState:"opening"`，按 `window-1.1.1` 第 6 行语义会把帘子变成全开；⑤ `commandIsPending/init` 仍被当成功、异步轮询只有 600ms，且 `/selftest` hvac detail 只显示第一个子项错误；⑥ `audiomanagement` `controls.time` 规范要求 UTC，0.2.2 用本地时间无时区。

**解决了什么**
- 新增 `dialogueLevelValue()`：`/hvac/voiceControlDialogues/` 的 `commandValue` 统一传 `档位×2`（风量 2..14，座椅/方向盘 2/4/6）；直控 `valueControls.currentValue` 保持原档位。
- 座椅/方向盘“打开/关闭”只发开关，不再发绝对值；仅“调到 N 档”才发绝对值，写失败如实报错。
- `actSeat`/`actWheel` 第二次绝对值调用遇 `errDialogueUnavailable` 同样回退直控；直控座椅“打开/关闭”不再改档位，直控方向盘仅 `wheel.level` 写强度且缺控件/写失败报错。
- 遮阳帘 `motionState` 兜底仅限 0/100，中间值 `targetValue` 失败直接报错。
- `hvacDialogue` 对 `commandIsPending/init` 继续轮询最多 15×100ms≈1.5 秒，最终成功才返回；一直 pending/init 报超时；`/selftest` 拼接全部子项错误。
- `audioControl` 时间改 `time.Now().UTC().Format(time.RFC3339)`；去掉没有原厂依据的占位 `name`（`muteButtonId_tbd` 等）和 `value`，只按 `audiomanagement-1.2.2` 第 296-323 行 required 发 `type/time/domain/buttonstate`。
- 自检/可达性收紧：`baseFor` 服务根和 `selftest` 的 android 检测只认 HTTP 2xx（404 不再被当成可用）；`selftest` HUD `/state` 返回非 JSON 判失败；`全车座椅加热` 直控只要有一侧失败就报“只成功 N/2 侧”，不再一侧成功报全车成功；清理规则里 2 个重复关键词。
- 测试同步更新并新增 `dialogue_async_pending_then_executed`、`wheel_level_second_dialogue_404_fallback_direct`、`TestBaseForRejectsNon2xxRoot`、`TestSelftestRejectsHUDInvalidJSON`，原 `dialogue_async_pending_and_timeout` 断言 pending 超时报错。

**本次更新了什么**
- 修改 `src/actions.go`、`src/main.go`、`src/rules.go`、`src/main_test.go`；`plugin/rules.json` 版本改 0.2.3；更新 `plugin/manifest.json`、`plugin/README.md`、`plugin/CHANGELOG.md`、`plugin/run.sh`。
- 重新编译 ARM64 静态二进制 `plugin/bin/voice-expand`；新包 `IDBOSS-ID4-语音扩展包-0.2.3.tar.gz`，不覆盖 0.2.2。
- 同步产出 3001 全量对碰材料（HMI 反编译证据 + 规范行号 + 实车采集对碰 + 39 条动作接口总表）。

**未完成 / 待实车**
- 车机热点仍连不上，未推车、未实车验证任何口令；`/hvac/voiceControlDialogues/` POST 真实反馈/时序、档位×2 实车效果、`mflKeyEvents.timeStamp` 毫秒、SMI keyEvents 新建、`motionControls.targetValue` 写入、`rsi-send` 兜底全部待上车确认。
- 51000 媒体下一首/上一首仍由插件兜底发媒体键（原厂 HMI 未找到切歌执行器）；实车若发现原厂也切了导致跳两首，需调整放行名单。
- 未上架仓库 `index.json`，等实车验收后再标 verified。

## 0.2.2（2026-12-30）

**问题**
0.2.1 再自查发现 5 处问题：① `main.go` 的 `/state` 和启动日志把版本号写死成 0.1.0，装上 0.2.1 也显示旧版本；② 3001 实车 `hvac/switchControls` 是分页的（探针文件 `paging.total=33`，第一页只给 25 条，主驾座椅加热开关 `fd33cc34...` 在第 2 页），`getList` 原来只读第一页，直控兜底会找不到第二页控件；③ 遮阳帘百分比正则 `遮阳帘.*?(?:...|到|百分之)(...)` 遇到“遮阳帘调到百分之五十”会先匹配“到”再抓到“百”，解析成 100%；④ `hvacFeedbackResult` 漏了 3001 规范的 `fogRisk`，且未知 `functionalFeedback` 默认当成功，带元素地址的异步对话轮询超时也返回成功；⑤ README 声称 39 条规则端到端测试全过，但测试实际只覆盖了一部分动作，`TestRuleMatching` 也漏了 8 个动作。

**解决了什么**
- 新增 `pluginVersion = "0.2.2"`，`/state`、`/health`、启动日志统一读它；测试校验 `/state` 版本。
- `getList` 顺着 `paging.next` 自动翻页（最多 20 页、防重复地址），实车 `switchControls` 33 条能取全。
- 遮阳帘百分比正则拆成“百分之… / 到… / N%”三分支，并测试 5 种说法解析值（含“遮阳帘调到百分之五十”=50）。
- `hvacFeedbackResult`：`fogRisk` 及所有拒绝/未安装/未点火/到边界反馈判失败；未知非空反馈判失败；`heatUpActive` 判成功；带元素地址的对话 6×100ms 轮询没拿到最终成功反馈则报“等待车机确认超时”，不再假装成功。
- 新增 `TestAllRulesEndToEnd` 覆盖 39 个动作逐条匹配+执行+校验请求体/写入值；新增 `TestGetListPagination`、fogRisk/未知反馈/async pending/timeout 测试；`TestRuleMatching` 补齐全部 39 个动作。
- 补齐 `createdElementURL` 解析 `data` 数组里的 uri/id（SMI 和 HVAC 共用）。

**本次更新了什么**
- 修改 `src/actions.go`、`src/rsi.go`、`src/rules.go`、`src/main.go`、`src/main_test.go`；`plugin/rules.json` 同步新正则和 version=0.2.2；更新 `plugin/manifest.json`、`plugin/README.md`、`plugin/CHANGELOG.md`、`plugin/run.sh`。
- 重新编译 ARM64 静态二进制 `plugin/bin/voice-expand`；新包 `IDBOSS-ID4-语音扩展包-0.2.2.tar.gz`，不覆盖 0.2.0/0.2.1。

**未完成 / 待实车**
- 车机热点仍连不上，未推车、未实车验证任何口令；控制台模拟测试通过不等于实车 ECU 一定执行，上车先跑 `/selftest` 再每类说一句确认。
- 未上架仓库 `index.json`，等实车验收后再标 verified。

## 0.2.1（2026-12-30）

**问题**
0.2.0 自查发现三处会“看起来成功但实际不对”的问题：① 3001 实车 `entertainmentInfos.playBtnState` 是 `{id,name,uri}` 引用对象，0.2.0 只读内嵌 `visualization`，读不到状态导致暂停/继续可能反切；② 空调 `functionalFeedback` 拒绝名单里 `maximumValueReached` 大小写写错，且创建对话元素后车机是异步回 `functionalFeedback`，只凭 HTTP 201 会把车机拒绝当成功；③ 投屏界面退到后台但手机媒体仍在播放时，0.2.0 按 `screenOwner=native` 发了安卓媒体键，会控错音源。

**解决了什么**
- `playBtnState` 支持引用对象：按 `uri` 再 GET 对应 `playerButtonState` 元素读 `visualization`；已在播放/已暂停时跳过 playPause，不反切。
- `functionalFeedback` 名单按 3001 `viwi.service.hvac-3.2.1` 枚举精确对齐（全小写比较）：`rejection`、`functionNotInstalled`、`functionNotInstalledUnlockable`、`engineNotRunning`、`ignitionIsOff`、`cooldownActive`、`badAQIOutside`、`valueNotPossibleSettingMin/MaxValue`、`minimum/maximumValueReached`、`autoModeRequired` 均判失败；`commandExecuted/commandAlreadyGiven/commandIsPending` 判成功；创建对话带 `Location/uri/id` 时短轮询元素最多约 600ms 等最终反馈。
- 投屏会话增加 `playbackState=playing` 判断：手机媒体在后台播放也优先走 `/smartphoneintegration/keyEvents/`；投屏媒体键失败直接报错，不再改发安卓媒体键。
- 投屏新建 keyEvent 的响应解析补充 `data.uri/id` 兜底。

**本次更新了什么**
- 修改 `src/actions.go`、`src/main_test.go`；新增测试：`playBtnState` 引用对象解析、空调立即拒绝反馈、异步 feedback 成功/拒绝轮询、后台手机媒体优先投屏。
- 更新 `manifest.json`、`README.md`、`CHANGELOG.md`、`run.sh`；重新编译 ARM64 静态二进制 `bin/voice-expand`；新包 `IDBOSS-ID4-语音扩展包-0.2.1.tar.gz`，不覆盖 0.2.0。

**未完成 / 待实车**
- 车机热点仍连不上，未推车、未实车验证任何口令；以上修正均按 3001 规范与 HMI jar 对齐，仍需上车跑 `/selftest`、每类说一句确认实际车控动作。
- 未上架仓库 `index.json`，等实车验收后再标 verified。

## 0.2.0（2026-12-30）

**问题**
0.1.0 只有遮阳帘开/关、HUD 歌词、音量能对上真实接口；媒体只接手机投屏，控制不了车机自带的汽水音乐；空调/风量/座椅/方向盘是直接写 `hvac/generalSettings`、`switchControls`、`valueControls`，而 3001 实车快照没有 `frontWindowHeater`、`rearWindowHeater`、`maxDefrost` 这些字段，前挡除雾、后窗除霜、最大除霜会失败。

**解决了什么**
- 从 3001 的 `MIBHMI-STD-HCN1.1.153-bin.jar`（`speechclimate`、`speechcar`、`smartphoneintegration`、`androidcontrol`）和 `viwi.service.*.json` 查清原厂每条语音车控走哪个接口，并按官方接口重写动作。
- 空调/风量/座椅/方向盘/除霜改走 `/hvac/voiceControlDialogues/`：A/C→`aC`、自动空调→`activateAutoMode`、内外循环→`airCirculation`、前挡→`frontWindowHeater`、后窗→`rearWindowHeater`、最大除霜→`maxDefrost`、风量→`airVolumeAbsoluteValue`、座椅→`seatHeating` + `seatHeatingAbsoluteValue`、方向盘→`steeringWheelHeater` + `steeringWheelHeaterAbsoluteValue`；带 `switchValue` / `commandValue` / `zone`，识别车机拒绝类 `functionalFeedback`，不再把拒绝当成功。
- 只有 `/hvac/voiceControlDialogues/` 回 404/405/501 时才回退 0.1.0 直控写法，其他错误如实报错。
- 媒体改双通道：读 `/smartphoneintegration/smartphoneIntegrationSessions/` 的 `screenOwner`，投屏在前台走 `/smartphoneintegration/keyEvents/`（pressed/released）；投屏不在前台或车机原生媒体走 `/androidcontrol/mflKeyEvents/`（next/previous/playPause，down/up + 毫秒 timeStamp）；暂停/继续先读 `/androidcontrol/entertainmentInfos/` 的 `playBtnState.visualization`，已暂停/已播放时不反切。
- `/selftest` 的 hvac 增加 `voice_dialogues_ok`，media 增加 `smi_projection_active`、`android_base/android_ok` 双通道检查。

**本次更新了什么**
- 改写 `src/actions.go`：新增空调语音对话接口、双通道媒体；旧直控函数保留作兜底。
- 改写 `src/main_test.go`：假服务端新增 `/hvac/voiceControlDialogues/`、`/smartphoneintegration/smartphoneIntegrationSessions/`、`/androidcontrol/mflKeyEvents/`、`/androidcontrol/entertainmentInfos/`；新增安卓媒体、暂停/继续状态保护、语音接口 404 回退直控测试；全部通过。
- 更新 `src/rsi.go`（androidcontrol 服务注册名别名）、`src/main.go`（自检）、`manifest.json`、`README.md`（每条口令→接口对照表）、`run.sh` 注释。
- 重新编译 ARM64 静态二进制 `bin/voice-expand`；新包 `IDBOSS-ID4-语音扩展包-0.2.0.tar.gz`，不覆盖 0.1.0。

**未完成 / 待实车**
- 车机热点仍连不上，未推车、未实车验证任何口令；以上接口来自 3001 原厂文件，真车 ECU 是否全部接受、`mflKeyEvents` 时间戳单位是否毫秒，需上车跑 `/selftest` 并每类说一句确认。
- 未上架仓库 `index.json`，等实车验收后再标 verified。

## 0.1.0（2026-12-30）

**问题**
原厂语音只有一部分车控能真正执行，上一版语音方案只做了遮阳帘开/关两条；歌曲上一首/下一首、播放/暂停、HUD 歌词、音量、风量、座椅/方向盘加热、空调除雾等要么没接，要么原厂只回一句「暂不支持」，需要用户逐条上车试。

**解决了什么**
- 写成独立 Go 常驻程序 `voice-expand`：轮询原厂 `engine2dm` 最终结果，按规则表匹配并直接调本机 RSI/HUD 接口执行，不抢麦克风、不改原厂语音/TTS/文件、不重启车机。
- 39 条规则覆盖：遮阳帘（开/关/半开/百分比）、媒体（下一首/上一首/暂停/播放/继续）、HUD 歌词（开/关/亮/暗/最亮/自动）、音量（口语大小/静音/取消静音/绝对值/百分比）、风量（档位/大点/小点）、主副驾/全车座椅加热（开关/1~3 档）、方向盘加热（开关/1~3 档）、空调（A/C、自动、内循环/外循环、前挡除雾、后窗除霜、最大除霜）。
- 控件全部动态读实车 RSI（window / smartphoneintegration / audiomanagement / hvac），不写死 UUID；遮阳帘保留实车已知 UUID 和 `rsi-send` 兜底；除雾按 3001 实车缺失字段自动改用「除雾」开关，后窗/最大除霜缺接口时如实报错。
- 防重复：同一句 1.5 秒去重、每规则独立冷却、启动先吞旧消息、同一条消息驻留 2 分钟内不重放；原厂 20009 已接管时音量等放行，歌词/遮阳帘始终兜底；下一首/上一首即使原厂 51000 宣称成功也由本插件发媒体键。
- 离线端到端测试（假 RSI/HUD/空调/音频/手机集成）全部通过：39 条规则匹配、遮阳帘 0/100、媒体 next/prev/pause、HUD 开关/亮度、音量增减/绝对值/百分比/取消静音、风量、座椅、方向盘、A/C/内循环/除雾、原厂放行、去重、HTTP `/simulate`、自检。

**本次更新了什么**
- 新增 `bin/voice-expand`（ARM64 静态二进制，6MB）、`rules.json`（39 条）、`manifest.json`、`run.sh`、`cleanup.sh`、`README.md`、`CHANGELOG.md`。
- 新增本机诊断口 `127.0.0.1:47700`：`/health`、`/selftest`、`/state`，POST `/simulate` 支持只匹配或真执行。
- 修复：sds 地址实际校验并缓存、失败清缓存回退 49670；端口同步占用防双实例；同一消息驻留不再过期重放。
- 新包 `IDBOSS-ID4-语音扩展包-0.1.0.tar.gz`，不覆盖旧包。

**未完成 / 待实车**
- 本轮车机热点不通，未推车、未实车验证：遮阳帘写入、媒体按键、HUD 8100 亮度、空调/座椅/方向盘写入都需要上车跑 `/selftest` 和真口令确认。
- 未上架仓库 `index.json`，等实车验收后再标 verified 上架。
