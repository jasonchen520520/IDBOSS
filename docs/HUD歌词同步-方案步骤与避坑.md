# HUD 歌词同步：方案、步骤、文件与避坑

> 适用：一汽-大众 ID.3 / ID.4（ICAS3 Gen1，固件 2978 / 2995 / 3001）。2026-12-23 在一台 ID.4 CROZZ（3001）上实车跑通并在 AR-HUD 远场看到歌词，本页只写可复用的做法，不含任何车辆隐私信息。
>
> 风险：改的是原厂 AR 启动链路。装前必须有 root + SSH，**驻车时操作**，并保留回滚脚本。出问题自负，详见仓库 `DISCLAIMER.md`。

## 1. 它是什么、能做什么

- 在 AR-HUD 上显示**当前歌曲名/歌词行**，数据来自车机 CarPlay / CarLife 的播放会话（车机本机 `http://[::1]:49533/smartphoneintegration/playbackItems/`），不是手机另装 App 推送。
- 不保存歌词画面、不落盘截图：`hud_daemon` 只把当前文字算成矩形列表，写入 `/dev/shm/hud_rect.bin`；预加载库 `libar_hud.so` 在 AR 每次交换缓冲前直接叠到原厂画面。
- 不修改固件文件，不包含任何厂商二进制。需要原车本来就有 AR-HUD 和可用的原厂 AR_Creator。
- 已验证：实车能看到 CarPlay 播放时的歌词行，且 v81 的圆形红绿灯占位旁的歌词排版正常；**不是逐字滚动歌词**，源端只给歌名/曲名时只显示那一行。
- 已知限制：
  - 依赖车机自带的 CarPlay/CarLife 会话，手机断开或停止播放约 1.5 秒后歌词消失。
  - 不同音乐 App 提供的 `title` 字段不同，有的显示歌名+歌手，有的只显示歌名。
  - 这是 AR-HUD 远场叠加层（约 10 米），**放不进原厂车速表那个近景框**；硬挪会错位/重影。
  - 本包不包含“原厂欢迎图提亮”补丁，如需原有亮度补丁请自行处理，不属于本包。

## 2. 方案原理

```
CarPlay/CarLife 播放会话 --(30ms 轮询)--> hud_daemon
        (HTTP localhost:49533)                |
                                              +--> /dev/shm/hud_rect.bin
                                              |         |
                                              |         v
                                              |   libar_hud.so (LD_PRELOAD 进 AR_Creator)
                                              |         |
                                              |         v
                                              +--> AR-HUD 远场叠加（歌词/圆灯）
```

1. **`hud_daemon`**：Go 静态 arm64 程序。开一个本机 HTTP 服务（默认 `8100`，`/state`、`/panel`、`/lyric`、`/light`、`/light/off`、`/on`、`/off`、`/toggle`、`/level`）。每 30 ms 轮询播放接口，把歌名按字体轮廓算成矩形列表，写入 `/dev/shm/hud_rect.bin`。同时每秒尝试读 CarPlay/CarLife 导航 JSON；若返回里有红绿灯颜色+倒计时就更新，失败不影响歌词。
2. **`libar_hud.so`**：通过 `LD_PRELOAD` 注入原厂 `AR_Creator`，拦截 EGL 交换缓冲，把矩形列表画进 AR 画面。支持 `/dev/shm/hud_off` 急停（存在该文件就不画，立刻还原原厂画面）。
3. **启动链路**：
   - `/data/lge/ar_creator/imu/imu.txt`：包装原厂 `AR_Creator`，设置 `LD_PRELOAD=/data/lge/ar_creator/imu/libar_probe.so`、`HUD_MODE=overlay`、`HUD_SLEEP_PUMP=1`。
   - `/vw/ar_start_wait.sh`：等 weston + `MIBMain` 就绪后再等 10 秒启动 AR；`imu.txt` 被改坏时自动回落原厂 `ar_run.sh`。
   - `/vw/arcreator_override.conf` + `/run/systemd/system/arcreator.service.d/override.conf`：把原厂的 `FailureAction=reboot-immediate` 改成 `FailureAction=none`，并清空 `ExecStartPre`；这是**防无限重启/防重启整车**的关键。
   - `/vw/hmiroot.sh`：HMI 启动时重新复制 override 到 `/run`（`/run` 是内存盘，重启会丢）并拉起 `start_hud.sh`。
4. **默认布局参数**：`HUD_BITMAP=0`（走矩形通道，不走位图大帧）、`HUD_FRAME=/dev/shm/hud_rect.bin`、`HUD_LYRIC_MAIN_Y=450`。无红绿灯时歌词从 X=560 起、宽 1040；有红绿灯时歌词从 X=634 起、宽 760，给左侧圆灯让位。

## 3. 文件清单

| 文件 | 作用 |
|---|---|
| `packages/hud-lyric-sync-0.1.0.tar.gz` | 一键包（包含本目录全部运行文件与源码） |
| `plugins/hud-lyric-sync/hud_daemon` | arm64 守护（v81，sha256 `decdc754…7005`） |
| `plugins/hud-lyric-sync/libar_hud.so` | AR 叠加注入库（sha256 `95510768…f9842`） |
| `plugins/hud-lyric-sync/install.sh` | 安装+备份+失败自动回滚+注入验收 |
| `plugins/hud-lyric-sync/uninstall.sh` | 恢复原厂 AR 与 HMI 钩子 |
| `plugins/hud-lyric-sync/start_hud.sh` / `stop_hud.sh` | 启停歌词守护（有红绿灯包时会顺带拉起抓屏） |
| `plugins/hud-lyric-sync/cleanup_cache.sh` | 清临时抓屏与过大日志，防止占满内存盘/小分区 |
| `plugins/hud-lyric-sync/ar_start_wait.sh` | 等待 HMI 就绪再启 AR，失败回落原厂 |
| `plugins/hud-lyric-sync/src/` | Go 源码、`ar_hud.c`、内嵌粗体字体 `NotoSC-Bold-Sub.ttf`、`build.sh` |

## 4. 实施步骤（照做）

### 4.1 准备

- 车机已 root、能 SSH；固件为 ICAS3 Gen1（2978/2995/3001）。
- **驻车、挡位 P、电子手刹拉起**。安装会重启 `arcreator.service`，HUD 会闪一下，行驶中不要执行。
- 把 `hud-lyric-sync-0.1.0.tar.gz` 传到车机 `/tmp/` 并解压：

```sh
mkdir -p /tmp/hud-lyric-sync
tar -xzf /tmp/hud-lyric-sync-0.1.0.tar.gz -C /tmp/hud-lyric-sync --strip-components=1
ls /tmp/hud-lyric-sync
```

### 4.2 安装

```sh
CONFIRM=YES sh /tmp/hud-lyric-sync/install.sh
```

脚本会做这些事：

1. 停掉旧 `hud_daemon`，备份旧文件到 `/data/local/hud/backup_<时间>/`；
2. 安装 `hud_daemon` 到 `/data/local/hud/hud/hud_daemon`，写 `start_hud.sh`、`stop_hud.sh`、`cleanup_cache.sh`；
3. **只备份一次**原厂 `imu.txt` 到 `/data/local/hud/imu.txt.orig`，备份 `/vw/hmiroot.sh` 到 `/data/local/hud/hmiroot.sh.orig`；
4. 用 `cat` 覆写保留 SMACK 标签，安装注入库、写 `imu.txt` 包装、写 `/vw/ar_start_wait.sh` 和 `FailureAction=none` override；
5. 往 `/vw/hmiroot.sh` 幂等插入两行启动钩子（已有就不重复插）；
6. 重启 `arcreator.service`，等 `libar_probe.so` 出现在进程 maps 里，再拉起 `hud_daemon`。

看到 `INJECT_OK daemon_pid=...` 即成功。若输出 `INJECT_FAIL`，脚本会**自动恢复原厂 `imu.txt`、删 override、恢复 `hmiroot.sh`、重启回原厂 AR**，不会把车留在启动循环里；此时保留 `/tmp/ar_override.log` 与备份目录再排查。

### 4.3 验收

```sh
pidof hud_daemon
grep libar_probe.so /proc/$(systemctl show -p MainPID --value arcreator.service)/maps
systemctl show arcreator.service -p FailureAction -p ExecStart
curl -s http://127.0.0.1:8100/state
```

- `pidof hud_daemon` 有 PID。
- `grep` 能匹配到 `libar_probe.so`。
- `FailureAction=none`。
- 打开 CarPlay/CarLife 播放一首歌，HUD 歌词位置出现当前曲名/歌词；切歌后 1~2 秒内更新；暂停/断开约 1.5 秒后消失。
- 急停验证（可选）：`touch /dev/shm/hud_off` 应立刻回到原厂画面；`rm -f /dev/shm/hud_off` 恢复叠加。
- 重启车机后再检查一次上面四项，确认 `/vw/hmiroot.sh` 钩子生效（`/run` 下的 override 已被重新复制）。

### 4.4 停用 / 卸载

- 临时关闭歌词：`curl -s -X POST http://127.0.0.1:8100/off` 或 `touch /dev/shm/hud_off`。
- 完整恢复原厂：`sh /tmp/hud-lyric-sync/uninstall.sh`，看到 `STOCK_OK` 即已还原。

## 5. 避坑（都是实际踩过的）

1. **不要去掉 `FailureAction=none`**。原厂 unit 是 `FailureAction=reboot-immediate`，AR 一旦启动失败会直接重启整车；改 override 时必须同时 `ExecStartPre=` 清空原厂预启动。
2. **`/run` 下的 override 会随重启丢失**。所以必须有 `/vw/arcreator_override.conf` + `/vw/arcreator_install_override.sh`，并在 `/vw/hmiroot.sh` 里幂等重新复制；不写回去，重启后 HUD 直接没有，但不会无限重启。
3. **`imu.txt` 不能 `rm` 后重写**。要用 `cat >` 覆盖保留 SMACK 标签，否则原厂程序可能无权执行；原文件先 `cp -p` 备份。
4. **不要同时装多套 HUD 注入**。`hud-inject`、旧 `hud-lyric-bt`/`hud-lyric-cp`/`hud-lyric-cl` 和本包会抢同一个 `/dev/shm/hud_rect.bin`、`imu.txt`、8100 端口。先 `pidof hud_daemon`、检查 `/data/lge/ar_creator/imu/imu.txt`，只留一套。
5. **启动顺序要等 HMI**。`weston`/`MIBMain` 没起来就 exec AR，会失败退出；所以 `ar_start_wait.sh` 等到就绪后再 sleep 10 秒，且失败回落原厂 `ar_run.sh`。
6. **不要开 `HUD_BITMAP=1` 走旧位图通道**。那是大帧方案，吃 `/dev/shm` 和带宽，现在统一用矩形通道 `HUD_BITMAP=0`。
7. **不要把灯光/歌词往车速表近景里塞**。车速表是原厂近景固定层，没有注入入口；我们只能写 AR 远场叠加层（约 10 米），硬挪会错位、重影，歌词与圆灯放在远场同行最稳。
8. **HUD 显示不是原厂 UI 的“改写”**。原厂 AR 仍会正常绘制，我们是在每次 swap 前补画矩形；如果原厂界面改版或遮挡层出现，先看 `/proc/<arcreator_pid>/maps` 是否还有 `libar_probe.so`，再查 `/data/local/hud/hud.log` 和 `/tmp/ar_override.log`。
9. **临时抓屏和日志要清**。本包没有把歌词/截图写到 `/data`；但调试抓屏、旧版本二进制、日志会留在 `/tmp`（tmpfs 也是内存）或 `/data/local/hud`。`cleanup_cache.sh` 会在启动/停止时删除临时抓屏、清空超过 1 MB 的日志，不会动正在用的 `/dev/shm/hud_rect.bin`。自己手动抓的测试 PNG 用完立刻 `rm`。
10. **不要在 `/data` 大量保存截图或旧安装包**。本机 `/data` 只有约 1 GB，写满会影响车机其它日志和配置；测试文件放 `/tmp` 且当场删。
11. **不要改动 `wlan_startup.sh` / `boot-root.sh` 来“顺便自启”**。联网启动脚本改坏会导致热点/SSH 都进不去；本方案只动 `/vw/hmiroot.sh` 的幂等两行和 AR 启动相关文件。
12. **“歌词同步”不是“逐字歌词”**。车机播放会话一般只有当前曲名/标题，没有 LRC 时间轴；不要期待逐字滚动。若源端只有歌名就只显示歌名，这是数据源限制，不是 HUD 丢字。
13. **回滚优先用 `uninstall.sh`**，不要手动删一堆文件后重启；手动删容易漏 `/run` override 或 `/vw/hmiroot.sh` 钩子。急停单文件开关是 `/dev/shm/hud_off`。

## 6. 验证状态

- 已在 ID.4 CROZZ 2021（ICAS3 Gen1，3001）实车验证：CarPlay 播放时 HUD 歌词显示、切歌刷新、v81 圆形红绿灯旁的歌词排版、`FailureAction=none` 覆盖、`/proc/<pid>/maps` 注入、`uninstall` 回原厂。
- 未逐项验证：不同手机/不同音乐 App 的 `title` 字段差异；车机重启多次后的稳定性（重启后请按 4.3 自查一遍）；其它年款/固件（2978/2995）未实车验证，自行测试。