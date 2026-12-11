# IDBOSS 车机代理（360 / 左竖栏 / 语音键 / 自动触发 / 遮阳帘）

一个 jar 挂进车机 HMI 进程，开本机控制口 8097。全部反射实现，只用 JDK8，编译不依赖车机 jar。

## 车上装
```
sh /tmp/swdlusb/idboss/agent/start-agent.sh
```
找 HMI 进程 PID → attach → 加载 → ping/status/keys 自检。

## 控制口
| 请求 | 作用 |
|---|---|
| `/ping` | 活着没有 |
| `/status` | PID、运行时长、360 状态 |
| `/cam360?view=REAR` | 弹 360，可选 FRONT/REAR/SIDEBOTH/NONE |
| `/sidebar?hide=1` | 隐藏左竖栏（导航全屏），0 恢复 |
| `/carstatus` | **原样吐车况 JSON**，用来认车速/转角/雷达的真实字段名 |
| `/auto?on=1&speed=15&angle=30&view=REAR&dry=1` | **条件触发**：车速<15 且转角>30°，或雷达报警 → 弹 360；`dry=1` 只观察不动手；`exit=0` 条件消失也不关 |
| `/auto?dump=1` | 看当前判定：speed/angle/radar/hit/shown |
| `/key?on=1&action=cam360:REAR&filter=voice,speech` | 语音键触发；`filter=*` 认任意键 |
| `/keys` | 最近按下的键名（核实语音键真名） |
| `/sunblind?open=1` | 遮阳帘开，0 关 |
| `/volume?delta=0` | 读音量（写入未验证） |
| `/hud?list=1&q=hud` | 列候选：类名含 q 的类里“只吃一个 String”的方法，自动跳过 speed/time/id 等危险参数 |
| `/hud?try=1&q=hud&gap=2500&arg=文字` | 挨个调一遍，每个间隔 gap，输出序号表；抬头看 HUD 第几个出现字 |
| `/hud?try=1&drill=3&arg=文字` | 只复点第 3 个候选 |

## 已验证 / 未验证
已在本机 JDK8 验证：编译通过；控制口能起；`/ping` `/status` `/keys` `/auto?dump=1` 正常；`/cam360` `/sidebar` `/carstatus` 在无车机服务时优雅报错不崩；按键解析、车况字段解析都用样本 JSON 跑通（`{"speed":12.5,"steeringAngle":-45}`、嵌套 `{"vehicle":{"velocity":8}}` 都能取到）。

待上车验证：attach 到 HMI、360 真弹出、左竖栏真隐藏、语音键真触发、条件触发生效、遮阳帘真动。

## 先跑这两条
1. `curl -s http://127.0.0.1:8097/carstatus` → 抄下车速/转角/雷达字段名；字段名不对就改 `Core.auto()` 里 `num(...)` 的关键字
2. `curl -s "http://127.0.0.1:8097/auto?on=1&dry=1"` → 开车打灯转弯，看 `/auto?dump=1` 里 hit 会不会变 true
3. hit 变 true 再去掉 dry，才是真弹画面