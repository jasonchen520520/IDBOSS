# IDBOSS HMI 防无限重启保护（3001）`hmi-reboot-guard-3001`

> 状态：❌ 未在 3001 实车验证。离线桩台架跑通门控超时、重启间隔、次数阈值三条隔离分支；实车 HMI 进程名、重启周期以车上探测为准。
> 定位：上车时跟我方插件一起装的**安全网**，不是功能插件。出事时宁可自己停掉，也不让系统跟着反复重启。

## 干什么

两道保险，纯 shell 读 `/proc`，不调 JVM 的 ManagementFactory：

1. **30 秒启动门控**：受保护的 HMI agent 在 `agent_ready_timeout_sec`（默认 30，墙钟）内必须 ping 通；超时就隔离回滚，不重试、不反复拉起。
2. **重启循环监测**：扫描 HMI 主进程的 pid/启动时刻和 `boot_id`，发现重启：
   - `restart_window_sec`（默认 300s）内重启次数 ≥ `max_restarts`（默认 3）；或
   - 两次重启间隔 < `min_restart_interval_sec`（默认 60s）；
   - 任一命中即判定异常循环，触发隔离。

**隔离动作**：停掉本插件受管子进程 → 写隔离标记文件 → 退出，不再拉起任何我方服务，只记日志，等人工处理。标记存在期间，本插件再启动也直接退出，不重新武装。

**能力边界（务必清楚）**：
- 本插件是**事后兜底**，挡不住第一次崩溃/重启；只能在异常循环出现后停止我方再武装。
- 隔离时只停自己这一轮记账的子进程，**不会去杀已经在跑的 agent / 外壳进程**。要让出事的服务一起退，其他我方插件入口必须先查隔离标记（见下文配合），否则标记写了、旧进程还在跑。
- 30 秒是默认值，够不够 agent 挂上来并监听，要以上车实测的 attach→ping 耗时为准，基线出来再调。

## 红线（硬约束）

- 绝不 `reboot`，不 `systemctl restart vw-hmi`，不改原厂文件。
- 保护动作只停自己这一轮记账的进程；不 kill 其他系统进程。
- 隔离标记写在 `/data/idboss/state/` 下；解除隔离需人工删标记后重启本插件。
- 其他我方插件入口建议启动时先查隔离标记，存在则直接退出（见下文「配合」）。

## 配置（`config.json`）

| 键 | 默认 | 说明 |
|---|---|---|
| `agent_ping_url` | http://127.0.0.1:8098/ping | 受保护 agent 探测地址；留空跳过门控 |
| `agent_ready_timeout_sec` | 30 | 门控时限（秒） |
| `hmi_cmdline_match` | de.vw.mib.MIBMain | HMI 主进程 cmdline 匹配串 |
| `max_restarts` | 3 | 窗口内重启次数阈值 |
| `restart_window_sec` | 300 | 重启统计窗口（秒） |
| `min_restart_interval_sec` | 60 | 两次重启最小间隔（秒），0 关闭该分支 |
| `poll_interval_sec` | 2 | 监测轮询间隔（秒） |
| `quarantine_file` | /data/idboss/state/quarantine | 隔离标记路径 |

## 隔离后怎么恢复

1. 人工上车看 `watchdog.log` 和隔离标记里的 `reason/uptime/events/hmi`；
2. 确认根因、处理完后，删除隔离标记；
3. 重新启动本插件（或随 supervisor 自启）。在标记删掉前，本插件不会重新接管。

## 其他插件配合（建议）

任一我方 daemon 入口在真正干活前加一段：

```sh
[ -f /data/idboss/state/quarantine ] && { echo '已隔离，退出'; exit 0; }
```

这样一旦保护插件把系统拉回安全态，其他我方插件也不会跟着自启再捅一刀。

## 文件构成

| 文件 | 说明 |
|---|---|
| `run.sh` / `cleanup.sh` | 入口 / 清理入口 |
| `manager/manager.sh` | 单实例锁、起停 watchdog、就绪标记 |
| `daemon/watchdog.sh` | 门控 + 重启循环监测 + 隔离 |
| `daemon/process.sh` | 子进程身份记账（pid + start tick + boot id） |

## 离线测试说明

- 桩测试用 `SNAP_FILE` 环境变量喂假 HMI 快照（pid/starttime），不扫 `/proc`；**生产环境不要设这个变量**。
- 已测：门控 3s 墙钟超时隔离（实测耗时 3s，不被 ping 超时拖长）、间隔过短隔离、次数超限隔离、既有标记不重新武装、ping 通后正常守卫。
- 已修两处：启动时刻字段原先误取原始第 20 列（线程数），改为剥掉 `(comm)` 后取第 20 列（原始第 22 列 starttime）；门控由轮次计数改为 uptime 墙钟截止。

## 上车前要核对

- 车上 HMI 主进程 cmdline 到底是 `de.vw.mib.MIBMain` 还是 `bench.platform`，按实测改 `hmi_cmdline_match`。
- 正常冷启动/热重启的间隔和次数基线，避免把原厂正常重启误判成循环。
- 隔离标记目录在车机 SMACK 策略下是否可写。
