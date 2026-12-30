# IDBOSS ID4 CarLife 全屏 V14

> 状态：✅ ID.4 CROZZ / 3001 / HMI HCN1.1.153 / 1560×700 实车跑过、问题最少的一版（V14 基线）。
> 作用：CarLife 连接后把画面铺满整屏（1558×696）、盖掉左侧 195px 原厂侧栏，退出后恢复原厂界面。只处理 CarLife，不主动拉宽 CarPlay。
> 14.1 修复：① 进 CarLife 后左上角残留的原厂左侧竖栏「时间/温度」字印——原 V14 的周期重藏写在 `ovTick()` 里，且被 `/vw/carplay-fs/ovbar-v14.off` 提前返回挡住；HMI 不会把隐藏级联到左栏子节点，时钟一刷新文字层又显示出来。14.1 在 HMI 线程每 120ms 重藏已记录的字层、每秒整树复查并重绘，早退开关只影响浮层逻辑，不再影响字印。
> 仍保留：CarLife 图标偏小、点进去约 0.5 秒铺满并有一次拉扯（根因是没改原厂 viewhandler.jar 分辨率，纯运行时拉大；根治要静态补丁 jar，待做）。
> 仓库只保留这一版 CarLife 全屏；旧 V2.2 / V2.8 / 上游 0.1.2 已全部删除，不要和任何旧全屏插件同时启用。

## 1. 需要什么（缺一样先别装）

| 项目 | 要求 |
|---|---|
| root | **需要**。挂载 HMI 动态代理、写插件/日志/状态都要 root；先按《车友安装指南》装好 IDBOSS ID4 底座。 |
| SSH | **需要**。安装/启用/查日志/清残留/手动 cleanup 都走 root SSH（车机热点网关常见 `10.173.189.1:22`，以实际为准）。 |
| ADB | **不需要**。本车 3001 没开 5555，本插件不走 ADB。 |
| USB 有线键盘 | 日常不用；建议留一套救机（`Ctrl+Alt+F1` 进 root 控制台可停插件）。 |
| IDBOSS ID4 底座 | **必须先装**，商店 `http://<车机IP>:8091` 可打开。 |
| 车机固件 | 只适用 ID.4 CROZZ / 软件 `3001` / HMI `HCN1.1.153` / 屏幕 `1560×700`；其他固件不要装。 |
| 手机/线 | 安卓手机装百度 CarLife（或手机自带 CarLife），USB 线要能传数据；无线按原车方式。 |
| 车机 Java/HMI | 运行时用原车 `/lge/hmi/jvm/bin/java` 和 `tools.jar` 动态挂载，不改原厂 JAR、不改原厂文件。 |
| 运行依赖 | 车机 `sh`、`awk`、`sed`、`grep`、`tr`、`ps`、`pkill`、`readlink`、`curl`（验收/状态用）、原车 Java + `tools.jar`。 |

## 2. 里面有哪些文件/脚本

| 文件 | 用途 |
|---|---|
| `manifest.json` | 商店登记：ID `carlife-fullscreen-v14`，显示名「IDBOSS ID4 CarLife 全屏 V14」，版本 `14.1`，type `agent`，入口 `run.sh`，清理 `cleanup.sh`，匹配进程 `watch.sh`，`enabled:false`/`autostart:false`（装完手动启用）。 |
| `run.sh` | 插件入口：设置 `snap-layout-v3.5f.jar`、`PORT=47671`、`POLL=0.10`、`layout14.cmd/status/lock`、`factory.state`，写 `ready`，拉起 `watch.sh`。 |
| `watch.sh` | v3.5 主看守（带 `early_enter`）：每 0.10 秒轮询 displaymanagement 的 CarLife 画布，通过 attach loader / 常驻 daemon 下发全屏或原厂布局；处理空调/菜单浮层与 HMI 重启自愈。 |
| `snap-layout-v3.5f.jar` | V14f 布局代理（39,871 B，md5 `26d82df3815154b439f4c0c10d023904`，类名 `SnapLayoutAgentV14f`），在 V14 基础上修复字印重藏；attach 进 HMI JVM 改运行时布局。 |
| `attach-loader.jar` | 与 V14 配套的挂载器（`carplay.loader.AttachLoader`，1,640 B）。 |
| `SnapLayoutAgentV14f.java` | V14f 源码（含字印重藏修复；旧 V14 源码已被替换）。 |
| `cleanup.sh` | 停用/清理：先杀本插件 `watch.sh`、删 `watch.pid`/`ready`，再尽力 attach `action=factory` 拉回原厂布局，写 `cleanup.status` 为 `CLEAN`。 |
| `README.md` | 本说明。 |

## 3. 安装前清旧版

1. 商店「插件」页把旧 CarLife 全屏（V2.2/V2.8/上游 0.1.2）及旧 `carplay-fullscreen` 停用并卸载；仓库已删除这些旧版本，车上装过的也要清掉。
2. 手动装过 `/vw/carplay-fs` 或 `/data/carlife-fs` 的：先停掉旧 `watch.sh`/`run.sh`，摘掉 `/vw/hmiroot.sh` 里旧钩子（按旧说明 rollback），再删旧目录；不要和新 V14 同时跑。
3. 检查无残留：`ps -ef | grep -E 'watch\.sh|snap-layout|attach-loader' | grep -v grep`。

## 4. 安装步骤

### 方式 A：商店在线安装（推荐）

1. 车机连手机热点/家里 Wi-Fi。
2. 浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」。
3. 同步后应只看到 6 个插件；找到「IDBOSS ID4 CarLife 全屏 V14」→「在线安装」。
4. 回「插件」页点「启用」。等 30～60 秒让它 attach 进 HMI。
5. SSH 核对：

```sh
ssh root@10.173.189.1 'idboss list; ls -l /data/idboss/tmp/carlife-fullscreen-v14/ready 2>/dev/null || ls -l /tmp/carlife-fullscreen-v14/ready 2>/dev/null'
```

### 方式 B：SSH 手动安装（商店不可用时）

```sh
scp -O packages/IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz root@10.173.189.1:/tmp/
ssh root@10.173.189.1
mkdir -p /data/idboss/plugins/carlife-fullscreen-v14
tar -xzf /tmp/IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz -C /data/idboss/plugins/carlife-fullscreen-v14
chmod +x /data/idboss/plugins/carlife-fullscreen-v14/*.sh
idboss list   # 商店同步/登记后启用，或按底座方式登记
```

## 5. 使用与验收

1. 手机打开百度 CarLife，用能传数据的 USB 线连前排数据口（无线按原车方式）。
2. 车机点「App-Connect」→「Baidu CarLife」。
3. 点进去等约 0.5 秒自动铺满：左侧 195px 侧栏被盖住；高德导航/音乐画面完整、触摸与方向键正常；切空调/菜单浮层再回来保持铺满。
4. 退出 CarLife：恢复原厂界面和侧栏。
5. 连续进出 3 次都正常；车机重启后再连 CarLife 仍自动铺满。
6. SSH 查日志：`tail -n 50 /data/idboss/plugins/carlife-fullscreen-v14/watch.log`、`daemon.log`、`attach.log`；老手动路径日志在 `/tmp/carlife-fullscreen-v14/` 时到对应目录看。

## 6. 停用、卸载、回滚

```sh
# 1) 商店「插件」页点停用（直接结束进程，不自动跑 cleanup）
# 2) 规范清理并恢复原厂布局（不重启也行）：
cd /data/idboss/plugins/carlife-fullscreen-v14
PLUGIN_DIR="$PWD" PLUGIN_TMP_DIR=/data/idboss/tmp/carlife-fullscreen-v14 sh ./cleanup.sh
cat /data/idboss/tmp/carlife-fullscreen-v14/cleanup.status   # 期望 CLEAN
# 3) 彻底卸载：商店点卸载，再整车下电锁车再上电一次，清掉 HMI 内存里的 agent
```

- 停用后画面仍全屏：整车下电锁车再上电即可回原厂（禁止 `systemctl restart vw-hmi`）。
- 回滚不改原厂 JAR/文件，只恢复运行时布局。

## 7. 避坑与红线

1. **禁止 `systemctl stop/restart vw-hmi`**：这台车会触发整车重启；要重启中控就下电锁车再上电或长按中控电源键。
2. **只能留这一版全屏**：不要再装旧 V2.2/V2.8/上游 0.1.2/旧 `carplay-fullscreen` 或 `/vw/carplay-fs` 手动钩子。
3. **只 3001 / HCN1.1.153 / 1560×700 实车跑过**：其他固件几何/类名可能不同，不要照装。
4. **商店停用不会自动跑 cleanup.sh**：要规范恢复原厂按第 6 节跑 `cleanup.sh` 看 `CLEAN`。
5. **首次/更新后等 30～60 秒**：动态 attach 需要时间，没立刻全屏先看日志，不要连续重复启用。
6. **14.1 已修字印**：左上角原厂左侧竖栏时钟/温度字印进入后会被持续隐藏（等待实车复验）；剩下的图标偏小与点进约 0.5 秒拉扯，根因是没改原厂 viewhandler.jar，纯运行时拉大，后续用静态补丁根治。
7. **保留 SSH 或 USB 键盘退路**：异常时先停插件跑 cleanup，再断电重启中控。