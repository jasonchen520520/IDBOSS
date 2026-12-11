# IDBOSS 车机代理（360 / 左竖栏 / 语音按键 / 遮阳帘）

## 这是什么
一个 jar，挂进车机 HMI 进程，开本机控制口 8097，用 HTTP 就能：
- 弹 360 画面（前/后/双侧/关）
- 隐藏或恢复左竖栏（导航全屏）
- 监听语音键，按下触发指定动作
- 开关遮阳帘

全部反射实现，编译不依赖车机 jar，只用 JDK8。

## 车上怎么装
1. 执行 `sh /tmp/swdlusb/idboss/agent/start-agent.sh`
2. 脚本自动找 HMI 进程 PID → attach → 加载 agent → ping 自检

## 控制口
| 请求 | 作用 |
|---|---|
| `/ping` | 活着没有 |
| `/status` | PID、运行时长、360 状态 |
| `/cam360?view=REAR` | 弹后视，可选 FRONT/SIDEBOTH/NONE |
| `/sidebar?hide=1` | 隐藏左竖栏，`0` 恢复 |
| `/key?on=1&action=cam360:REAR` | 语音键按下时弹 360，action 也可写 `sh:命令` |
| `/sunblind?open=1` | 开遮阳帘，`0` 关 |
| `/volume?delta=+1` | 读音量（写入待验证） |

## 已验证 / 未验证
- 已验证（本机 JDK8）：编译通过、控制口能起、`/ping` `/status` 正常、车机服务不在时优雅报错不崩
- 未验证（要通电的车）：attach 到 HMI、360 真弹、左竖栏真隐藏、语音键真触发
