# IDBOSS HUD 歌词同步（IDBOSS 插件入口）0.4.0

- 插件 ID：`hud-lyric-sync`
- 依赖：先安装 `hud-lyric-sync-0.4.0.tar.gz` 本体到 `/data/local/hud/`。
- 作用：在 IDBOSS 插件页登记并托管 `/data/local/hud/hud_watcher.sh`；启用/升级时同步 daemon、`bt_hud_lyric.py`、`hud_watcher.sh`、`start_hud.sh` 等运行文件。
- 歌词来源：手机蓝牙媒体（AVRCP 媒体通知）与 CarPlay/CarLife，共用同一条 AR-HUD 歌词链；只显示在 AR-HUD，不投中控屏。
- 红绿灯倒计时：已移除，`HUD_CAPTURE=0`，不抓屏、不落截图。
- 亮度/开关面板：`http://<车机IP>:8100/panel`（daemon 监听 0.0.0.0:8100）；状态：`http://127.0.0.1:8100/state`。
