# 插件总览（只保留 5 个成功插件）

2026-12-28 清理后，`plugins/` 下只剩 5 个插件目录；旧版、未成功、未实车验证插件目录全部删除。IDBOSS 商店 `index.json`、底座 `catalog/plugins.tsv` 与下面一致，均只有 5 个。

| 插件 | 版本 | 分类 | 状态 | 适用 | root/SSH/ADB | 详细说明 |
|---|---|---|---|---|---|---|
| [IDBOSS CarPlay / CarLife 全屏 V2.8](carplay-carlife-fullscreen-v6/README.md) | 2.8 | 投屏 | 全屏 V2.2 实车验证；V2.8 按实车部署记录收起，包未单独复测 | ID.4 CROZZ 3001/HCN1.1.153/1560×700 | root 需要 / SSH 需要 / ADB 不需要 | [README](carplay-carlife-fullscreen-v6/README.md) |
| [IDBOSS CarLife 全屏](carlife-fullscreen/README.md) | 0.1.2 | 投屏 | ✅ 已实车验证 | ID.4 CROZZ 3001/HCN1.1.153 | root 需要 / SSH 需要 / ADB 不需要 | [README](carlife-fullscreen/README.md) |
| [IDBOSS 天气常驻卡片](weather-card-keepalive/README.md) | 1.0.0 | 系统 | ✅ 已实车验证 | ID.4 CROZZ 3001/HCN1.1.153 | root 需要 / SSH 需要 / ADB 不需要 | [README](weather-card-keepalive/README.md) |
| [IDBOSS HUD 蓝牙歌词](hud-bt-lyric/README.md) | 0.1.0 | 显示 | 底层 v6.2 实车验证；拆分包待单独复验 | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；需 Python3.11 | root 需要 / SSH 需要 / ADB 不需要 | [README](hud-bt-lyric/README.md) |
| [IDBOSS HUD CarLife歌词](hud-carlife-lyric/README.md) | 0.1.0 | 显示 | 底层 0.2.9 实车验证；拆分包待单独复验 | ID.4 CROZZ 3001/HCN1.1.153/AR-HUD；不需 Python3.11 | root 需要 / SSH 需要 / ADB 不需要 | [README](hud-carlife-lyric/README.md) |

## 第一次装

1. 没装底座先看 [车友安装指南](../docs/车友安装指南.md)，下 [`../packages/IDBOSS-1.1.zip`](../packages/IDBOSS-1.1.zip)；
2. 商店 `http://<车机IP>:8091` →「仓库」→「同步目录」应只看到 5 个；
3. 每个插件先看对应 `README.md` 的前置/脚本/安装/验收/避坑再装；两个全屏只能二选一，两个 HUD 歌词可同时启用；
4. HUD 两个歌词插件首次必须由 root SSH 驻车 P 挡执行插件目录 `install.sh`，看到 `INJECT_OK` 后再启用；蓝牙歌词先确认 `/data/idboss/py311/bin/python3` 可用。

## 上架/发布规范

1. 只保留实车验证成功/能用的插件；旧版、失败包、未验证目录直接删除，不留验证档案。
2. 插件显示名必须以 `IDBOSS ` 开头；插件 ID 保持技术名不动。
3. 每个插件 README 必须写清：适用车型/固件 + 验证状态、root/SSH/ADB 要求、其他前置依赖、所需脚本/文件、安装步骤（商店 + SSH 手动）、验收、停用/卸载/回滚、避坑与红线。
4. 发布前同步更新：插件目录、`packages/` 包与 `CHECKSUMS.txt`、`index.json`、底座 `IDBOSS-1.1.zip` 内 `catalog/plugins.tsv`、根 README 与 docs 总览。