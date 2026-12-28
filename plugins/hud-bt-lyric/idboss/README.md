# IDBOSS HUD 蓝牙歌词（0.1.0）

> 状态：**ID.4 CROZZ / 固件 3001 / HMI HCN1.1.153 / AR-HUD**。
> 这是拆分后的独立插件①：**只管手机蓝牙连接/蓝牙媒体播放的歌词上 AR-HUD**。另有独立插件②「IDBOSS HUD CarLife歌词」只管 CarLife，两者互不替代，可同时启用但各管各的来源。
> 红绿灯倒计时已移除：`HUD_CAPTURE=0`，不抓屏、不落截图；车机日志不写歌词正文；歌词只投 AR-HUD，不投中控屏。

## 管什么

- 手机蓝牙（A2DP）已连接或蓝牙媒体正在播放 → 自动拉起/切换 `hud_daemon`（`HUD_DISABLE_PLAYBACK=1`，关闭 daemon 的 CarLife 轮询，不会抢 CarLife 的歌词）、拉起 `bt_hud_lyric.py`、`POST /on`。
- `bt_hud_lyric.py` v6.2：`btapp` 匿名 rw 堆 AVRCP 媒体通知 TLV 读取当前歌词行；10Hz 快扫 + 2Hz 全堆 16MB 回退；32 位微秒时间戳回绕纠偏；2.5 秒卡滞自动 resync；0.8 秒 keepalive TTL。
- 断开/停止播放两轮确认后：杀掉 `bt_hud_lyric.py`，若 CarLife 也未活跃则 `/off`、停 `hud_daemon`、回填空帧、清缓存。若同时启用了「IDBOSS HUD CarLife歌词」且 CarLife 仍活跃，自动保留 daemon 给 CarLife。
- 锁车后再上车：蓝牙重新连接/播放后看守自动拉起 daemon 和 `bt_hud_lyric.py` 并 `/on`；不再需要手动开关。
- 红线：只启停我方 `hud_daemon`/`bt_hud_lyric.py`；播放中仅当 `arcreator.service` 失效且 `FailureAction=none` 时受控重启该单服务（20 秒冷却、最多 5 次）；绝不整机重启、不碰原厂 `vw-hmi`。

## 文件

- `bt_watcher.sh`：本插件专用蓝牙看守（锁 `/data/local/hud/bt_watcher.lock`，日志 `/data/local/hud/bt_watcher.log`）。
- `hud_common.sh`：两个插件共用的连接判定/清屏/空闲收尾/AR 自愈函数。
- `bt_hud_lyric.py`：蓝牙歌词读取器（v6.2），运行路径 `/data/local/hud/bt_hud_lyric.py`。
- `hud_daemon`、`libar_hud.so`、`start_hud.sh`、`stop_hud.sh`、`boot_hud.sh`、`cleanup_cache.sh`、`install.sh`、`uninstall.sh`、`hud_doctor.sh`、`patch_ar_creator.py`、`blank_welcome_1225x490.png`、`ar_start_wait.sh`：HUD 公共核心与安装/回退件。
- `idboss/manifest.json`、`idboss/run.sh`：IDBOSS 商店入口；启用/自启时把公共核心、`bt_watcher.sh`、`bt_hud_lyric.py` 同步到 `/data/local/hud` 并拉起蓝牙看守。

## 安装与验收

1. 先装 IDBoss 底座并验收 SSH + 商店 8091；车辆驻车 P 挡。
2. 若装过旧「IDBOSS HUD 歌词同步 0.4.0」：先在插件页停用并卸载旧插件，避免新旧看守同抢 HUD。
3. 首次安装 HUD 注入本体：`CONFIRM=YES sh /data/idboss/plugins/hud-bt-lyric/install.sh`（已装过 HUD 本体的跳过；安装会重启 `arcreator.service`，HUD 闪一下）。
4. 商店 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「IDBOSS HUD 蓝牙歌词」→「在线安装」→ 回插件页「启用」。
5. 验收：`wget -qO- http://127.0.0.1:8100/state` 有返回；手机蓝牙播放歌曲时 `lyric.text` 随歌词逐句变化；只有 AR-HUD 出歌词，中控屏不出歌词；断开后 HUD 清空且无残留。

## 验证状态（照实）

- 蓝牙歌词逐句同步（`bt_hud_lyric.py` v6.2）已在 0.4.0 合并版实车验证（2026-12-28）。
- 本 0.1.0 拆分包的安装脚本、与 CarLife 歌词插件并存分工、锁车后再上车整链路未单独实车验收；只做了脚本语法检查与逻辑核对。
- 仅 ID.4 CROZZ 3001/HCN1.1.153；其他固件勿装；保留 SSH 退路。

## 停用/卸载

- 插件页停用即停蓝牙看守；商店卸载只删插件目录，HUD 注入本体仍在，要回原厂另执行 `uninstall.sh`。
- 不要动「IDBOSS HUD CarLife歌词」插件及其看守；两个插件共用公共 HUD 核心，卸载其一不删公共核心，另一个仍可用。
