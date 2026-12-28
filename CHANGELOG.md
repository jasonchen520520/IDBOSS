# 更新日志

## 2026-12-28 — 仓库大清理：只保留 5 个成功插件 + 全量文档/包更新

- **清理旧插件与旧包**：删除旧合并 `hud-lyric-sync`、其他 12 个未实车验证/未逐项验证的上架插件、8 个未上架验证档案、旧版包、`packages/unverified/`、`packages/hypercar/`、`scratch/`、旧拆解/方案文档。只保留：
  1. `carplay-carlife-fullscreen-v6`（统一收口到 V2.8，删 V2.2 jar/旧包/旧补丁文档）
  2. `carlife-fullscreen` 0.1.2（从包中补回完整插件源码目录）
  3. `weather-card-keepalive` 1.0.0
  4. `hud-bt-lyric` 0.1.0（补入 `install-py311.sh`）
  5. `hud-carlife-lyric` 0.1.0
- **每个插件文档写透**：5 个插件 README 与 manifest `guide` 统一写清适用车型/固件、验证状态、root/SSH/ADB 要求、其他前置依赖、包内每个文件/脚本用途、清旧版、商店与 SSH 手动安装步骤、验收命令、停用/卸载/回滚、避坑红线。
- **包与清单**：重新打包 5 个商店包（V2.8 全屏、CarLife 全屏 0.1.2、天气常驻 1.0.0、HUD 蓝牙歌词 0.1.0、HUD CarLife歌词 0.1.0）与 2 个 HUD 完整源码包；`IDBOSS-1.1.zip` 底座同步清理：`catalog/plugins.tsv` 只留 5 个，`install` 移除旧插件预登记，`store.py`/说明/车友安装说明移除旧插件内容；`index.json` 只留 5 条并更新 V2.8 文件名/哈希/大小；`packages/CHECKSUMS.txt` 重算；根 README、`plugins/README.md`、`packages/README.md`、`docs/` 总览同步更新。
- **验证状态照实**：全屏 V2.2、CarLife 全屏 0.1.2、天气卡片 1.0.0 已实车验证；V2.8 全屏按实车部署记录收起，包未单独复测；HUD 两个 0.1.0 拆分包的底层功能（蓝牙 v6.2 / CarLife 0.2.9）已实车验证，拆分包装/并存/锁车恢复链路待单独实车复验。

## 2026-12-28 — HUD 歌词拆成两个独立插件 0.1.0（IDBOSS HUD 蓝牙歌词 / IDBOSS HUD CarLife歌词）

- 按用户要求把原合并版拆成两个互相独立的商店插件，显示名均以 `IDBOSS` 开头，可单独装、也可同时启用：
  - `hud-bt-lyric` —「IDBOSS HUD 蓝牙歌词」：只管手机蓝牙连接/蓝牙媒体播放，`bt_watcher.sh` 看守；运行 daemon 时 `HUD_DISABLE_PLAYBACK=1` 关闭 CarLife 轮询。
  - `hud-carlife-lyric` —「IDBOSS HUD CarLife歌词」：只管 CarLife 连接车机播放，`carlife_watcher.sh` 看守；`HUD_DISABLE_PLAYBACK=0` 开启 CarLife 轮询。
- 两个看守各自独立锁/日志，一边断开时另一边活跃则保留 daemon；两边都空闲才清屏停后台清缓存；`run.sh` 只同步/重启本插件看守，清掉旧合并 `hud_watcher.sh`。
- 红绿灯倒计时保持移除：`HUD_CAPTURE=0`，不抓屏、不落截图、日志不写歌词正文。
- 蓝牙逐句同步（v6.2）与 CarLife 直读当前行（0.2.9）已实车验证；拆分包安装/共存/锁车后再上车整链路未单独实车验收。