# 插件总览

每个插件一个目录，各自一份说明。**插件名全部使用中文显示名**，英文只留在目录 ID 与品牌名里。

| 插件 | 版本 | 分类 | 状态 | 安装 |
|---|---|---|---|---|
| [CarPlay / CarLife 全屏 V2.2](carplay-carlife-fullscreen-v6/README.md) | 2.2 | 投屏 | ✅ 已实车验证 | [在线安装](../index.json) |
| [CarLife 全屏（元宝上游 0.1.2）](carlife-fullscreen/README.md) | 0.1.2 | 投屏 | ✅ 已实车验证 | [在线安装](../index.json) |
| [CarLife 白圆角描边去除](vw-id-carlife-white-border-fix/README.md) | 0.1.0 | 投屏 | ❌ 未实车验证 | [在线安装](../index.json) |
| [日夜自动模式](auto-day-night/README.md) | 0.2.6 | 系统 | ⚠️ 装过车未逐项验证 | [在线安装](../index.json) |
| [极智灯光联动](smartlight-agl/README.md) | 0.5.5 | 灯效 | ⚠️ 装过车未逐项验证 | [在线安装](../index.json) |
| [终端控制台](bench-console/README.md) | 1.0.3 | 操作 | ❌ 未实车验证 | [在线安装](../index.json) |
| [CarLife 自动连接](carlife-autoconnect/README.md) | 0.1.2 | 投屏 | ❌ 未实车验证 | [在线安装](../index.json) |
| [方向盘按键增强](steering-key-enhance/README.md) | 1.0.1 | 操作 | ❌ 未实车验证 | [在线安装](../index.json) |
| [OK 触摸重置里程](ok-trip-reset/README.md) | 0.1.0 | 操作 | ❌ 未实车验证 | [在线安装](../index.json) |
| [电子声浪](nsport-studio/README.md) | 1.0.6 | 操作 | ❌ 未实车验证 | [在线安装](../index.json) |
| [腾讯我的车定位弹窗修复](favw-tencent-mycar-fix/README.md) | 0.1.0 | 操作 | ❌ 未实车验证 | [在线安装](../index.json) |
| [黑匣子](blackbox/README.md) | 1.0.1 | 诊断 | ❌ 未实车验证 | [在线安装](../index.json) |
| [高德联网与定位修复](gaode-location-fix/README.md) | 0.1.0 | 系统 | ❌ 未实车验证 | [在线安装](../index.json) |
| [全车侦察](recon/README.md) | 0.1.0 | 诊断 | ❌ 未实车验证 | [在线安装](../index.json) |
| [HUD 三件套](hud3/README.md) | 0.1.0 | HUD | ❌ 未实车验证 | [在线安装](../index.json) |
| [HUD 抬头显示](hud-frame/README.md) | 0.2.0 | HUD | ❌ 未实车验证 | [在线安装](../index.json) |
| [HUD 歌词条](hud-lyric/README.md) | 0.2.0 | HUD | ❌ 未实车验证 | [在线安装](../index.json) |
| [HUD 歌词·蓝牙](hud-lyric-bt/README.md) | 0.1.0 | HUD | ❌ 未实车验证 | [在线安装](../index.json) |
| [HUD 歌词·CarPlay](hud-lyric-cp/README.md) | 0.1.0 | HUD | ❌ 未实车验证 | [在线安装](../index.json) |
| [HUD 歌词·CarLife](hud-lyric-cl/README.md) | 0.2.0 | HUD | ❌ 未实车验证 | [在线安装](../index.json) |
| [灯光/车况 Web 控制台](vw-id-lamp-panel/README.md) | 0.1.0 | 系统 | ❌ 未实车验证 | [在线安装](../index.json) |

## 第一次装先看

- 还没装车机底座（没有 SSH/商店）：先下 [`../packages/IDBOSS-1.1.zip`](../packages/IDBOSS-1.1.zip)，按 [车友安装指南](../docs/车友安装指南.md) 从零装好底座并验收；
- **别把 21 个都当成品**：只有 2 个实车验证通过、2 个装过车未逐项验证、17 个未实车验证；每个能不能用/要什么/坑看 [21 个插件能不能用总表](../docs/插件能不能用总表.md)；
- 装 HUD 系列插件（`hud3`、`hud-frame`、`hud-lyric`、`hud-lyric-bt/cp/cl`）前，先装 HUD 注入底座 [`../packages/hud-inject-1.0.tar.gz`](../packages/hud-inject-1.0.tar.gz)，否则 HUD 不会显示；
- 每个插件目录的 `README.md` 顶部都写了：安装包下载链接、版本/大小/SHA-256、装前依赖、能不能用/坑、在线/离线安装、验收和回滚。

## 怎么装（推荐直接走 IDBoss 商店）

1. 车机连上网（手机热点或可用网络），打开 IDBoss 商店 `http://<车机IP>:8091`；
2. 点「仓库」→「同步目录」，会从本仓库 `index.json` 拉到 21 个可装插件；
3. 点插件卡片看功能/步骤/风险，点「在线安装」自动下载并核对 sha256；
4. 安装后回到插件页点「启用」，先别开自启，验收过再长期用。

也可以到 [`../packages/`](../packages/README.md) 下载安装包，在商店「上传插件包」里装。

## 不在在线市场的目录

- `vw-id-vwhub`、`vw-id-dvr-panel`：缺少原厂 `hmi.jar` / `osgi.jar`，没法编译可运行 agent，只保留源码说明，不塞假包。
- `traffic-countdown`：只有手动三件套文档，没有可安装包。
- `carlife-res`、`hud360`、`carlife-fullscreen-opt`：诊断/探针/构建脚本，不是插件包。
- `vw-http-3001-net-suite`：系统联网补丁，不是插件，按目录 README 手动部署。

只有 `carplay-carlife-fullscreen-v6` 与 `carlife-fullscreen` 标了实车验证；其余未验插件上车先关自启，出问题看日志：

```sh
idboss list
idboss logs <id>
idboss start <id>
```

**原则：新插件先别开自启，验收过再开。**
