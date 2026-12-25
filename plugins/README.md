# 插件总览

**IDBOSS 商店现在上架 14 个插件**：3 个已实车验证通过，11 个用户确认上架（验证状态和固件限制如实标注）。其余 8 个不上架，商店同步目录搜不到，只在本目录留验证档。

## 已上架（14 个，商店可装）

| 插件 | 版本 | 分类 | 验证状态 | 安装 | 操作流程 |
|---|---|---|---|---|---|
| [IDBOSS 日夜自动模式](auto-day-night/README.md) | 0.2.6 | 系统 | ⚠️ 装过车未逐项验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 极智灯光联动](smartlight-agl/README.md) | 0.5.5 | 灯效 | ⚠️ 装过车未逐项验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS CarLife 白圆角描边去除](vw-id-carlife-white-border-fix/README.md) | 0.1.0 | 投屏 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 终端控制台](bench-console/README.md) | 1.0.3 | 操作 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS CarLife 自动连接](carlife-autoconnect/README.md) | 0.1.2 | 投屏 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 方向盘按键增强](steering-key-enhance/README.md) | 1.0.1 | 操作 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS OK 触摸重置里程](ok-trip-reset/README.md) | 0.1.0 | 操作 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 电子声浪](nsport-studio/README.md) | 1.0.6 | 操作 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 腾讯我的车定位弹窗修复](favw-tencent-mycar-fix/README.md) | 0.1.0 | 操作 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 黑匣子](blackbox/README.md) | 1.0.1 | 诊断 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 高德联网与定位修复](gaode-location-fix/README.md) | 0.1.0 | 系统 | ❌ 未实车验证（用户确认上架） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS CarPlay / CarLife 全屏 V2.2](carplay-carlife-fullscreen-v6/README.md) | 2.2 | 投屏 | ✅ 已实车验证 | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS CarLife 全屏（元宝上游 0.1.2）](carlife-fullscreen/README.md) | 0.1.2 | 投屏 | ✅ 已实车验证 | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |
| [IDBOSS 天气常驻卡片](weather-card-keepalive/README.md) | 1.0.0 | 系统 | ✅ 已实车验证（3001 / HCN1.1.153，重启后卡片自动出数据） | [index.json](../index.json) 在线安装 | [详细步骤](../docs/已上架插件操作流程.md) |

> 两个全屏插件只能二选一启用，不能同时开。标「未实车验证 / 装过车未逐项验证」的 11 个是用户确认上架，装前先看各自 README 的坑和固件限制，固件不符的别装。

## 第一次装先看

1. 还没装车机底座（没有 SSH/商店）：先下 [`../packages/IDBOSS-1.1.zip`](../packages/IDBOSS-1.1.zip)，按 [车友安装指南](../docs/车友安装指南.md) 从零装好底座并验收；
2. 进商店 `http://<车机IP>:8091` →「仓库」→「同步目录」，**应看到上面 14 个插件**；
3. 选插件先看风险和固件限制 → 点「在线安装」→ 回「插件」页先别开自启 → 按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 和该插件 README 验收后再「启用」；
4. 正常用就留用；不要同时启用两个全屏插件；不要装未上架的 8 个插件。

## 未上架验证档案（8 个，商店搜不到，不给车友装）

- 未实车验证（8 个）：[IDBOSS 全车侦察](recon/README.md)、[IDBOSS HUD 三件套](hud3/README.md)、[IDBOSS HUD 抬头显示](hud-frame/README.md)、[IDBOSS HUD 歌词条](hud-lyric/README.md)、[IDBOSS HUD 歌词·蓝牙](hud-lyric-bt/README.md)、[IDBOSS HUD 歌词·CarPlay](hud-lyric-cp/README.md)、[IDBOSS HUD 歌词·CarLife](hud-lyric-cl/README.md)、[IDBOSS 灯光/车况 Web 控制台](vw-id-lamp-panel/README.md)

这 8 个不在 `index.json`、不在底座 `catalog/plugins.tsv`，包在 `packages/unverified/` 只留档；每个的限制和坑见 [IDBOSS 上架规则与插件总表](../docs/插件能不能用总表.md) 及各自 README 顶部横幅。**HUD 注入底座只给这些未上架 HUD 验证用，当前上架插件不依赖，普通车友不用装。**

## 不在在线市场的目录（非插件）

- `vw-id-vwhub`、`vw-id-dvr-panel`：缺少原厂 `hmi.jar` / `osgi.jar`，没法编译可运行 agent，只保留源码说明。
- `traffic-countdown`：只有手动文档，没有可安装包。
- `carlife-res`、`hud360`、`carlife-fullscreen-opt`：诊断/探针/构建脚本，不是插件包。
- `vw-http-3001-net-suite`：系统联网补丁，不是插件，按目录 README 手动部署（未验证）。

## 上架门槛（以后新加插件按这个来）

1. 在目标车型/固件实车逐项验收通过；
2. 安装包、依赖、步骤、验收、回滚写清楚；
3. 实车验证通过的条目状态写 `verified`；用户明确确认上架的写 `listed`，并在 `verify`、风险说明和 README 里如实标注验证状态与限制；
4. 没确认上架的一律留在 `packages/unverified/`，不上架。
5. **插件显示名必须以 `IDBOSS ` 开头**（例：`IDBOSS 天气常驻卡片`、`IDBOSS HUD 歌词同步`）；以后每发布一个插件都照此执行。
