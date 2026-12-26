# IDBOSS 语音扩展包 `voice-expand` 0.2.0

> 状态：**代码与包已就绪，尚未上车实测**。适用 ID.4 CROZZ / 固件 3001 / HCN1.1.153。
> 旁听原厂语音识别原文，命中口令后由插件执行；不抢麦克风、不改原厂词表、不重启车机。

## 能说什么（通俗口令）

唤醒方式：先用 **「你好大众」** 唤醒原厂语音，再说下面的话。连接 CarLife 时不要按方向盘语音键（可能唤起手机语音助手，车机原厂就听不到）。

### 1. HUD 歌词

| 说什么 | 动作 |
|---|---|
| 打开歌词 / 显示歌词 / 把歌词打开吧 / 歌词放出来 | 开歌词 |
| 关闭歌词 / 把歌词关了吧 / 别显示歌词了 / 隐藏歌词 | 关歌词 |
| 歌词亮一点 / 歌词太暗 / 歌词看不清 / 歌词太淡 | 亮度 +32（最高 255） |
| 歌词暗一点 / 歌词太亮 / 歌词刺眼 / 歌词字太亮 | 亮度 -32（最低 0） |
| 歌词自动亮度 / 歌词恢复自动 | 恢复自动亮度 |
| 歌词最亮 / 歌词最暗 | 255 / 0 |

### 2. 遮阳帘

| 说什么 | 动作 |
|---|---|
| 打开遮阳帘 / 把帘子打开 / 拉开遮阳帘 / 把天窗帘打开 | 打开（优先 `rsi-send /window/sunblinds car_sunblind_open`，失败走 window/motionControls=100） |
| 关闭遮阳帘 / 把帘子关上 / 拉上遮阳帘 / 太晒了 / 晒死了 / 光太强了 | 关闭（优先 `car_sunblind_close`，失败走 target=0） |
| 遮阳帘开一半 / 遮阳帘半开 / 帘子开一半 / 天窗帘一半 | 开到 50% |

### 3. 音乐

| 说什么 | 动作 |
|---|---|
| 下一首 / 换一首 / 切歌 / 换首歌 / 不想听这首 | `smartphoneintegration/keyEvents` → skipNext |
| 上一首 / 上一曲 / 前一首 / 回到上一首 | skipPrevious |
| 暂停 / 暂停播放 / 暂停音乐 / 别放了 | pause |
| 继续播放 / 接着放 / 恢复播放 / 继续放歌 | play |

### 4. 音量

| 说什么 | 动作 |
|---|---|
| 太吵了 / 吵死了 / 声音太大了 / 声音有点大 | 音量 -2 |
| 听不清 / 听不见 / 声音太小了 / 声音不够大 | 音量 +2 |
| 静音 / 关闭声音 / 把声音关掉 | 静音 |
| 取消静音 / 打开声音 / 恢复声音 | 取消静音 |

### 5. 空调 / 除雾 / 座椅 / 方向盘 / 氛围灯

| 说什么 | 动作 |
|---|---|
| 打开空调 / 开空调 / 开启空调 | A/C 开 |
| 关闭空调 / 关空调 / 把空调关了 | A/C 关 |
| 空调调到 22 度 / 温度 24 度 / 温度调到 26 度（16–30 度） | 主驾分区温度设为该度数 |
| 前挡除雾 / 前面起雾了 / 前挡看不清了 | 前风窗加热开 |
| 关闭前挡除雾 / 关掉前挡除雾 | 前风窗加热关 |
| 后窗加热 / 后窗除霜 / 后挡起雾了 | 后窗加热开 |
| 关闭后窗加热 / 关掉后窗除霜 | 后窗加热关 |
| 前挡最大除雾 / 全车除雾 / 前挡风玻璃完全看不清了 | 最大除雾开 |
| 关闭最大除雾 | 最大除雾关 |
| 打开内循环 / 开内循环 / 内循环 | 内循环开 |
| 关闭内循环 / 外循环 / 打开外循环 | 内循环关（外循环） |
| 方向盘冻手 / 打开方向盘加热 / 方向盘加热 | 方向盘加热开 |
| 关闭方向盘加热 / 方向盘加热关掉 | 方向盘加热关 |
| 座椅加热 / 打开座椅加热 / 关闭座椅加热 | 主驾座椅加热开 / 关 |
| 主驾座椅加热一档 / 座椅加热二档 / 副驾座椅加热三档（1–3 档） | 对应座椅加热档位（档位为 0 视为关） |
| 座椅通风 / 关闭座椅通风 / 座椅通风三档 / 副驾座椅通风二档 | 座椅通风开 / 关 / 档位 |
| 打开氛围灯 / 开氛围灯 / 氛围灯亮起来 | 氛围灯开 |
| 关闭氛围灯 / 关氛围灯 / 氛围灯灭了 | 氛围灯关 |

## 运行逻辑

1. 优先用 `/lge/app_ro/bin/rsi-subscribe --interval 500 --autoSubscribe --pretty /sdsandroid/engine2dm` 订阅原厂识别事件；启动后 1.2 秒内的首帧快照丢弃，避免误执行旧口令。
2. `rsi-subscribe` 不存在或退出时，自动降级为轮询：从 `http://[::1]:80/?name=sds` 查 sds 服务地址，再轮询 `/sdsandroid/engine2dm/`（120ms 一次，文本变了才处理）。
3. 解析任意嵌套层里的 `normal_text`（逐层解 `engineToDM` / `Msg` 的 JSON 字符串）。
4. 350ms 防抖 + 2 秒同文本冷却；先走动态规则（座椅档位、空调具体温度），再走规则表精确/包含匹配，最后才做相似度匹配（≥0.72 且长度差 ≤2），低于阈值不执行。
5. 歌词调 `127.0.0.1:8100` 的 `hud_daemon`；其余功能走车机本机 RSI HTTP 服务（注册表 `http://[::1]:80`，自动找 hvac/window/smartphoneintegration/audiomanagement/AmbientLight），不启动/不重启原厂 HMI。

## 目录

```
voice-expand-0.2.0/
├── manifest.json        IDBoss 插件清单（id=voice-expand, name=IDBOSS 语音扩展包, 0.2.0）
├── run.sh               入口：前台跑 bin/voice-expand
├── cleanup.sh           停守护（按 pidfile 精确停）
├── config/rules.json    口令规则表（改词不用重编）
├── bin/voice-expand     aarch64 静态 Go 二进制
├── src/                 Go 源码（main.go / actions.go / rsi.go / main_test.go / go.mod）
└── README.md
```

## 本地调试接口

守护监听 `127.0.0.1:8102`：

- `GET /state`：最近 30 条识别记录、最后一条动作、HUD 当前状态。
- `GET /test?text=歌词亮一点`：不走语音，直接走匹配+执行，用来核对规则或动作。
- 日志：`${PLUGIN_DATA_DIR:-$PLUGIN_DIR/data}/voice-expand.log`。

## 安装、验证、卸载

```sh
# 上传包（在电脑上，车机 IP 按实际改）
scp -i ~/.ssh/id4_ed25519 packages/voice-expand-0.2.0.tar.gz root@10.173.189.1:/tmp/

# 车机上解包到插件目录
mkdir -p /data/idboss/plugins/voice-expand
tar -xzf /tmp/voice-expand-0.2.0.tar.gz -C /data/idboss/plugins/voice-expand --strip-components=1

# 用 IDBoss 命令启用并自启（命令名以车机实际为准）
idboss enable voice-expand   # 或 idboss on voice-expand
idboss start voice-expand
idboss status voice-expand

# 只读验收
curl -s http://127.0.0.1:8102/state | head -40
curl -s 'http://127.0.0.1:8102/test?text=下一首'
curl -s 'http://127.0.0.1:8102/test?text=歌词亮一点'
tail -n 30 /data/idboss/plugins/voice-expand/data/voice-expand.log
```

卸载：`idboss stop voice-expand && idboss off voice-expand`，再删 `/data/idboss/plugins/voice-expand`；不要动 `hud-lyric-sync` 本体。

## 避坑（必读）

1. **必须用「你好大众」唤醒原厂语音**。连了 CarLife 时方向盘语音键或手机会话可能唤起手机语音助手，那就听不到车机原厂 `normal_text`。
2. 原厂语音识别**原文**才是输入；先在日志里看到 `text="..."` 行，说明插件听到原厂识别结果了。没这行就查唤醒方式，不是规则问题。
3. **原厂还会自己答的短语可能重复执行**：比如原厂本来就认「下一首」时它可能先回一句“暂不支持”再由我们执行；原厂若也认「声音大一点」之类标准说法，本插件不抢（本插件用的是「太吵了/听不清/声音太大了/声音太小了」这类口语）。加新词时避开原厂已经能直接执行的标准说法，尤其是会累加的动作（音量加减、温度加减）。
4. 本插件所有开关类动作都是**明确设开/设关**，不是 toggle；重复说两遍不会反向。但「座椅加热档位」会先把加热状态设 on 再写档位。
5. 动态温度只认 16–30 度，带「风量/风速/风挡」的句子直接放行给原厂；座椅档位只认 1–5 档和中文一~五档。
6. 遮阳帘优先用原厂 `rsi-send /window/sunblinds car_sunblind_open|close`；`rsi-send` 不在或返回失败才走 window/motionControls 写 `targetValue`（100/0/50）。`遮阳帘开一半` 只能走 motionControls=50。
7. 不要改成抢 `/dev/csr` 麦克风、不要改原厂词表/NLU、不要走 Android `adb logcat` 当插件依赖、不要依赖 8098 代理（该代理不保证在跑）。
8. `rsi-subscribe` 在 3001 上是否可执行未实测；不可执行会自动降级轮询，但轮询无法识别「连续两次说同一句」的第二次；若发现同一句第二次没反应，优先查 `rsi-subscribe`。
9. 氛围灯服务名在不同固件可能是 `AmbientLight` 或 `lighting`，代码里已两种都试；空调/车窗/媒体/音量同理走 80 端口服务注册表自动找地址，找不到会返回 `err` 并写日志，不会假装成功。
10. 安装包已含 aarch64 静态二进制；换词只改 `config/rules.json` 后重启插件，用 `file bin/voice-expand` 确认是 `ARM aarch64`。
11. 不重启车机、不 `systemctl restart vw-hmi`、不动原厂服务；本插件只读原厂 RSI 数据、只写对应功能元素和 8100 歌词接口。
