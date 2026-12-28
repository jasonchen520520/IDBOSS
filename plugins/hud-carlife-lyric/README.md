# IDBOSS HUD CarLife歌词（0.1.0）

> 状态：**ID.4 CROZZ / 固件 3001 / HMI HCN1.1.153 / AR-HUD**。
> 这是拆分后的独立插件②：**只管 CarLife 连接车机播放歌曲时的歌词上 AR-HUD**。另有独立插件①「IDBOSS HUD 蓝牙歌词」只管手机蓝牙媒体，两者互不替代，可同时启用但各管各的来源。
> 红绿灯倒计时已移除：`HUD_CAPTURE=0`，不抓屏、不落截图；车机日志不写歌词正文；歌词只投 AR-HUD，不投中控屏。

## 管什么

- CarLife 会话已连接（49533 `phoneInstances` 或 `smartphoneIntegrationSessions` 的 `data` 非空）→ 自动拉起/切换 `hud_daemon`（`HUD_DISABLE_PLAYBACK=0`，开启 daemon 的 CarLife 播放轮询）、`POST /on`。
- CarLife 播放中读取当前歌词行并推 `/lyric`：保留 0.2.9 修正，遇到 `title=当前歌词行、artist=歌名 — 歌手` 直接采用当前行，不再按 LRC 时间轴错推。
- 断开两轮确认后：若蓝牙歌词插件未活跃则 `/off`、停 `hud_daemon`、回填空帧、清缓存；若蓝牙插件仍在播放则保留 daemon 给它，不误杀。
- 锁车后再上车：CarLife 重新连接后看守自动拉起 daemon 并 `/on`。
- 红线：只启停我方 `hud_daemon`；播放中仅当 `arcreator.service` 失效且 `FailureAction=none` 时受控重启该单服务（20 秒冷却、最多 5 次）；绝不整机重启、不碰原厂 `vw-hmi`。

## 文件

- `carlife_watcher.sh`：本插件专用 CarLife 看守（锁 `/data/local/hud/carlife_watcher.lock`，日志 `/data/local/hud/carlife_watcher.log`）。
- `hud_common.sh`：两个插件共用的连接判定/清屏/空闲收尾/AR 自愈函数。
- `hud_daemon`、`libar_hud.so`、`start_hud.sh`、`stop_hud.sh`、`boot_hud.sh`、`cleanup_cache.sh`、`install.sh`、`uninstall.sh`、`hud_doctor.sh`、`patch_ar_creator.py`、`blank_welcome_1225x490.png`、`ar_start_wait.sh`：HUD 公共核心与安装/回退件（本包不含 `bt_hud_lyric.py`）。
- `idboss/manifest.json`、`idboss/run.sh`：IDBOSS 商店入口；启用/自启时把公共核心与 `carlife_watcher.sh` 同步到 `/data/local/hud` 并拉起 CarLife 看守。

## 安装与验收

1. 先装 IDBoss 底座并验收 SSH + 商店 8091；车辆驻车 P 挡。
2. 若装过旧「IDBOSS HUD 歌词同步 0.4.0」：先在插件页停用并卸载旧插件，避免新旧看守同抢 HUD。
3. 首次安装 HUD 注入本体：`CONFIRM=YES sh /data/idboss/plugins/hud-carlife-lyric/install.sh`（已装过 HUD 本体的跳过；安装会重启 `arcreator.service`，HUD 闪一下）。
4. 商店 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「IDBOSS HUD CarLife歌词」→「在线安装」→ 回插件页「启用」。
5. 验收：`wget -qO- http://127.0.0.1:8100/state` 有返回；CarLife 放歌时 `lyric.text` 随歌词变化；只有 AR-HUD 出歌词，中控屏不出歌词；断开 CarLife 后 HUD 清空且无残留。

## 验证状态（照实）

- CarLife 歌词直读当前行（0.2.9）已实车验证（2026-12-28）；CarLife 歌词自动起停链路在旧版看守验证。
- 本 0.1.0 拆分包的安装脚本、与蓝牙歌词插件并存分工、锁车后再上车整链路未单独实车验收；只做了脚本语法检查与逻辑核对。
- 仅 ID.4 CROZZ 3001/HCN1.1.153；其他固件勿装；保留 SSH 退路。

## 停用/卸载

- 插件页停用即停 CarLife 看守；商店卸载只删插件目录，HUD 注入本体仍在，要回原厂另执行 `uninstall.sh`。
- 不要动「IDBOSS HUD 蓝牙歌词」插件及其看守；两个插件共用公共 HUD 核心，卸载其一不删公共核心，另一个仍可用。
