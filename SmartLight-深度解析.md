# SmartLight 0.5.5 深度解析

> 包已下载并校验：sha256 `c77ec4eb…c2cf0e`，与官方公布值逐位一致。
> 本地留档：`车机插件框架/第三方包/smartlight-agl-0.5.5.tar.gz`

## 一、它是什么

一个 Go 写的 ARM64 静态二进制（6.5MB，已 strip），外面套四个小文件：

| 文件 | 干什么 |
|---|---|
| manifest.json | 声明：id、type=daemon、entrypoint=run.sh、restart=never |
| config.json | 关键配置，见下节 |
| run.sh | 一行：`./smartlight-agl --config config.json carplay --state-dir data/requests --recover-state` |
| cleanup.sh | 退出时把没回收的灯效请求一条条撤掉，再删状态文件 |

注意 `run.sh` 里的子命令是 **carplay**。这就是它只对 CarPlay（以及"伪装成 CarPlay 上下文的 CarLife"）有效的原因。

## 二、全文最重要的两个地址

`config.json` 默认值：

```
"base":          "http://[fd53:7cb8:383:3::73]:49520/smartlight/"
"nav-registry":  "http://[::1]:80"
```

- **`nav-registry` = 本机 80 端口**：导航数据的注册中心。二进制里挖出实际请求是 **`GET /?name=simplenavigation`**。
- **`base` = 49520 端口**：灯效控制出口，二进制里挖出实际路径是 **`/smartlight/auto`**，用 POST 提交请求。

一句话：**它从本机 80 端口问"导航服务在哪"，然后按导航方向往 49520 端口下指令，让灯带亮。**

## 三、它到底读了哪些字段（从二进制字符串里挖出来的）

导航那边：

| 字段 | 含义 |
|---|---|
| `maneuvers` / `currentManeuverURI` | 当前机动（转弯）列表 / 当前该走哪一个 |
| `Direction` / `DirectionType` / `TurnDirection` | 左还是右 |
| `Distance` / `json:"direction,omitempty"` | 离这个转弯还有多远 |
| `stage` | 阶段；只有 `"execute"` 才算"即将转弯"，其它值一律跳过 |
| `speed_kph` | 车速，用来算提前量 |
| `isRouteGuidanceActive` / `isActivated` | 导航是不是真在指路 |
| `queue_uri` / `purpose_uri` / `resource` | 请求排队地址、用途地址、资源 id |

## 四、它的算盘怎么打

- `interval` 2 秒问一次；`hold` 3 秒；`max-duration` 15 秒（提前和临转各一个窗口）
- **跟随阶段**：取最近 3 次连续有效车速，平均后向下取整到 10 km/h 档
  - ≤90 km/h：提前 20 秒；>90 km/h：提前 30 秒
  - 距离锁在 50–2000 米；没车速就固定 150 米
- **临转阶段**：导航明确上报 `stage: "execute"` 才触发，缺字段就跳过这一轮
- 方向反了：先撤掉上一方向的请求，再发新的

## 五、背后那套东西叫 VIWI

这个是关键。**VIWI = Volkswagen Infotainment Web Interface**，大众自己的 HTTP 服务树：

- 每个对象一个 URI，层级最多三层：`/服务/资源/元素/`
- 支持 get（读一次）和 subscribe（订阅，有变化就推）
- 消息都是 JSON
- 例：`/car/doors/<uuid>`

**所以车机不是"黑盒"，它把导航、车辆状态这些东西用 HTTP 挂在本地端口上。** 仪表上的转向箭头、灯带的转向流水，都是某个进程从这棵树上读出来再画的。

## 六、对我们的意义（三条）

1. **转向数据不用碰 CAN、不用逆向内核**。明天 curl 一下本机 80 端口，能返回数据就说明这棵树在，转向方向 + 距离 + 车速全在里面。拿到就能自己画 HUD 箭头。
2. **红绿灯倒计时如果也在同一棵树里**（导航数据通常一起给），那就一次全拿到。要明天实测看返回里有没有。
3. **灯带（ID.Light）有一个干净的 HTTP 控制口**。也就是说"让灯带变个颜色"这类事，理论上不用抢原厂，走正规接口就行——但原厂在用，只能读不能抢。

## 七、明天最先跑这三条（车上）

```
curl -s "http://[::1]:80/?name=simplenavigation"
curl -s "http://[::1]:80/?name=simplenavigation" | head -c 2000
curl -s "http://[fd53:7cb8:383:3::73]:49520/smartlight/auto"
```

判读：

- 第一条有返回 → 导航服务树存在，位置就对了
- 第二条返回里出现 direction / distance / stage / speed → 数据全在，能直接拿
- 第三条有返回 → 灯效控制口在，能看它长什么样（只 GET，不乱 POST）

如果 80 端口不通，就把 `netstat -tlnp | grep -E ":80 |:49520"` 跑一遍，看真实端口，再按 VIWI 的 `/?name=` 问一遍。

## 八、出处

- 包：https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases/tag/smartlight-agl-v0.5.5
- 作者：白月秋见心（https://github.com/NullYing）
- VIWI 协议说明（AGL 官方）：https://gitlab.com/automotivegradelinux/apps/agl-service-can-high-level-viwi/-/blob/10.0.2/docs/1-Architecture.md
