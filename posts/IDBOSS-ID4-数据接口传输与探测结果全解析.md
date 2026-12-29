# IDBOSS ID4 数据接口传输与探测结果全解析

## 一句话结论

车机对外提供的不是一套“万能 HTTP 接口”，而是**多端口、多地址、多协议的组合**：80 端口是服务注册表，49xxx 多是座舱服务，29xxx/1337/30001 是车辆与导航服务，49533 是手机互联，49253 是音频，49611 是输入；另有 SSH 22、ADB 转发 5555、DLT 3490、DoIP 13400。本次做了 **167 次接口探测，只有 51 次返回 200，35 次是 202 空响应**，不能把“有响应”都算“有数据”。

## 一、协议和入口分层

| 层级 | 端口/协议 | 作用 | 本次状态 |
|---|---|---|---|
| 服务注册表 | 80 HTTP | 按名称查服务、端口、版本、URI | 可读，返回全量服务列表 |
| 座舱 RSI HTTP | 49207/49253/49525/49530/49533/49600/49611/49666 | 空调灯光车身、音频、车辆动态、电话、手机互联、显示、输入、泊车 | 部分成功、部分 404 |
| 车辆服务 | 297xx、1337、30001 | 行程、保养、温度、显示车速、导航、定位 | 可通过车辆 IPv6 读 |
| HUD/显示控制 | 49513、49571、49600 | HUD、显示控制、显示管理 | 服务已注册 |
| 日志 | 3490 DLT | DLT 日志守护进程 | 监听 |
| 诊断 | 13400 DoIP | 网关诊断入口 | `vector-sip` 监听，未读 UDS |
| 调试 | 22 SSH | 主机 shell | 可用 |
| 安卓调试 | 5555 | `socat` 转发到安卓 ADB | 监听 |
| 车机互联 | 7000/13337 | CarPlay、蓝牙应用 | 监听 |

## 二、167 次探测结果

| 返回码 | 次数 | 含义 | 能不能用 |
|---|---:|---|---|
| 200 | 51 | 有 JSON 数据 | 能用，需继续核对字段 |
| 202 | 35 | 已接受但返回空，常见于 `/car/...` 路径 | **不能当有效数据** |
| 000 | 31 | 超时或无连接 | 端口/路径不通 |
| 404 | 27 | 路径不存在 | 服务在，路径不对 |
| 400 | 23 | URI 不合法，常见于盲区、转向、刹车探测 | 不能当“没有这个功能”的唯一证据 |

本次还生成了 62 个原始接口段，包含服务根、子资源、列表和单对象。所有探测均为只读 `GET`，没有发写命令。

## 三、主要端口和已验证路径

| 端口 | 服务 | 已验证/已确认 | 注意 |
|---:|---|---|---|
| 80 | 服务注册表 | `/` 返回服务列表 | `/car/...` 大多无有效数据 |
| 1337 | 原厂导航 | 导航资源可读 | 导航与手机互联导航要分开 |
| 49513 | HUD | `HeadUpDisplay` 服务已注册 | 歌词走注入层，不是它直接写 |
| 49520 | 灯带 | `smartlight` 资源存在 | 部分地址/路径返回空，需在车辆 IPv6 上访问 |
| 49525 | 车辆动态 | 车门、车辆状态、电源管理可读 | 服务在车辆 IPv6 上 |
| 49530 | 电话/通讯录 | `/phone/` 资源目录可读 | `/calls/` 等子路径返回空是正常的 |
| 49533 | 手机互联/简化导航 | 会话、播放项、按键、简化导航可读 | 不是普通导航端口 |
| 49253 | 音频管理 | 42 个音量项、全局焦点、连接可读 | 旧端口 49252 已 404 |
| 49600 | 显示管理 | 三块屏、渲染面、当前可见面 | 不是画面抓取接口 |
| 49611 | 输入服务 | 方向盘按键状态可读 | 触摸目标也在里面 |
| 49666 | 泊车 | 摄像头、雷达、横向来车、开关可读 | 泊车专用，不在 80 `/car` |
| 49571 | 显示控制 | `displaycontrol` 服务注册 | 本次未完整展开 |
| 29720 | 行程电脑 | 四组行程、均速、电耗 | 车辆 IPv6 |
| 29721 | 显示车速 | 三路车速 | 车辆 IPv6 |
| 29731 | 保养 | 剩余里程/天数 | 车辆 IPv6 |
| 29723 | 温度 | 车外过滤温度 | 车辆 IPv6 |
| 29738 | 充电管理 | 16 类充电过程字段 | 车辆 IPv6 |
| 49531 | 能量存储 | 电量、续航、电压 | 车辆 IPv6 |
| 30001 | GNSS | 定位、卫星明细 | 车辆 IPv6 |
| 13400 | DoIP | 网关诊断 | 只看到监听，没读 UDS |

## 四、明确踩空的路径

| 探测 | 结果 | 结论 |
|---|---|---|
| `49252/audiomanagement/` | 404 | 旧音频端口，换 49253 |
| `8098/ping`、`8098/status`、`8098/debug/urls` | 无有效数据 | 旧接口已不可用 |
| 49570 显示管理 | 空响应 | 显示管理用 49600 |
| 80 端口 `/car/...` 大量路径 | 202 空响应 | 不能当车辆数据入口 |
| `SideAssist`、`DrivingAssistance`、`ParkingAssistant` | 注册表查无 | 没有独立服务 |
| `AmbientLight`、`trafficSigns` | 注册表查无 | 氛围灯走 `smartlight`，交通标志未单独注册 |
| `phoneconnectionmanager/properties`、`devices`、`services` | 404 | 手机连接管理没有通过这个路径暴露 |
| `BSD`、`TURN`、`STEER` 相关 URI | 400 invalid uri | 路径不对，不能断定功能不存在 |

## 五、各协议怎么用才安全

### 1. HTTP/JSON 只读

- 所有车辆服务优先用只读 GET；
- 先读服务根和资源列表，再读单个对象；
- 不猜 URI，不用 POST/PUT 试写；
- 返回 202 空体直接记为“无数据”，不继续重试。

### 2. SSH

- 只用于读取文件和执行只读命令；
- 不在车里跑扫描器、不重启服务；
- 用完清理临时脚本和截图；
- 密钥和账号不写进仓库。

### 3. ADB

- 5555 是主机转发到安卓客机的入口；
- 只读包列表、属性、窗口、日志；
- 不随便 `adb root`，不删系统包；
- 不把安卓日志整包外传。

### 4. DLT 与 DoIP

- DLT 3490 是日志，不是控制通道；
- DoIP 13400 是诊断入口，但本次没有做 UDS 读取；
- 诊断读取必须单独设计只读服务，不碰安全件写入。

## 六、能做什么，不能做什么

| 方向 | 可行性 | 说明 |
|---|---|---|
| 做接口健康检查 | **高** | 按已验证端口/路径做只读检查 |
| 做服务发现 | **高** | 80 端口注册表已经能列全服务 |
| 做数据采集 | **高，需分端口** | 不能只打 80 端口 |
| 用 202 响应当数据 | **不可行** | 返回空体，没有内容 |
| 用 400 判断功能不存在 | **不可行** | 只是 URI 不对 |
| 写车辆控制 | **禁止/高风险** | 不在本研究范围 |
| 通过 DoIP 改编码 | **禁止** | 安全件绝不能写 |

## 七、避坑清单

1. **不要只探 80 端口**：80 只是注册表，真正数据在 49xxx/29xxx。
2. **不要把 `[::1]` 当所有服务地址**：部分服务只在车辆 IPv6 上。
3. **不要把 202 当成功数据**：空响应没有可用字段。
4. **不要把 404 当服务挂了**：路径错和端口错要分开看。
5. **不要用 400 判定没有功能**：盲区、转向、刹车的 URI 本来就不对。
6. **不要轮询注册表**：服务列表基本不变，启动读一次即可。
7. **不要在车里跑端口扫描**：会干扰在线服务和车机通信。
8. **不要把内部地址、端口、日志原文发到仓库**：只写结构和结论。

## 八、还缺什么

- 每个服务的完整资源树和字段说明；
- 49xxx 服务的写权限边界；
- DoIP 13400 的只读诊断服务清单；
- 车辆 IPv6 地址变化的自动发现；
- 服务异常时的超时、重试和熔断策略；
- 只读探测脚本的统一封装。

## 附录 A：62 个原始接口段全表

> 只列地址归属、端口、路径和是否有内容；不贴返回正文，避免把位置、曲目、联系人等敏感内容带出来。

| 序号 | 地址 | 端口 | 路径 | 结果 | 字节 |
|---:|---|---:|---|---|---:|
| 1 | 车辆 | 49525 | `/vehicledynamics/` | 有内容 | 845 |
| 2 | 车辆 | 49525 | `/vehicledynamics/doorsStatus/` | 有内容 | 981 |
| 3 | 车辆 | 49525 | `/vehicledynamics/vehicleStates/` | 有内容 | 1370 |
| 4 | 车辆 | 49525 | `/vehicledynamics/powermanagement/` | 有内容 | 243 |
| 5 | 车辆 | 29738 | `/ChargingManagementCore/` | 有内容 | 3228 |
| 6 | 车辆 | 29738 | `/ChargingManagementCore/valueIndications/` | 有内容 | 4398 |
| 7 | 车辆 | 29738 | `/ChargingManagementCore/chargingProcessInformation` | 有内容 | 2459 |
| 8 | 车辆 | 29738 | `/ChargingManagementCore/chargingPlugs/` | 有内容 | 1264 |
| 9 | 车辆 | 29718 | `/DrivingRange/` | 有内容 | 768 |
| 10 | 车辆 | 29722 | `/Distance/` | 有内容 | 515 |
| 11 | 车辆 | 29721 | `/DisplaySpeed/` | 有内容 | 358 |
| 12 | 车辆 | 49531 | `/energystorage/` | 有内容 | 261 |
| 13 | 车辆 | 29723 | `/Temperature/` | 空 | 0 |
| 14 | 本机 | 49207 | `/` | 有内容 | 2685 |
| 15 | 本机 | 1337 | `/` | 有内容 | 1648 |
| 16 | 本机 | 30001 | `/gnss/` | 有内容 | 130 |
| 17 | 车辆 | 49520 | `/simplenavigation/` | 错误 | 59 |
| 18 | 车辆 | 49520 | `/smartlight/` | 有内容 | 1707 |
| 19 | 车辆 | 49520 | `/smartlight/purposes/?%24limit=25&%24offset=0` | 有内容 | 9000 |
| 20 | 本机 | 49520 | `/smartlight/` | 空 | 0 |
| 21 | 本机 | 49533 | `/smartphoneintegration/` | 有内容 | 1495 |
| 22 | 本机 | 49533 | `/smartphoneintegration/playbackItems/` | 有内容 | 289 |
| 23 | 本机 | 49533 | `/smartphoneintegration/devices/` | 错误 | 60 |
| 24 | 本机 | 49533 | `/smartphoneintegration/services/` | 错误 | 60 |
| 25 | 本机 | 49533 | `/smartphoneintegration/smartphoneIntegrationSessions/` | 有内容 | 1800 |
| 26 | 本机 | 49533 | `/smartphoneintegration/keyEvents/` | 有内容 | 1320 |
| 27 | 本机 | 49533 | `/smartphoneintegration/calls/` | 有内容 | 44 |
| 28 | 本机 | 49533 | `/externalguidance/drivingContexts/` | 错误 | 60 |
| 29 | 本机 | 49533 | `/simplenavigation/` | 有内容 | 376 |
| 30 | 本机 | 49533 | `/phoneconnectionmanager/properties/` | 错误 | 60 |
| 31 | 本机 | 49533 | `/phoneconnectionmanager/devices/` | 错误 | 60 |
| 32 | 本机 | 49533 | `/phoneconnectionmanager/services/` | 错误 | 60 |
| 33 | 本机 | 49530 | `/phone/` | 有内容 | 977 |
| 34 | 本机 | 49530 | `/phone/calls/` | 有内容 | 44 |
| 35 | 本机 | 49530 | `/phone/callStackEntries/` | 有内容 | 44 |
| 36 | 本机 | 49252 | `/audiomanagement/` | 错误 | 60 |
| 37 | 本机 | 49252 | `/audiomanagement/globals/` | 错误 | 60 |
| 38 | 本机 | 49252 | `/audiomanagement/sources/` | 错误 | 60 |
| 39 | 本机 | 49252 | `/audiomanagement/sinks/` | 错误 | 60 |
| 40 | 本机 | 49252 | `/audiomanagement/routes/` | 错误 | 60 |
| 41 | 本机 | 49252 | `/audiomanagement/ports/` | 错误 | 60 |
| 42 | 本机 | 49252 | `/audiomanagement/volumesettings/` | 错误 | 60 |
| 43 | 本机 | 49252 | `/audiomanagement/connections/` | 错误 | 60 |
| 44 | 本机 | 49252 | `/audiomanagement/controls/` | 错误 | 60 |
| 45 | 本机 | 49252 | `/tuner/` | 错误 | 60 |
| 46 | 本机 | 49253 | `/audiomanagement/` | 有内容 | 1001 |
| 47 | 本机 | 49253 | `/audiomanagement/globals/` | 有内容 | 757 |
| 48 | 本机 | 49253 | `/audiomanagement/volumesettings/` | 有内容 | 9000 |
| 49 | 本机 | 49253 | `/audiomanagement/connections/` | 有内容 | 9000 |
| 50 | 本机 | 49611 | `/` | 有内容 | 1034 |
| 51 | 本机 | 49611 | `/input/keyStates/` | 有内容 | 7195 |
| 52 | 本机 | 49611 | `/phone/calls/` | 错误 | 60 |
| 53 | 本机 | 49611 | `/phone/` | 错误 | 60 |
| 54 | 本机 | 49600 | `/parking/views` | 错误 | 60 |
| 55 | 本机 | 49600 | `/displaymanagement/` | 有内容 | 499 |
| 56 | 本机 | 49600 | `/displaymanagement/displays/` | 有内容 | 2783 |
| 57 | 本机 | 49600 | `/displaymanagement/renderingSurfaces/` | 有内容 | 3334 |
| 58 | 本机 | 49666 | `/car/speed/` | 错误 | 59 |
| 59 | 本机 | 49666 | `/car/gearboxes/` | 错误 | 59 |
| 60 | 本机 | 49666 | `/car/drivingstates/` | 错误 | 59 |
| 61 | 本机 | 49666 | `/phoneconnectionmanager/devices/` | 错误 | 59 |
| 62 | 本机 | 49666 | `/phoneconnectionmanager/properties/` | 错误 | 59 |

## 附录 B：167 次接口探测全表

> 全部为只读 GET；状态码 200=有返回，202=空响应，000=超时/无连接，404=路径不存在，400=URI 不合法。

| 序号 | 地址 | 端口 | 路径 | 状态码 | 字节 |
|---:|---|---:|---|---:|---:|
| 1 | 本机 | 80 | `/` | 200 | 4519 |
| 2 | 本机 | 80 | `/car/` | 202 | 0 |
| 3 | 本机 | 49600 | `/displaymanagement/displays/` | 200 | 2783 |
| 4 | 本机 | 49600 | `/displaymanagement/renderingSurfaces/` | 200 | 3334 |
| 5 | 本机 | 49666 | `/` | 200 | 286 |
| 6 | 本机 | 49533 | `/` | 200 | 554 |
| 7 | 本机 | 49533 | `/phoneconnectionmanager/properties/` | 404 | 60 |
| 8 | 本机 | 49533 | `/phoneconnectionmanager/devices/` | 404 | 60 |
| 9 | 本机 | 49533 | `/phoneconnectionmanager/services/` | 404 | 60 |
| 10 | 本机 | 49533 | `/smartphoneintegration/devices/` | 404 | 60 |
| 11 | 本机 | 49533 | `/smartphoneintegration/playbackItems/` | 200 | 289 |
| 12 | 本机 | 49530 | `/` | 200 | 1521 |
| 13 | 本机 | 49530 | `/calls/` | 404 | 60 |
| 14 | 本机 | 49252 | `/audiomanagement/` | 404 | 60 |
| 15 | 本机 | 49252 | `/audiomanagement/sources/` | 404 | 60 |
| 16 | 本机 | 49252 | `/audiomanagement/sinks/` | 404 | 60 |
| 17 | 本机 | 49252 | `/audiomanagement/routes/` | 404 | 60 |
| 18 | 本机 | 49252 | `/audiomanagement/ports/` | 404 | 60 |
| 19 | 本机 | 49520 | `/smartlight/` | 000 | 60 |
| 20 | 本机 | 49520 | `/smartlight/auto` | 000 | 60 |
| 21 | 本机 | 8098 | `/ping` | 000 | 60 |
| 22 | 本机 | 8098 | `/probe` | 000 | 60 |
| 23 | 本机 | 8098 | `/debug/urls` | 000 | 60 |
| 24 | 本机 | 8098 | `/climate` | 000 | 60 |
| 25 | 本机 | 8098 | `/hvac/extra` | 000 | 60 |
| 26 | 本机 | 8098 | `/window/status` | 000 | 60 |
| 27 | 本机 | 8098 | `/hud/status` | 000 | 60 |
| 28 | 本机 | 8098 | `/ambient/status` | 000 | 60 |
| 29 | 本机 | 8098 | `/audio/status` | 000 | 60 |
| 30 | 本机 | 8098 | `/phone/status` | 000 | 60 |
| 31 | 本机 | 8098 | `/phone/directory` | 000 | 60 |
| 32 | 本机 | 8098 | `/charging` | 000 | 60 |
| 33 | 本机 | 8098 | `/maintenance` | 000 | 60 |
| 34 | 本机 | 8098 | `/trip` | 000 | 60 |
| 35 | 本机 | 8098 | `/light/brightness` | 000 | 60 |
| 36 | 本机 | 49570 | `/` | 000 | 60 |
| 37 | 本机 | 49570 | `/` | 000 | 60 |
| 38 | 本机 | 49570 | `/displaymanagement/` | 000 | 60 |
| 39 | 本机 | 49570 | `/displaymanagement/` | 000 | 60 |
| 40 | 本机 | 80 | `/car/drivingstates/` | 202 | 0 |
| 41 | 本机 | 80 | `/car/gearboxes/` | 202 | 0 |
| 42 | 本机 | 80 | `/car/batteries/` | 202 | 0 |
| 43 | 本机 | 80 | `/car/ranges/` | 202 | 0 |
| 44 | 本机 | 80 | `/car/environments/` | 202 | 0 |
| 45 | 本机 | 80 | `/car/doors/` | 202 | 0 |
| 46 | 本机 | 80 | `/car/distances/` | 202 | 0 |
| 47 | 本机 | 80 | `/car/distancespeed/` | 202 | 0 |
| 48 | 本机 | 80 | `/car/odometer/` | 202 | 0 |
| 49 | 本机 | 80 | `/car/speed/` | 202 | 0 |
| 50 | 本机 | 80 | `/car/charges/` | 202 | 0 |
| 51 | 本机 | 80 | `/car/temperatures/` | 202 | 0 |
| 52 | 本机 | 80 | `/car/tires/` | 202 | 0 |
| 53 | 本机 | 80 | `/car/lights/` | 202 | 0 |
| 54 | 本机 | 80 | `/car/indicators/` | 202 | 0 |
| 55 | 本机 | 80 | `/car/turnindicators/` | 202 | 0 |
| 56 | 本机 | 80 | `/car/steering/` | 202 | 0 |
| 57 | 本机 | 80 | `/car/steeringwheel/` | 202 | 0 |
| 58 | 本机 | 80 | `/car/steeringangle/` | 202 | 0 |
| 59 | 本机 | 80 | `/car/driverassistance/` | 202 | 0 |
| 60 | 本机 | 80 | `/car/adas/` | 202 | 0 |
| 61 | 本机 | 80 | `/car/sideassist/` | 202 | 0 |
| 62 | 本机 | 80 | `/car/blindspot/` | 202 | 0 |
| 63 | 本机 | 80 | `/car/reartraffic/` | 202 | 0 |
| 64 | 本机 | 80 | `/car/exitwarning/` | 202 | 0 |
| 65 | 本机 | 80 | `/car/parking/` | 202 | 0 |
| 66 | 本机 | 80 | `/car/pdc/` | 202 | 0 |
| 67 | 本机 | 80 | `/car/hvac/` | 202 | 0 |
| 68 | 本机 | 80 | `/car/windows/` | 202 | 0 |
| 69 | 本机 | 80 | `/car/sunblinds/` | 202 | 0 |
| 70 | 本机 | 80 | `/car/seats/` | 202 | 0 |
| 71 | 本机 | 80 | `/car/safety/` | 202 | 0 |
| 72 | 本机 | 80 | `/car/parking/pdcSectors/` | 400 | 53 |
| 73 | 本机 | 80 | `/car/parking2/pdcSectors/` | 400 | 53 |
| 74 | 本机 | 80 | `/car/parking/crossTrafficAlertSectors/` | 400 | 53 |
| 75 | 本机 | 80 | `/car/parking2/crossTrafficAlertSectors/` | 400 | 53 |
| 76 | 本机 | 80 | `/car/parking/maneuverAssistStates/` | 400 | 53 |
| 77 | 本机 | 80 | `/car/parking2/maneuverAssistStates/` | 400 | 53 |
| 78 | 本机 | 80 | `/car/parking/generalInfos/` | 400 | 53 |
| 79 | 本机 | 80 | `/car/parking2/generalInfos/` | 400 | 53 |
| 80 | 本机 | 80 | `/car/parking/switchIndications/` | 400 | 53 |
| 81 | 本机 | 80 | `/car/parking2/switchIndications/` | 400 | 53 |
| 82 | 本机 | 80 | `/car/parking/viewAvailabilities/` | 400 | 53 |
| 83 | 本机 | 80 | `/car/parking2/viewAvailabilities/` | 400 | 53 |
| 84 | 本机 | 80 | `/car/parking/views/` | 400 | 53 |
| 85 | 本机 | 80 | `/car/parking2/views/` | 400 | 53 |
| 86 | 本机 | 80 | `/car/parking/installations/` | 400 | 53 |
| 87 | 本机 | 80 | `/car/parking2/installations/` | 400 | 53 |
| 88 | 本机 | 80 | `/car/parking/steeringTrackVisualisations/` | 400 | 53 |
| 89 | 本机 | 80 | `/car/parking2/steeringTrackVisualisations/` | 400 | 53 |
| 90 | 本机 | 80 | `/car/drivingstates/blinkingState` | 400 | 53 |
| 91 | 本机 | 80 | `/car/drivingstates/blinkingState/` | 400 | 53 |
| 92 | 本机 | 80 | `/car/drivingstates/turnSignalIndication/` | 400 | 53 |
| 93 | 本机 | 80 | `/car/boardcomputer/` | 202 | 0 |
| 94 | 本机 | 80 | `/car/offroad/` | 202 | 0 |
| 95 | 本机 | 80 | `/car/offroad/wheelAngle/` | 400 | 53 |
| 96 | 本机 | 80 | `/car/offroad/wheelAngle` | 400 | 53 |
| 97 | 车辆 | 49525 | `/vehicledynamics/` | 200 | 845 |
| 98 | 车辆 | 49525 | `/vehicledynamics/doorsStatus/` | 200 | 981 |
| 99 | 车辆 | 49525 | `/vehicledynamics/vehicleStates/` | 200 | 1370 |
| 100 | 车辆 | 49525 | `/vehicledynamics/powermanagement/` | 200 | 243 |
| 101 | 车辆 | 29738 | `/ChargingManagementCore/` | 200 | 3228 |
| 102 | 车辆 | 29738 | `/ChargingManagementCore/valueIndications/` | 200 | 4398 |
| 103 | 车辆 | 29738 | `/ChargingManagementCore/chargingProcessInformation` | 200 | 2459 |
| 104 | 车辆 | 29738 | `/ChargingManagementCore/chargingPlugs/` | 200 | 1264 |
| 105 | 车辆 | 29718 | `/DrivingRange/` | 200 | 768 |
| 106 | 车辆 | 29722 | `/Distance/` | 200 | 515 |
| 107 | 车辆 | 29721 | `/DisplaySpeed/` | 200 | 358 |
| 108 | 车辆 | 49531 | `/energystorage/` | 200 | 261 |
| 109 | 车辆 | 29723 | `/Temperature/` | 000 | 261 |
| 110 | 本机 | 49207 | `/` | 200 | 2685 |
| 111 | 本机 | 1337 | `/` | 200 | 1648 |
| 112 | 本机 | 30001 | `/gnss/` | 200 | 130 |
| 113 | 车辆 | 49520 | `/simplenavigation/` | 404 | 59 |
| 114 | 车辆 | 49520 | `/smartlight/` | 200 | 1707 |
| 115 | 车辆 | 49520 | `/smartlight/purposes/` | 200 | 10815 |
| 116 | 本机 | 49533 | `/smartphoneintegration/` | 200 | 1495 |
| 117 | 本机 | 49533 | `/smartphoneintegration/services/` | 404 | 60 |
| 118 | 本机 | 49533 | `/smartphoneintegration/smartphoneIntegrationSessions/` | 200 | 1800 |
| 119 | 本机 | 49533 | `/smartphoneintegration/keyEvents/` | 200 | 1320 |
| 120 | 本机 | 49533 | `/smartphoneintegration/calls/` | 200 | 44 |
| 121 | 本机 | 49533 | `/externalguidance/drivingContexts/` | 404 | 60 |
| 122 | 本机 | 49533 | `/simplenavigation/` | 200 | 376 |
| 123 | 本机 | 49530 | `/phone/` | 200 | 977 |
| 124 | 本机 | 49530 | `/phone/calls/` | 200 | 44 |
| 125 | 本机 | 49530 | `/phone/callStackEntries/` | 200 | 44 |
| 126 | 本机 | 49252 | `/audiomanagement/globals/` | 404 | 60 |
| 127 | 本机 | 49252 | `/audiomanagement/volumesettings/` | 404 | 60 |
| 128 | 本机 | 49252 | `/audiomanagement/connections/` | 404 | 60 |
| 129 | 本机 | 49252 | `/audiomanagement/controls/` | 404 | 60 |
| 130 | 本机 | 49252 | `/tuner/` | 404 | 60 |
| 131 | 本机 | 49253 | `/audiomanagement/` | 200 | 1001 |
| 132 | 本机 | 49253 | `/audiomanagement/globals/` | 200 | 757 |
| 133 | 本机 | 49253 | `/audiomanagement/volumesettings/` | 200 | 11047 |
| 134 | 本机 | 49253 | `/audiomanagement/connections/` | 200 | 74251 |
| 135 | 本机 | 49611 | `/` | 200 | 1034 |
| 136 | 本机 | 49611 | `/input/keyStates/` | 200 | 7195 |
| 137 | 本机 | 49611 | `/phone/calls/` | 404 | 60 |
| 138 | 本机 | 49611 | `/phone/` | 404 | 60 |
| 139 | 本机 | 49600 | `/parking/views` | 404 | 60 |
| 140 | 本机 | 49600 | `/parking/` | 404 | 60 |
| 141 | 本机 | 49600 | `/displaymanagement/` | 200 | 499 |
| 142 | 本机 | 49666 | `/car/speed/` | 404 | 59 |
| 143 | 本机 | 49666 | `/car/gearboxes/` | 404 | 59 |
| 144 | 本机 | 49666 | `/car/drivingstates/` | 404 | 59 |
| 145 | 本机 | 49666 | `/phoneconnectionmanager/devices/` | 404 | 59 |
| 146 | 本机 | 49666 | `/phoneconnectionmanager/properties/` | 404 | 59 |
| 147 | 本机 | 80 | `/?name=hvac` | 200 | 366 |
| 148 | 本机 | 80 | `/?name=window` | 200 | 282 |
| 149 | 本机 | 80 | `/?name=HeadUpDisplay` | 200 | 244 |
| 150 | 本机 | 80 | `/?name=displaycontrol` | 200 | 246 |
| 151 | 本机 | 80 | `/?name=AmbientLight` | 200 | 49 |
| 152 | 本机 | 80 | `/?name=lighting` | 200 | 324 |
| 153 | 本机 | 80 | `/?name=Maintenance` | 200 | 209 |
| 154 | 本机 | 80 | `/?name=TripComputer` | 200 | 211 |
| 155 | 本机 | 80 | `/?name=addressbook` | 200 | 280 |
| 156 | 本机 | 80 | `/?name=parking` | 200 | 330 |
| 157 | 本机 | 80 | `/?name=simplenavigation` | 200 | 277 |
| 158 | 本机 | 80 | `/?name=smartlight` | 200 | 232 |
| 159 | 本机 | 8098 | `/status` | 000 | 232 |
| 160 | 本机 | 8098 | `/api/nav` | 000 | 232 |
| 161 | 本机 | 8098 | `/api/media` | 000 | 232 |
| 162 | 本机 | 8098 | `/api/radio` | 000 | 232 |
| 163 | 本机 | 8098 | `/api/phone` | 000 | 232 |
| 164 | 本机 | 8098 | `/api/smartphone` | 000 | 232 |
| 165 | 本机 | 8098 | `/api/360` | 000 | 232 |
| 166 | 本机 | 8098 | `/api/settings` | 000 | 232 |
| 167 | 本机 | 8098 | `/api/car` | 000 | 232 |

---

## 搜索关键词

**相关搜索词**：车机接口探测、RSI 接口、HTTP 接口、端口探测、49533、49600、49611、49666、CAN、LIN、以太网、车载以太网、只读数据、接口协议、探测结果、数据流、ID.4 CROZZ、ID.4 X、ID4、一汽-大众 ID.4、上汽大众 ID.4、大众 ID4、MEB 平台、ICAS3、MIB3、SW3001、HCN1.1.153、原厂车机、车机接口、车机数据、车机调试、车机 root、车机 SSH、车机 ADB、隐藏功能、IDBOSS、IDBOSS ID4、1560×700、大众车友、刷隐藏

**标签**：#ID4CROZZ #大众ID4 #IDBOSS #车机接口 #车机接口探测 #RSI接口 #HTTP接口 #端口探测 #49533 #49600 #49611 #49666 #CAN #LIN #以太网 #车载以太网 #只读数据 #接口协议 #探测结果 #数据流
