# IDBOSS HUD 歌词同步（hud-lyric-sync 0.1.10）

> 状态：**实车验证终态（ID.4 CROZZ 固件 3001 / HMI HCN1.1.153 / 1560×700 / AR-HUD）**。
> 核心件锁定：探针 build55（91,480B，md5 `558d66773f139090703d222d05bef4cb`）；daemon 0.1.10（sha256 `04a4b8c9…80334`）；看守 v5；歌词主行 Y=440、红绿灯 X=560/Y=655/尺寸 46。
> 未上架 IDBOSS 商店，手动安装；须 root + SSH，**驻车 P 挡时操作**。

把 CarLife 当前播放项（歌名/歌词行）和导航红绿灯倒计时投到原厂 AR-HUD 远场层，不落盘截图、不存歌词缓存。**不是逐字 LRC 歌词**，显示的是播放会话给的标题行。

- 从零到上完整手册（含 root/SSH/ADB/避坑/完整性核查）：**[docs/HUD歌词同步-方案步骤与避坑.md](../../docs/HUD歌词同步-方案步骤与避坑.md)**
- 一键包：`packages/hud-lyric-sync-0.1.10.tar.gz`

## 0.1.10 新增（车机屏调歌词亮度）

- **跟随原车 HUD 亮度**：daemon 每 1.5 秒读车机原厂 `displaycontrol` 服务的 `hud` 显示对象亮度（0-100），按 `b×255/100` 映射到歌词亮度。用户在车机屏「车辆 → 内部 → 抬头显示 → 亮度」调原厂 HUD 亮度，歌词跟着变亮/变暗，无需手机。
- **新接口/模式**：`POST /level?level=follow` 切到跟随原车（level=-2，落盘 `hud_pref.json`）；原 `level=auto`（白天/夜间自动）和 0-255 手动仍保留；`GET /state` 新增 `hud_original` 字段显示读到的原厂亮度。原厂接口读不到时自动回退白天/夜间，不影响歌词。
- **实车验证**：`/state` 返回 `"level":-2,"effective":255,"hud_original":100`；歌词出词正常。原厂 HUD 亮度滑条变化联动需实车拨动滑条确认。
- **包**：`packages/hud-lyric-sync-0.1.10.tar.gz`（仅 daemon 与源码/README 变化，其余与 0.1.9 相同）。

## 0.1.9 修复（重启后歌词不丢）

- **现象**：车机重启后进 CarLife 播放歌曲，歌词没出来。现场查实 `arcreator.service` 开机约 9 秒因原厂 `std::stod` 异常退出（状态 `failed`、`MainPID=0`）；`hud_daemon` 有歌词、看守也发了 `/on`，但 AR 渲染进程没起来；旧看守按红线不碰 AR，所以一直不恢复。
- **修复**：看守 v5 增加受控自愈——只在 **CarLife 已连接且 `playbackState=playing`** 时，若 `arcreator.service` 为 `failed`/`inactive` 且 `FailureAction=none`，才重启 `arcreator.service` 单服务；20 秒冷却、连续播放最多 5 次，暂停/断开后重置。没连 CarLife、暂停、断开时只做只读探测，绝不重启 AR；不重启 `vw-hmi`、不做整机重启。
- **实测**：播放中执行 `systemctl stop arcreator.service` 模拟失效，看守 2 秒内拉起 AR，随后 `HUD_RECT_LOAD`/`HUD_RECT_SWAP` 正常、歌词继续同步；未播放/断开路径不会进入重启逻辑。
- **包**：`packages/hud-lyric-sync-0.1.9.tar.gz`。

## 0.1.8 修复

- **歌词不再左右跳**：去掉红绿灯状态切换时把歌词中心从 560 挪到 634 的逻辑；歌词恒定居中在 X=560、宽 1040，红绿灯在 Y=655 下方独立显示。daemon sha256 `5b408569e00b…06b7b`（md5 `984ba1e48d074dac7c19c5999244b2e5`）。
- 相对 0.1.6 其余内容不变（0.1.6 补齐项如下）。

## 0.1.6 相对 0.1.5 补齐了什么

1. 安装脚本补齐 `boot_hud.sh`、`blank_welcome_1225x490.png`、`patch_ar_creator.py`：自动生成保留欢迎亮度的补丁本体（本车原厂 AR_Creator 4 字节打补丁，MD5 应为 `9855e70f…`），不再依赖手工已有文件。
2. 自动把空白欢迎图 `mount --bind` 挂上，并幂等写入 `/lge/app_rw/wlan/boot-root.sh` 的 `IDBOSS-HUD` 开机钩子；`uninstall.sh` 会移除钩子并还原。
3. `start_hud.sh` 参数改为实车终值：`HUD_LYRIC_MAIN_Y=440`、`HUD_LIGHT_X=560`、`HUD_LIGHT_Y=655`、`HUD_LIGHT_SIZE=46`；去掉自动 `/on`（由看守在会话连上时发，避免断开清屏后被重新开启）。
4. 包内 `hud_watcher.sh` 为 v5、`cleanup_cache.sh` 为终版（v4 会话准入、清屏停后台、清缓存、空闲不拉任何东西）。

## 快速命令

```sh
mkdir -p /tmp/hud-lyric-sync
tar -xzf /tmp/hud-lyric-sync-0.1.9.tar.gz -C /tmp/hud-lyric-sync --strip-components=1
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
5. 看守只允许动我方 `hud_daemon`/`light_capture`；只有 **CarLife 播放中、AR 服务 failed/inactive 且 FailureAction=none** 时才受控重启 `arcreator.service` 单服务（20 秒冷却、最多 5 次）；空闲/暂停/断开时只读探测，**不得重启任何东西，不得重启 vw-hmi/整机**。
6. 红绿灯、亮度补丁（本包自动生成）、空白欢迎图、开机钩子、播放中 AR 自愈都在 0.1.9 内；厂商 AR 二进制不随包分发，由本车原厂文件 4 字节打补丁得到。
