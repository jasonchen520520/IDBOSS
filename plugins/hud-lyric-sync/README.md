# HUD 歌词同步（hud-lyric-sync 0.1.7）

> 状态：**实车验证终态（ID.4 CROZZ 固件 3001 / HMI HCN1.1.153 / 1560×700 / AR-HUD）**。
> 核心件锁定：探针 build55（91,480B，md5 `558d66773f139090703d222d05bef4cb`）；daemon（sha256 `5b408569…06b7b`）；看守 v4；歌词主行 Y=440、红绿灯 X=560/Y=655/尺寸 46。
> 未上架 IDBOSS 商店，手动安装；须 root + SSH，**驻车 P 挡时操作**。

把 CarLife 当前播放项（歌名/歌词行）和导航红绿灯倒计时投到原厂 AR-HUD 远场层，不落盘截图、不存歌词缓存。**不是逐字 LRC 歌词**，显示的是播放会话给的标题行。

- 从零到上完整手册（含 root/SSH/ADB/避坑/完整性核查）：**[docs/HUD歌词同步-方案步骤与避坑.md](../../docs/HUD歌词同步-方案步骤与避坑.md)**
- 一键包：`packages/hud-lyric-sync-0.1.7.tar.gz`

## 0.1.7 修复

- **歌词不再左右跳**：去掉红绿灯状态切换时把歌词中心从 560 挪到 634 的逻辑；歌词恒定居中在 X=560、宽 1040，红绿灯在 Y=655 下方独立显示。daemon sha256 `5b408569e00b…06b7b`（md5 `984ba1e48d074dac7c19c5999244b2e5`）。
- 相对 0.1.6 其余内容不变（0.1.6 补齐项如下）。

## 0.1.6 相对 0.1.5 补齐了什么

1. 安装脚本补齐 `boot_hud.sh`、`blank_welcome_1225x490.png`、`patch_ar_creator.py`：自动生成保留欢迎亮度的补丁本体（本车原厂 AR_Creator 4 字节打补丁，MD5 应为 `9855e70f…`），不再依赖手工已有文件。
2. 自动把空白欢迎图 `mount --bind` 挂上，并幂等写入 `/lge/app_rw/wlan/boot-root.sh` 的 `IDBOSS-HUD` 开机钩子；`uninstall.sh` 会移除钩子并还原。
3. `start_hud.sh` 参数改为实车终值：`HUD_LYRIC_MAIN_Y=440`、`HUD_LIGHT_X=560`、`HUD_LIGHT_Y=655`、`HUD_LIGHT_SIZE=46`；去掉自动 `/on`（由看守在会话连上时发，避免断开清屏后被重新开启）。
4. 包内 `hud_watcher.sh` 为 v4、`cleanup_cache.sh` 为终版（v4 会话准入、清屏停后台、清缓存、空闲不拉任何东西）。

## 快速命令

```sh
mkdir -p /tmp/hud-lyric-sync
tar -xzf /tmp/hud-lyric-sync-0.1.7.tar.gz -C /tmp/hud-lyric-sync --strip-components=1
CONFIRM=YES sh /tmp/hud-lyric-sync/install.sh
# 看到 INJECT_OK 即成功；失败自动回滚原厂 AR 与钩子
```

验收：

```sh
sh /data/local/hud/hud_doctor.sh
pidof hud_daemon hud_watcher
grep libar_probe.so /proc/$(systemctl show -p MainPID --value arcreator.service)/maps
systemctl show arcreator.service -p FailureAction   # 必须是 none
curl -s http://127.0.0.1:8100/state
```

急停：`touch /dev/shm/hud_off`；恢复：`rm -f /dev/shm/hud_off`；完整恢复原厂：`sh /tmp/hud-lyric-sync/uninstall.sh`。

## 关键避坑

1. 原厂 `arcreator.service` 是 `FailureAction=reboot-immediate`；本包改成 `none` 并清空 `ExecStartPre`，靠 `/vw/arcreator_override.conf` + `/vw/hmiroot.sh` + `/run` drop-in 持久化，**别删 `/vw` 两处**。
2. `imu.txt` 用 `cat >` 覆写保留 SMACK，不要 `rm` 后新建；原厂备份 `/data/local/hud/imu.txt.orig`。
3. 探针锁定 build55，不要用重编的 build56dbg/62/63（读回自检/SEGV 已判坏）。
4. 不要删 `/dev/shm/hud_rect.bin`；清屏靠写空帧。
5. 看守只允许动我方 `hud_daemon`/`light_capture`，空闲时只读探测，**不得拉起任何东西/不碰 AR_Creator/不重启**。
6. 红绿灯、亮度补丁（本包自动生成）、空白欢迎图、开机钩子都在 0.1.7 内；厂商 AR 二进制不随包分发，由本车原厂文件 4 字节打补丁得到。
