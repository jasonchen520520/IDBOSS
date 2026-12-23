# HUD 歌词同步（hud-lyric-sync 0.1.0）

> 状态：**已在 ID.4 CROZZ 2021（3001）实车验证歌词显示/切歌刷新/注入与回滚**；其它年款固件未逐项验证。
> 未上架 IDBOSS 商店，手动安装；须 root + SSH，**驻车时操作**。

把 CarPlay/CarLife 当前播放项作为歌词行投到 AR-HUD 远场层，不落盘截图，不存歌词缓存。

- 完整方案、步骤、避坑：**[docs/HUD歌词同步-方案步骤与避坑.md](../../docs/HUD歌词同步-方案步骤与避坑.md)**
- 一键包：`packages/hud-lyric-sync-0.1.0.tar.gz`

## 快速命令

```sh
mkdir -p /tmp/hud-lyric-sync
tar -xzf /tmp/hud-lyric-sync-0.1.0.tar.gz -C /tmp/hud-lyric-sync --strip-components=1
CONFIRM=YES sh /tmp/hud-lyric-sync/install.sh
# 看到 INJECT_OK 即成功；失败会自动回滚原厂 AR
```

验收：

```sh
pidof hud_daemon
grep libar_probe.so /proc/$(systemctl show -p MainPID --value arcreator.service)/maps
systemctl show arcreator.service -p FailureAction   # 必须是 none
curl -s http://127.0.0.1:8100/state
```

急停：`touch /dev/shm/hud_off`；恢复：`rm -f /dev/shm/hud_off`；完整恢复原厂：`sh /tmp/hud-lyric-sync/uninstall.sh`。

## 关键避坑（详见文档第 5 节）

1. 原厂 `arcreator.service` 是 `FailureAction=reboot-immediate`，本包通过 `/vw/arcreator_override.conf` + `/run` drop-in 改成 `none`，并靠 `/vw/hmiroot.sh` 每次 HMI 启动重新复制；**别删这两处**。
2. `/run` 是内存盘，重启会丢；只改 `/run` 不写 `/vw` 持久钩子，重启后 HUD 会消失。
3. `imu.txt` 必须用 `cat >` 覆写保留 SMACK，不要 `rm` 后重写；原文件备份到 `/data/local/hud/imu.txt.orig`。
4. 不要和 `hud-inject`、旧 `hud-lyric-bt/cp/cl` 同时装，会抢 `/dev/shm/hud_rect.bin` 和 8100 端口。
5. 歌词是 AR 远场叠加层，不能塞进原厂车速表近景框；`HUD_BITMAP=0` 矩形通道不要改回位图。
6. 歌词来自车机播放会话的当前标题，不是逐字 LRC 歌词。
7. 临时抓屏/日志由 `cleanup_cache.sh` 清理，别把截图存 `/data`（车机 `/data` 只有约 1 GB）。
8. 本包不包含厂商 `AR_Creator` 二进制；亮度/欢迎图补丁不随包提供。