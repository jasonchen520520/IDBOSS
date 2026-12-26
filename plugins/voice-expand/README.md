# IDBOSS 语音扩展包 `voice-expand` 0.1.0

> 状态：**代码与包已就绪，尚未上车实测**。适用 ID.4 CROZZ / 固件 3001 / HCN1.1.153。
> 首版只做一件事：用车机语音控制 AR-HUD 歌词的开关与亮度。

## 干什么

车机原厂语音助手仍然照常工作（唤醒词「你好大众」），本插件**不抢麦克风、不改原厂词表**，只旁听原厂语音识别结果（`/sdsandroid/engine2dm` 里的 `normal_text`）。命中歌词口令后，直接调用 `hud_daemon` 的 `http://127.0.0.1:8100` 接口：

| 说 | 动作 | 实际调用 |
|---|---|---|
| 打开歌词 / 显示歌词 / 把歌词打开 | 开歌词 | `POST /on` |
| 关闭歌词 / 关歌词 / 把歌词关掉 | 关歌词 | `POST /off` |
| 歌词亮一点 / 歌词太暗 / 把歌词调亮 | 当前亮度 +32（最高 255） | 先 `GET /state` 读 `effective`，再 `POST /level?level=N` |
| 歌词暗一点 / 歌词太亮 / 歌词刺眼 | 当前亮度 -32（最低 0） | 同上 |
| 歌词自动亮度 / 歌词恢复自动 | 恢复自动亮度 | `POST /level?level=auto` |
| 歌词最亮 | 255 | `POST /level?level=255` |
| 歌词最暗 | 0 | `POST /level?level=0` |

没带「歌词」两个字的屏幕亮度、音量、空调等说法不会被本插件接管，继续由原厂处理。

## 安装前提

1. 车机已开 SSH 并装有 IDBoss 插件底座（`/data/idboss/plugins/`，控制台 `http://<车机IP>:8091`）。
2. 已装并启用 `IDBOSS HUD 同步红绿灯倒计时`（`hud-lyric-sync`），确认 `hud_daemon` 在跑、`http://127.0.0.1:8100/state` 能返回 JSON。
3. 车机固件 3001 / HCN1.1.153；其他固件接口路径不同，别装。
4. 不需要电脑常连；上车后说「你好大众」唤醒原厂语音再说口令。

## 目录

```
voice-expand-0.1.0/
├── manifest.json        IDBoss 插件清单（id=voice-expand, name=IDBOSS 语音扩展包, 0.1.0）
├── run.sh               入口：前台跑 bin/voice-expand
├── cleanup.sh           停守护（按 pidfile 精确停）
├── config/rules.json    口令规则表（改词不用重编）
├── bin/voice-expand     aarch64 静态 Go 二进制
├── src/                 Go 源码（main.go / main_test.go / go.mod）
└── README.md
```

## 运行逻辑

1. 优先用 `/lge/app_ro/bin/rsi-subscribe --interval 500 --autoSubscribe --pretty /sdsandroid/engine2dm` 订阅事件流；启动后 1.2 秒内的首帧快照丢弃，避免一启动就误执行旧口令。
2. `rsi-subscribe` 不存在或退出时，自动降级为轮询：从 `http://[::1]:80/?name=sds` 查 sds 服务地址，再轮询 `/sdsandroid/engine2dm/`（120ms 一次，文本变了才处理）。
3. 解析任意嵌套层里的 `normal_text`（逐层解 `engineToDM` / `Msg` 的 JSON 字符串）。
4. 350ms 防抖 + 2 秒同文本冷却；先精确/包含匹配，找不到再做相似度匹配（≥0.72 且长度差 ≤2），低于阈值不执行。
5. 只调用本机 8100，不启动/不重启原厂 HMI，不碰车机系统服务。

## 本地调试接口

守护监听 `127.0.0.1:8102`：

- `GET /state`：最近 30 条识别记录、最后一条动作、HUD 当前状态。
- `GET /test?text=歌词亮一点`：不走语音，直接走匹配+执行，用来核对规则或 HUD 动作。
- 日志：`${PLUGIN_DATA_DIR:-$PLUGIN_DIR/data}/voice-expand.log`。

## 安装、验证、卸载

```sh
# 上传包（在电脑上，车机 IP 按实际改）
scp -i ~/.ssh/id4_ed25519 packages/voice-expand-0.1.0.tar.gz root@10.173.189.1:/tmp/

# 车机上解包到插件目录
mkdir -p /data/idboss/plugins/voice-expand
tar -xzf /tmp/voice-expand-0.1.0.tar.gz -C /data/idboss/plugins/voice-expand --strip-components=1

# 用 IDBoss 命令启用并自启（命令名以车机实际为准，通常是 idboss）
idboss enable voice-expand   # 或 idboss on voice-expand
idboss start voice-expand
idboss status voice-expand

# 只读验收
curl -s http://127.0.0.1:8102/state | head -40
curl -s 'http://127.0.0.1:8102/test?text=歌词亮一点'
tail -n 30 /data/idboss/plugins/voice-expand/data/voice-expand.log
```

卸载：`idboss stop voice-expand && idboss off voice-expand`，再删 `/data/idboss/plugins/voice-expand`；不要动 `hud-lyric-sync` 本体。

## 避坑（必读）

1. **必须用「你好大众」唤醒原厂语音**。连了 CarLife 时方向盘语音键或手机会话可能唤起手机语音助手，那就听不到车机原厂的 `normal_text`；先实车确认用「你好大众」能触发。
2. 原厂语音识别**原文**才是输入；如果 3001 当前版本对「歌词」类口令在识别层就截断/不送 `/sdsandroid/engine2dm`，插件收不到——先用 `tail -f /data/idboss/plugins/voice-expand/data/voice-expand.log` 看有没有 `text="..."` 行判断。
3. 亮度所有口令都带「歌词」两字，避免和原厂「屏幕亮一点 / 音量小点」撞车；加新词时保持这个原则。
4. 不要改成抢 `/dev/csr` 麦克风、不要改原厂词表/NLU、不要走 Android `adb logcat` 当插件依赖、不要依赖 8098 代理（该代理不保证在跑）。
5. `rsi-subscribe` 在 3001 上是否可执行未实测；不可执行会自动降级轮询，但轮询无法识别「连续两次说同一句」的第二次，且轮询延迟约百毫秒级；若实测发现说同一句第二次没反应，优先查 `rsi-subscribe` 而不是加高频刷帧。
6. 首版没做「遮阳帘 / 上一首下一首 / 空调」；规则表虽然可扩展，但执行接口要单独核对（`/window/motionControls/<id>`、`/smartphoneintegration/keyEvents`），没实测前不要写进规则表。
7. 安装包已含 aarch64 静态二进制；换词只改 `config/rules.json` 后重启插件，不要拿 x86 机器编错架构（用 `file bin/voice-expand` 确认 `ARM aarch64`）。
8. 不重启车机、不 `systemctl restart vw-hmi`、不动原厂服务；本插件只读原厂 RSI 数据、只写 8100 自己的守护接口。
