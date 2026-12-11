# 车机 VIWI 接口清单（ID.4 / ICAS3）

> 结论先说：**车机把整台车的状态挂在一套叫 VIWI 的网页接口上，而且它会自己报家底。** 不用逆向、不用拆固件、不用碰 CAN，一个 curl 就能把树摸完。

---

## 一、SmartLight 到底用的是谁的数据

三段链路，各归各，别混：

| 环节 | 谁 | 证据 |
|---|---|---|
| 数据从哪来 | **手机导航**（CarPlay 为主） | `run.sh` 子命令就叫 `carplay`；README 明写"适用于能向仪表盘提供兼容导航数据的 CarPlay" |
| 数据在谁手上 | **车机**（注册成 VIWI 服务） | 插件去 `http://[::1]:80` 问 `GET /?name=simplenavigation`，是本机地址，走不出车机 |
| 谁执行动作 | **车机**（ID.Light 在 5F 区） | 插件往 `49520/smartlight/auto` 发请求 |

**决定性一句**：README 里写"如果导航只显示在中控屏，没有同步到仪表盘，插件无法据此联动"。说明它吃的不是中控屏那路，是**专门投给仪表的那路导航数据**——车机把手机送来的仪表导航（Apple 那套 IPC 数据）转成 VIWI 资源，插件再去读。

**CarLife 呢？** README 说"CarLife 需向仪表盘提供导航箭头，并**通过兼容的 `appleCarPlay` 上下文**提供数据"。翻译：CarLife 得能冒充 CarPlay 那套仪表数据才管用，冒充不了就白搭。

**那车机自带导航（车上的高德）行不行？** 没说。作者只测了手机那两种。这条要明天实测才知道，不猜。

---

## 二、作者是怎么找到这些接口的

**他没逆向。** 因为 VIWI 是大众自己交给 W3C 的公开规范，2016 年就公开了：<RichMediaReference>["https://www.w3.org/Submission/viwi-service-car/"]</RichMediaReference>

更省事的是，这套服务**自描述**，四步就能把整棵树摸干净：

```bash
curl http://车机:端口/                              # ① 列出所有服务（注册表）
curl "http://车机:端口/?name=simplenavigation"       # ② 按名字查某个服务，返回它的地址
curl http://车机:端口/<服务>/                         # ③ 列出这服务下所有资源
curl http://车机:端口/<服务>/$spec                    # ④ 让它自己交出字段格式
```

规范原话：*"服务注册表"* 就是根路径 GET；*"客户端可以从根接口开始探索，会返回所有可用服务的列表"*；*`$spec` 会按规范吐出该服务自己的 schema*。<RichMediaReference>["https://www.w3.org/Submission/viwi-protocol/"]</RichMediaReference>

有个老外在论坛上说得很直白："**它总是老老实实把全部端点返回给你，根本不用猜路径**"。<RichMediaReference>["https://www.goingelectric.de/forum/viewtopic.php?lang=en&t=98496"]</RichMediaReference>

所以白月秋见心的做法大概率就是：拿到车机 shell → `netstat` 看哪个端口在听 → curl 一下 → 树全出来了 → 挑 `simplenavigation` 和 `smartlight` 两个用。

---

## 三、车机上有哪些接口（已知的）

### 已确认存在（从插件二进制的地址和路径反查出来的）

| 接口 | 干什么 | 用法 |
|---|---|---|
| `?:80/?name=simplenavigation` | 导航注册表，查仪表导航服务 | GET |
| `simplenavigation` 服务里的 `maneuvers` | 当前转弯列表 | GET |
| `currentManeuverURI` / `Direction` / `Distance` / `stage` | 当前该转哪、多远、到哪一步 | GET |
| `?:49520/smartlight/auto` | ID.Light 灯效控制 | GET 看 / POST 下单 |

### 规范里有、车上待验（`/car/` 服务树）

| 资源 | 关键字段 | 对我们有什么用 |
|---|---|---|
| `/car/drivingstates/` | `vehicleSpeed`、`blinkingState`(off/left/right/left_right)、`wheelAngle`、`accIsActive`、`driverIsBraking`、`brakePressure` | **转向灯状态直接能读**——打右灯就给 360 出画面，不用碰 CAN；车速能做红绿灯提前量 |
| `/car/batteries/` | `soc`、`currentVoltage`、`capacity` | 电量、续航上 HUD |
| `/car/ranges/` | `value` + 单位 | 剩余续航 |
| `/car/consumptions/` | 百公里电耗等 | 就是中控侧栏那个 16.6 kWh/100km |
| `/car/environments/` | `darkness`、`lightIntensity`、`outsideTemperature`、`rainLevel` | **昼夜自动切换主题**（darkness=true 就是晚上）；下雨检测 |
| `/car/doors/` | 门开合 | 开门提醒 |
| `/car/gearboxes/` | `gearTransmissionMode`（P/R/N/D） | 挂倒挡 → 出 360 |
| `/car/distances/` | 小计里程、平均车速、时长 | 行程统计 |
| `/car/times/` | 车机时间、时区 | 对齐时间戳 |
| `/car/info/` | VIN、车型、12V 电压、方向盘左右 | 车型适配 |
| `/car/services/` | 保养剩余里程/天数 | 保养提醒 |

还有一条：规范里举例写 `POST /dashboard/decoration/ {"color":"blue"}` —— **仪表盘装饰灯**这类资源本来就设计成可写的，说明"改氛围灯颜色"在协议层面是正规操作。

---

## 四、这三块屏怎么接

| 需求 | 数据源 | 结论 |
|---|---|---|
| 红绿灯倒计时上 HUD/仪表 | 看 `simplenavigation` 返回里有没有倒计时字段；没有就看车机导航那边 | 明天一条 curl 定生死 |
| 歌词上 HUD/仪表 | 车机原生媒体界面已有歌词（`/media` 那棵树里应该有 `currentTrack`/`lyrics`） | 走 VIWI 读，别再想着拦蓝牙 |
| 转向灯触发 360 | `/car/drivingstates/` 的 `blinkingState` | 有这个就成，没有才退回 CAN |

**一句话**：所有东西都在同一棵树上，读一次全会。

---

## 五、明天上车就跑这几条

```bash
# 1. 看有哪些端口在听
netstat -tlnp | grep LISTEN

# 2. 从根上把服务列表拉出来（这一步最关键）
curl -s "http://127.0.0.1:<端口>/"
curl -s "http://[::1]:80/"

# 3. 查导航服务
curl -s "http://[::1]:80/?name=simplenavigation"

# 4. 看车的状态（转向灯、车速、挡位、昼夜）
curl -s "http://127.0.0.1:<端口>/car/drivingstates/"

# 5. 看灯带
curl -s "http://[fd53:7cb8:383:3::73]:49520/smartlight/auto"
```

判读：第 2 条有 JSON 回来 → 整棵树到手，后面全是顺着 `uri` 点。第 4 条有 `blinkingState` → 转向灯不用碰 CAN。

---

## 六、出处

- VIWI 协议规范（W3C，2019）：https://www.w3.org/Submission/viwi-protocol/
- VIWI 车辆服务定义（W3C，2016，作者 VW）：https://www.w3.org/Submission/viwi-service-car/
- AGL 的 VIWI binding 架构说明：https://gitlab.com/automotivegradelinux/apps/agl-service-can-high-level-viwi/-/blob/10.0.2/docs/1-Architecture.md
- 大众官方演讲确认 ICAS 用 Viwi（RESTful + JSON + HTTP + TLS）：https://m.gasgoo.com/news/70270414.html
- SmartLight 包：https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases/tag/smartlight-agl-v0.5.5
