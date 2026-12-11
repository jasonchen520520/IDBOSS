# IDBOSS 车机代理（360 / 左竖栏 / 语音键 / 遮阳帘）

一个 jar 挂进车机 HMI 进程，开本机控制口 8097，用 HTTP 就能操作。全部反射实现，编译不依赖车机 jar，只用 JDK8。

## 车上怎么装
```
sh /tmp/swdlusb/idboss/agent/start-agent.sh
```
脚本流程：找 HMI 进程 PID → attach → 加载 agent → ping/status/keys 自检。

## 控制口
| 请求 | 作用 |
|---|---|
| `/ping` | 活着没有 |
| `/status` | PID、运行时长、360 状态、JVM 版本 |
| `/cam360?view=REAR` | 弹 360，可选 FRONT / REAR / SIDEBOTH / NONE |
| `/sidebar?hide=1` | 隐藏左竖栏（导航全屏），`0` 恢复 |
| `/key?on=1&action=cam360:REAR&filter=voice,speech` | 语音键按下时执行动作；`filter=*` 认任意键 |
| `/keys` | 最近按下的键名 + 当前按住的键（用来核实语音键真名） |
| `/sunblind?open=1` | 开遮阳帘，`0` 关 |
| `/volume?delta=0` | 读音量（写入未验证） |

## 已验证 / 未验证
- 已在本机 JDK8 验证：编译通过；控制口能起；`/ping` `/status` `/keys` 正常；`/cam360` `/sidebar` 在无车机服务时优雅报错不崩；按键解析与边沿检测用样本 JSON 跑通（重复同一状态不重复触发）
- 待上车验证：attach 到 HMI、360 真弹出、左竖栏真隐藏、语音键真触发、遮阳帘真动

## 已知边界
- 360 有原厂权限总闸 `ParkingCamera360FunctionState`，车不动/不挂倒挡时可能拒绝，属原厂策略
- 语音键名未知，先 `/key?on=1&filter=*` 按一下，再看 `/keys` 得到真名
- `/volume` 目前只读，写音量未通
