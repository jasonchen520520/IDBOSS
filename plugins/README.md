# 插件总览

**IDBOSS 商店只上架已实车验证通过的插件。** 现在只上架 2 个；其余 19 个不上架，商店同步目录搜不到，只在本目录留验证档。

## 已上架（2 个，商店可装）

| 插件 | 版本 | 分类 | 状态 | 安装 | 操作流程 |
|---|---|---|---|---|---|
| [CarPlay / CarLife 全屏 V2.2](carplay-carlife-fullscreen-v6/README.md) | 2.2 | 投屏 | ✅ 已实车验证 | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [CarLife 全屏（元宝上游 0.1.2）](carlife-fullscreen/README.md) | 0.1.2 | 投屏 | ✅ 已实车验证 | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |

> 两个只能二选一启用，不能同时开。适用 ID.4 CROZZ / 固件 3001 / HCN1.1.153 / 1560×700。

## 第一次装先看

1. 还没装车机底座（没有 SSH/商店）：先下 [`../packages/IDBOSS-1.1.zip`](../packages/IDBOSS-1.1.zip)，按 [车友安装指南](../docs/车友安装指南.md) 从零装好底座并验收；
2. 进商店 `http://<车机IP>:8091` →「仓库」→「同步目录」，**只应看到上面 2 个插件**；
3. 点「在线安装」→ 回「插件」页点「启用」→ 按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 的验收项逐项确认；
4. 正常用就留用，不要同时启用另一个全屏插件；不要装任何未上架插件。

## 未上架验证档案（19 个，商店搜不到，禁止给车友装）

- 装过车但功能未逐项验证（2 个）：[日夜自动模式](auto-day-night/README.md)、[极智灯光联动](smartlight-agl/README.md)
- 未实车验证（17 个）：[CarLife 白圆角描边去除](vw-id-carlife-white-border-fix/README.md)、[终端控制台](bench-console/README.md)、[CarLife 自动连接](carlife-autoconnect/README.md)、[方向盘按键增强](steering-key-enhance/README.md)、[OK 触摸重置里程](ok-trip-reset/README.md)、[电子声浪](nsport-studio/README.md)、[腾讯我的车定位弹窗修复](favw-tencent-mycar-fix/README.md)、[黑匣子](blackbox/README.md)、[高德联网与定位修复](gaode-location-fix/README.md)、[全车侦察](recon/README.md)、[HUD 三件套](hud3/README.md)、[HUD 抬头显示](hud-frame/README.md)、[HUD 歌词条](hud-lyric/README.md)、[HUD 歌词·蓝牙](hud-lyric-bt/README.md)、[HUD 歌词·CarPlay](hud-lyric-cp/README.md)、[HUD 歌词·CarLife](hud-lyric-cl/README.md)、[灯光/车况 Web 控制台](vw-id-lamp-panel/README.md)

这 19 个不在 `index.json`、不在底座 `catalog/plugins.tsv`，包在 `packages/unverified/` 只留档；每个的限制和坑见 [IDBOSS 上架规则与插件总表](../docs/插件能不能用总表.md) 及各自 README 顶部横幅。**HUD 注入底座只给这些未上架 HUD 验证用，当前上架插件不依赖，普通车友不用装。**

## 不在在线市场的目录（非插件）

- `vw-id-vwhub`、`vw-id-dvr-panel`：缺少原厂 `hmi.jar` / `osgi.jar`，没法编译可运行 agent，只保留源码说明。
- `traffic-countdown`：只有手动文档，没有可安装包。
- `carlife-res`、`hud360`、`carlife-fullscreen-opt`：诊断/探针/构建脚本，不是插件包。
- `vw-http-3001-net-suite`：系统联网补丁，不是插件，按目录 README 手动部署（未验证）。

## 上架门槛（以后加插件按这个来）

1. 在 ID.4 CROZZ / 3001 实车逐项验收通过；
2. 安装包、依赖、步骤、验收、回滚写清楚；
3. 把条目状态改成 `verified` 才允许写进 `index.json` 和底座 `catalog/plugins.tsv`；
4. 没过完这 3 步的插件一律留在 `packages/unverified/`，不上架。