# IDBOSS CarPlay / CarLife 全屏 V2.8

> 状态：✅ 已在 ID.4 CROZZ 实车验证（V2.2 全屏验证通过；V2.8 修复 CarLife 黑屏与 App-Connect 选择页被拉宽，源码/包已按实车运行版本收起，V2.8 包尚未单独复测）。
> 适用：一汽-大众 ID.4 CROZZ / 车机软件 `3001` / HMI `HCN1.1.153` / 屏幕 `1560×700`。其他车型/固件不要装。
> 作用：CarPlay 或 CarLife 投屏时自动隐藏左侧栏、铺满中控屏；退回原厂桌面/App-Connect 选择页自动恢复，不拉伸。
> 注意：和「IDBOSS CarLife 全屏」只能二选一，不能同时启用。

## 1. 需要什么（缺一样先别装）

| 项目 | 要求 |
|---|---|
| root | **需要**。写插件、注入 HMI 都要 root；先按《车友安装指南》装好 IDBOSS 底座（底座带 root 权限）。 |
| SSH | **需要**。安装/启用/查日志/清残留都通过 root SSH（车机热点网关常见 `10.173.189.1:22`，以实际为准）。 |
| ADB | **不需要**。本车 3001 没开 5555，本插件也不走 ADB。 |
| USB 有线键盘 | 日常不用；建议车上留一套作救机退路（`Ctrl+Alt+F1` 进 root 控制台可停插件）。 |
| IDBOSS 底座 | **必须先装**，商店能打开 `http://<车机IP>:8091`。 |
| 车机固件 | 必须是 `3001` + `HCN1.1.153` + `1560×700`；CarPlay 还要求原车支持 CarPlay（iPhone+数据线或原厂无线 CarPlay）。安卓手机用 CarLife。 |
| 手机 | iPhone 用能传数据的线；安卓装百度 CarLife。 |
| 车机 Java/HMI | 插件运行时会用原车 `/lge/hmi/jvm/bin/java` 和 `tools.jar` 动态挂载，不需要改原厂 JAR。 |
| 运行依赖 | `sh`、`awk`、`sed`、`grep`、`ps`、`pkill`、`setsid`、`java`（车机自带）、`curl`（验收用）。 |

## 2. 里面有哪些文件/脚本

| 文件 | 用途 |
|---|---|
| `manifest.json` | 商店登记：插件 ID `carplay-carlife-fullscreen-v6`，版本 `2.8`，入口 `run.sh`，进程匹配 `watch.sh`。 |
| `run.sh` | 插件入口。设好 `snap-layout-v2.8.jar`、端口 `47669`、状态/命令文件 `layout16.*`，停掉旧 watcher，写 `ready` 后拉起 `watch.sh`。 |
| `watch.sh` | 专职盯屏看守。发现 CarPlay/CarLife 投屏就注入 HMI 改全屏几何；全屏后不重复刷新（V2.8 防黑屏）；遇到 App-Connect hub 页做 `hubfix` 回正；退出/回原厂自动恢复。 |
| `snap-layout-v2.8.jar` | 注入 HMI 的布局代理（当前运行版）。 |
| `attach-loader.jar` | 动态 attach 挂载器，把布局代理装进 HMI 进程。 |
| `tree-dump.jar` | 排查用，导出 HMI 视图树（平时不用）。 |
| `src/SnapLayoutAgentV7.java` | 布局代理源码（V2.8 对应源码）。 |
| `cleanup.sh` | 商店停用/清残留用：停 `watch.sh`、删 `watch.pid` 和 `ready` 标记。 |
| `install_hook.sh` | **仅手动老部署**用：把启动命令写入 `/vw/hmiroot.sh`（依赖 `/vw/carplay-fs`）；商店安装不用执行。 |
| `rollback.sh` | **仅手动老部署**用：停止 `/vw/carplay-fs/watch.sh`、摘掉 `carplay-fullscreen-hook` 钩子、检查还原原厂 JAR，然后重启车机。 |
| `README.md` | 本说明。 |

## 3. 安装前清旧版

1. 到商店「插件」页，把旧的 `carplay-fullscreen`、旧 V2.2 包、以及另一个「IDBOSS CarLife 全屏」停用并卸载，**只留这一个全屏插件**。
2. 如果以前手动装过 `/vw/carplay-fs`：先执行 `sh /vw/carplay-fs/rollback.sh`，再删 `rm -rf /vw/carplay-fs`，避免两个看守抢 HMI。
3. 检查 PID：`ps -ef | grep -E 'watch\.sh|snap-layout' | grep -v grep`，应该没有残留。

## 4. 安装步骤

### 方式 A：商店在线安装（推荐）

1. 车机连手机热点或家里 Wi-Fi。
2. 浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」。
3. 仓库里只应看到 5 个已保留插件；找到「IDBOSS CarPlay / CarLife 全屏 V2.8」→ 点「在线安装」。
4. 到「插件」页找到它 → 点「启用」。等待 ready 文件出现：

```sh
ssh root@10.173.189.1 'ls -l /data/idboss/tmp/carplay-carlife-fullscreen-v6/ready 2>/dev/null || ls -l /tmp/carplay-fs/ready 2>/dev/null; /data/idboss/idboss list'
```

### 方式 B：SSH 手动安装（商店不可用时）

```sh
# 电脑上把包传到车机
scp -O packages/carplay-carlife-fullscreen-v6-2.8.tar.gz root@10.173.189.1:/tmp/

# 车机 root shell
mkdir -p /data/idboss/plugins/carplay-carlife-fullscreen-v6
tar -xzf /tmp/carplay-carlife-fullscreen-v6-2.8.tar.gz -C /data/idboss/plugins/carplay-carlife-fullscreen-v6
chmod +x /data/idboss/plugins/carplay-carlife-fullscreen-v6/*.sh
/data/idboss/idboss list
# 未登记时在商店点一次「同步目录」/或按底座方式登记后启用
```

## 5. 启用与验收

1. 连上 iPhone（CarPlay）或安卓（CarLife），打开投屏。
2. 看全屏效果：左侧栏被隐藏、画面铺满 `1560×700`，图标不遮挡、不拉伸；退回原厂界面后恢复原样。
3. SSH 核对进程和日志：

```sh
ps -ef | grep -E 'watch\.sh|snap-layout' | grep -v grep
ls -l /data/idboss/tmp/carplay-carlife-fullscreen-v6/ready
tail -n 30 /data/idboss/plugins/carplay-carlife-fullscreen-v6/watch.log
tail -n 30 /data/idboss/plugins/carplay-carlife-fullscreen-v6/daemon.log
tail -n 30 /data/idboss/plugins/carplay-carlife-fullscreen-v6/attach.log
```

4. 如果日志在 `/tmp/carplay-fs/`（老手动部署），就到 `/tmp/carplay-fs/daemon.log`、`attach.log` 看。

## 6. 停用、卸载、回滚

```sh
# 商店里点停用最省事；命令行彻底停并清残留：
sh /data/idboss/plugins/carplay-carlife-fullscreen-v6/cleanup.sh
rm -f /data/idboss/plugins/carplay-carlife-fullscreen-v6/watch.pid
rm -rf /data/idboss/tmp/carplay-carlife-fullscreen-v6
# 商店卸载后删除插件目录
rm -rf /data/idboss/plugins/carplay-carlife-fullscreen-v6
```

- 停用后若画面仍停在全屏：把车下电、锁车等中控黑屏再上电，HMI 重启就回原厂；不要用 `systemctl restart vw-hmi`。
- 老手动部署用 `sh /vw/carplay-fs/rollback.sh`，然后断电重启车机。
- 回滚只摘运行时注入，不改原厂 JAR；重启 HMI 后自动恢复原厂几何。

## 7. 避坑与红线

1. **禁止 `systemctl stop/restart vw-hmi`**：这台车会触发整车重启。要 HMI 重启就断电锁车再上电（或长按中控电源键重开中控）。
2. **两个全屏插件不能同时开**：V2.8 和 `carlife-fullscreen` 会互相抢布局，只启用一个。
3. **首次注入/更新后要等 30～90 秒**：HMI 启动后动态 attach 需要时间，没立刻全屏先看日志，不要连续重启/重复启用。
4. **不要跑 `install_hook.sh` 到商店安装环境**：它写死的路径是 `/vw/carplay-fs`，商店版由 IDBOSS 拉起，混用会双进程。
5. **V2.8 关键修复**：已全屏时不再每次轮询都刷新几何，避免 CarLife 视频层被反复重排导致黑屏；App-Connect hub 选择页不再被误拉宽。
6. **不要改原厂 HMI JAR**：本方案只做运行时布局调整，退出/停用自动恢复。
7. **CarPlay 不是安卓能用**：安卓只能用 CarLife；车型原厂不支持 CarPlay 的，iPhone 也走不了 CarPlay。
8. **保留 SSH 或 USB 键盘退路**：插件异常时先停 `watch.sh`，再断电重启中控。
9. **只适用 3001 / HCN1.1.153 / 1560×700**：其他固件几何/类名可能不同，不要照装。