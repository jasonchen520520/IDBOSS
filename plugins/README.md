# 插件总览（8 个插件）

2026-12-31 起 `plugins/` 下保留 8 个插件目录：7 个功能插件 + 1 个底座更新（新增「打转向自动360」）；旧版、有 bug 的 CarLife 全屏目录全部删除。IDBOSS ID4 商店 `index.json` 与下面一致。

| 插件 | 版本 | 分类 | 状态 | 适用 | root/SSH/ADB | 详细说明 |
|---|---|---|---|---|---|---|
| [IDBOSS ID4 底座更新](selfupdate/README.md) | 1.0.2 | 系统 | 底座工具，装一次；1.0.2 起商店显示「本次更新了什么」、更新中心比对界面版本 | ID.4 CROZZ 3001 | root 需要 / SSH 需要（或旧商店直接在线装）/ ADB 不需要 | [README](selfupdate/README.md) |
| [IDBOSS ID4 打转向自动360](turn360-blink/README.md) | 1.0.0 | 车机功能 | 左转向 0~14 km/h 实车 4/4 弹出；停灯 10s 自动关、速度锁存 ≤10 km/h 重武装、不抢开；零 Java attach / 零改布局 / 零重启；右向出图待肉眼复核 | ID.4 CROZZ 3001（HCN1.1.153）/ 需 Python3.11 | root 需要 / 商店在线装不需要另开 SSH / ADB 不需要 | [README](turn360-blink/README.md) |
| [IDBOSS ID4 语音扩展包](voice-expand/README.md) | 0.2.9 | 语音 | 修「下一首/上一首」20009 不切歌与时间戳 500；`/simulate` 39/39 接口通过，实车口述待验 | ID.4 CROZZ 3001 | root 需要 / 商店在线装不需要另开 SSH / ADB 不需要 | [README](voice-expand/README.md) |
| [IDBOSS ID4 联网体检](net-doctor/README.md) | 1.0.0 | 诊断 | 纯只读，未实车跑过 | ID.4 CROZZ 3001 | root 需要 / SSH 需要 / ADB 不需要 | [README](net-doctor/README.md) |
| [IDBOSS ID4 CarLife 全屏 V14](carlife-fullscreen-v14/README.md) | 14.1 | 投屏 | ✅ 实车跑过；14.1 修复左上角时间/温度字印（待复验）；仍有图标偏小、点进约 0.5 秒拉扯 | ID.4 CROZZ 3001/HCN1.1.153/1560×700 | root 需要 / SSH 需要 / ADB 不需要 | [README](carlife-fullscreen-v14/README.md) |
| [IDBOSS ID4 天气常驻卡片](weather-card-keepalive/README.md) | 1.0.1 | 系统 | 1.0.0 已实车验证；1.0.1（v5 提速+保鲜）待实车复验 | ID.4 CROZZ 3001/HCN1.1.153 | root 需要 / SSH 需要 / ADB 不需要 | [README](weather-card-keepalive/README.md) |
| [IDBOSS ID4 HUD 蓝牙歌词](hud-bt-lyric/README.md) | 0.1.3 | 显示 | 修「下一句慢一拍」：取词 0.2 秒 + 取帧 0.125 秒，实测推一句词到玻璃 127~129 毫秒 | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；需 Python3.11 | root 需要 / SSH 需要 / ADB 不需要 | [README](hud-bt-lyric/README.md) |
| [IDBOSS ID4 HUD CarLife歌词](hud-carlife-lyric/README.md) | 0.1.3 | 显示 | 同步提速：取帧 0.125 秒 + 看守 v5.9，实测上屏 127~129 毫秒 | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；不需 Python3.11 | root 需要 / SSH 需要 / ADB 不需要 | [README](hud-carlife-lyric/README.md) |

## 第一次装

1. 没装底座先看 [车友安装指南](../docs/车友安装指南.md)，下 [`../packages/IDBOSS-ID4-1.6.5.zip`](../packages/IDBOSS-ID4-1.6.5.zip)；
2. 商店 `http://<车机IP>:8091` →「仓库」→「同步目录」应看到 8 个（本地未装的新插件来自 `index.json` 的 `available` 列表）；
3. 每个插件先看对应 `README.md` 的前置/脚本/安装/验收/避坑再装；CarLife 全屏只有 V14 一个，两个 HUD 歌词可同时启用；
4. HUD 两个歌词插件首次必须由 root SSH 驻车 P 挡执行插件目录 `install.sh`，看到 `INJECT_OK` 后再启用；蓝牙歌词先确认 `/data/idboss/py311/bin/python3` 可用。

## 上架/发布规范

1. 只保留实车验证成功/能用的插件；旧版、失败包、未验证目录直接删除，不留验证档案。
2. 插件显示名必须以 `IDBOSS ID4 ` 开头；插件 ID 保持技术名不动。
3. 每个插件 README 必须写清：适用车型/固件 + 验证状态、root/SSH/ADB 要求、其他前置依赖、所需脚本/文件、安装步骤（商店 + SSH 手动）、验收、停用/卸载/回滚、避坑与红线。
4. 发布前同步更新：插件目录、`packages/` 新包（新包名不覆盖同名包）与 `CHECKSUMS.txt`、`index.json`（含 `whats_new`/`sha256`/`size`）、`plugins/README.md`、根 README 与 `packages/README.md`、CHANGELOG 三段式，并打新版本标签（`index.json` 在线列表走标签绕缓存，未装插件不要求改动已定版的底座 zip 内 `plugins.tsv`；若确实要改底座 zip 内文件，底座必须升版本号另发新包并全库更新引用与 sha256）。