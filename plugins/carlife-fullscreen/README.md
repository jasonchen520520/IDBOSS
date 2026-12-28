# IDBOSS CarLife 全屏（上游 0.1.2）

> 状态：✅ ID.4 CROZZ / 固件 3001（HCN1.1.153 / 1560×700）已实车验证 attach 成功、能铺满，已上架 IDBOSS 商店。
> 作用：只做 CarLife。手机连 CarLife 后自动把 CarLife 窗口铺满中控屏、隐藏原车侧栏；退出/停用/注入失败恢复原厂布局。不改原厂文件。
> 注意：和「IDBOSS CarPlay / CarLife 全屏 V2.8」只能二选一，不能同时启用。

## 1. 需要什么（缺一样先别装）

| 项目 | 要求 |
|---|---|
| root | **需要**。挂载 HMI 动态代理、写临时状态都需 root；先按《车友安装指南》装好 IDBOSS 底座。 |
| SSH | **需要**。安装/启用/查日志/规范恢复都走 root SSH（车机热点网关常见 `10.173.189.1:22`，以实际为准）。 |
| ADB | **不需要**。本车 3001 没开 5555，本插件也不走 ADB。 |
| USB 有线键盘 | 日常不用；建议留一套救机（`Ctrl+Alt+F1` 进 root 控制台）。 |
| IDBOSS 底座 | **必须先装**，商店 `http://<车机IP>:8091` 可打开。 |
| 车机固件 | 只认匹配的原厂 HMI JAR（3001 / HCN1.1.153 已实车验证）。其他固件或改过的 HMI JAR 会拒绝启用，不要绕过。 |
| 手机/线 | 安卓手机装百度 CarLife（或手机自带 CarLife），USB 线要能传数据；无线按原车方式。 |
| 运行依赖 | 车机 `sh`、`java`（原车 HMI JVM）、`/lge/hmi/jvm/lib/tools.jar`、`awk`、`sed`、`grep`、`tr`、`readlink`、`sleep`、`curl`（可选验收）。 |

## 2. 里面有哪些文件/脚本

| 文件 | 用途 |
|---|---|
| `manifest.json` | 商店登记：插件 ID `carlife-fullscreen`，显示名「IDBOSS CarLife 全屏」，版本 `0.1.2`，type `daemon`，`autostart:false`（先启用才跑），入口 `run.sh`，清理脚本 `cleanup.sh`。 |
| `run.sh` | 插件入口。每 2 秒找一次原厂 HMI Java 进程；用 `attach-loader.jar` 挂 `carlife-agent.jar` 监视窗口，成功后写 `READY` 到 `ready`、`monitor=started` 到 `agent.status`；退出时自动 restore。 |
| `lifecycle.sh` | 公共函数：找 HMI PID、核对进程启动时间、调用原车 Java+`tools.jar` 执行 attach/monitor/restore。 |
| `payload/attach-loader.jar` | 动态 attach 挂载器。 |
| `payload/carlife-agent.jar` | CarLife 全屏/恢复代理，监听 CarLife 窗口并改布局，退出恢复原厂。 |
| `cleanup.sh` | 规范恢复：根据 `session` 记录向 HMI 发 restore，确认后写 `CLEAN` 到 `cleanup.status`。 |
| `build.json` | 构建/兼容信息与固件配置文件（原厂 JAR 校验等）。 |
| `README.md` | 本说明。 |

## 3. 安装前清旧版

1. 商店「插件」页停用并卸载 `carplay-carlife-fullscreen-v6`、旧 `carplay-fullscreen`，只留一个全屏插件。
2. 以前手动装过 `/data/carlife-fs` 的：`pkill -f /data/carlife-fs/run.sh`，删 `/data/carlife-fs`，删 `/vw/hmiroot.sh` 里 `carlife-fs-hook` 段（或从 `hmiroot.sh.bak-cfl` 还原），再断电重启中控。
3. 核对没有残留：`ps -ef | grep -E 'carlife-agent|attach-loader|run\.sh' | grep -v grep`。

## 4. 安装步骤

### 方式 A：商店在线安装（推荐）

1. 车机连手机热点/家里 Wi-Fi。
2. 打开 `http://<车机IP>:8091` →「仓库」→「同步目录」。
3. 找到「IDBOSS CarLife 全屏」→「在线安装」。
4. 到「插件」页点「启用」。
5. SSH 核对：

```sh
ssh root@10.173.189.1 'idboss list; cat /data/idboss/tmp/carlife-fullscreen/ready; cat /data/idboss/tmp/carlife-fullscreen/agent.status'
```

期望：`carlife-fullscreen` 运行中；`ready` 是 `READY`；`agent.status` 是 `monitor=started`。

### 方式 B：SSH 手动安装（商店不可用时）

```sh
scp -O packages/carlife-fullscreen-0.1.2.tar.gz root@10.173.189.1:/tmp/
# 车机 root shell
mkdir -p /data/idboss/plugins/carlife-fullscreen
tar -xzf /tmp/carlife-fullscreen-0.1.2.tar.gz -C /data/idboss/plugins/carlife-fullscreen
chmod +x /data/idboss/plugins/carlife-fullscreen/*.sh
# 商店登记/同步后启用，或按底座方式登记
idboss list
```

## 5. 使用与验收

1. 手机打开百度 CarLife，用数据线插前排数据口（无线按原车方式发起）。
2. 车机点「App-Connect」→「Baidu CarLife」。
3. CarLife 画面出来后约 0.5 秒自动铺满，左侧栏隐藏；进导航/音乐无拉伸错位、触摸正常；切到空调/菜单再回来保持铺满。
4. 连续进出 3 次，每次都能铺满、退出恢复原厂；车机重启后再连 CarLife 自动铺满。
5. SSH 看日志：

```sh
idboss logs carlife-fullscreen
tail -n 50 /data/idboss/state/carlife-fullscreen.log
cat /data/idboss/tmp/carlife-fullscreen/agent.status
```

## 6. 停用、卸载、回滚

```sh
# 1) 商店「插件」页点停用（商店停用是直接结束进程，不会自动跑 cleanup.sh）
# 2) 规范恢复原厂（不重启也行）：
cd /data/idboss/plugins/carlife-fullscreen
PLUGIN_DIR="$PWD" PLUGIN_TMP_DIR=/data/idboss/tmp/carlife-fullscreen sh ./cleanup.sh
cat /data/idboss/tmp/carlife-fullscreen/cleanup.status   # 看到 CLEAN 即已还原
# 3) 彻底卸载：商店点卸载，再整车下电上电一次，清掉 HMI 内存里的 agent
```

- 停用后画面仍全屏：整车下电上电重启一次即可恢复。
- 旧手动 `/data/carlife-fs` 部署：按第 3 节清理后重启车机。
- 回滚不修改原厂文件，restore 或断电重启中控即可恢复。

## 7. 避坑与红线

1. **禁止 `systemctl stop/restart vw-hmi`**：会触发整车重启；重启中控用下电锁车再上电，或长按中控电源键。
2. **两个全屏插件不能同时开**：会互相抢布局。想换 V2.8 就先停用/卸载本插件，断电重启后再装另一个。
3. **商店停用不等于恢复布局**：商店直接杀进程不跑 cleanup，按第 6 节手动 restore 或断电重启。
4. **固件/JAR 校验失败不要绕过**：只支持匹配的原厂 HMI；其他固件/改过的 JAR 拒绝启用是保护。
5. **不要同时装旧 `carplay-fullscreen` 或旧 `/data/carlife-fs` 钩子**：会双注入。
6. **autostart 默认关**：装完要手动点启用；重启 HMI 后插件由 IDBOSS 重新拉起（保持启用状态）。
7. **保留 SSH 或 USB 键盘退路**：异常时停插件、跑 cleanup，再断电重启中控。