# 歌词上 HUD：四条路径在这台车上的真实结论

> 怎么落地见 `HUD歌词怎么解决.md`（探针 `/probe` `/call` + 三条路）。

## 一句话
**不通。这台车的 HUD 没有媒体槽、也没有自由文本入口，四个路径的前提都不成立。**

## 证据：HUD 能显示什么，是写死的枚举
把 3001 整包里的 HUD 显示区类逐个拆开，槽位就这么几个（含 `isXxx` 布尔开关）：

- `HUDDisplaySection1`：navigation、additionalNavigation、speed、trafficSign、gearIndication、fasScreen、fasStatusIcon、gForce
- `HUDDisplaySection2`：telephone、sds、temperature、lapTimer、pitchAngle、rollAngle?、shiftIndicator、tireAngle、trackInfo
- `HUDDisplaySection3`：trafficLightAssistant、junctionAssistant、curveAssistant、boostAssist、hdc、heightIndication、sportResponse、rollAngle
- `HUDDisplaySection4`：compass、nightvision、revolution、warnings
- `HUDCollectiveTopics`：acc、gra、hca、rgi、roadsign、speedLimiter、navInfoInHUD、nightvision、efficiencyAssist
- `HUDContent`：speed、navInfo、telephone、sds、warning、roadsign、speedLimiter、acc、gra、hca、rgi、nightvision、driverAssistance…

**没有任何 media / music / title / artist / lyric / text 槽位。**

## AR-HUD 的接口也只有开关和亮度
`CarBaseServiceArHudCNSAPI` 的全部请求只有 `setArHudState`；属性只有 `ArHudActivated`、`ArHudCurrentBrightness`、`ArHudCurrentMode`、`ArHudFunctionState`、`DisplayContentCurrent`（枚举）。没有写文本的方法。

## 四条路径逐条判定
| 路径 | 前提 | 这台车 |
|---|---|---|
| A 复用原厂媒体投射 | HUD 能显示歌名 → 把歌词塞进同字段 | 前提不成立：HUD 根本没有媒体字段，歌名也不上 HUD |
| B Hook 歌词 View | 中控歌词在某个 View → hook 后转 HUD | 无 Android/Xposed；且 HUD 侧没有接收文本的接口，转过去也没处显示 |
| C 伪造 MediaSession | Android 媒体生态 + HUD 读 metadata | 无 Android 媒体栈；HUD 不读媒体字段 |
| D 直接调 HUD 服务 | HUD 服务有写文本的方法 | 服务只有 `setArHudState`，写不了文本 |

## 真正能做歌词的地方
- **中控**：我们自己的插件用原厂 `TextArea` 自绘，滚动、截断都好控，这是唯一稳的路
- **仪表/HUD**：`DCMainItems`/`HUDDisplaySection*` 都是固定槽位，写进去会显示成"电话名""语音文本"这类语义错误的内容，长度和刷新也由原厂限死，不建议

## 还想试的话，只剩一条实验
车上先确认 `telephone` 槽是否接受任意字符串（DSI `HUDDisplaySection2.telephone`）。如果能塞任意文本，可以当"单行滚动屏"用，但那是拿电话槽当歌词板，语义错、长度短、随时可能被原厂电话事件冲掉。
**建议不做。**
