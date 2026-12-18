# 插件总览

每个插件一个目录，各自一份说明。点进去看详细。

| 插件 | 版本 | 作者 | 目录 |
|---|---|---|---|
| 黑匣子 blackbox | 1.0.0 | IDBOSS | [blackbox](blackbox/README.md) |
| 控制台 bench-console | 1.0.3 | Kingman | [bench-console](bench-console/README.md) |
| 日夜自动模式 | 0.2.6 | 官方 | [auto-day-night](auto-day-night/README.md) |
| SmartLight 灯光精灵 | 0.5.5 | 官方 | [smartlight-agl](smartlight-agl/README.md) |
| **CarPlay / CarLife 全屏 v6** | **v6** | **Cc + IDBOSS** | **[carplay-carlife-fullscreen-v6](carplay-carlife-fullscreen-v6/README.md)** |
| CarLife 全屏（旧，已接替） | 0.1.2 | 元宝 | [carlife-fullscreen](carlife-fullscreen/README.md) |
| CarLife 自动连接 | 0.1.2 | jackyyc | [carlife-autoconnect](carlife-autoconnect/README.md) |
| 方向盘按键增强 | 1.0.1 | svw-skoda | [steering-key-enhance](steering-key-enhance/README.md) |
| OK 触摸重置里程 | 0.1.0 | jackyyc | [ok-trip-reset](ok-trip-reset/README.md) |
| N-SPORT 电子声浪 | 1.0.6 | 兔 | [nsport-studio](nsport-studio/README.md) |
| 腾讯我的车定位弹窗修复 | 0.1.0 | AlieZ777 | [favw-tencent-mycar-fix](favw-tencent-mycar-fix/README.md) |
| 红绿灯倒计时投射（手动三件套，未实车验收） | 2.2.7 | jackyyc | [traffic-countdown](traffic-countdown/README.md) |
| 灯光 / 车况 Web 控制台 | — | copyleft-1 | [vw-id-lamp-panel](vw-id-lamp-panel/README.md) |
| CarLife 白圆角描边去除 | — | copyleft-1 | [vw-id-carlife-white-border-fix](vw-id-carlife-white-border-fix/README.md) |
| VW HUB 插件框架 + 原生页面 | — | copyleft-1 | [vw-id-vwhub](vw-id-vwhub/README.md) |
| 行车记录仪预览回放面板 | — | copyleft-1 | [vw-id-dvr-panel](vw-id-dvr-panel/README.md) |

只有 `blackbox` 与 `carplay-carlife-fullscreen-v6` 是本项目实车跑过、带完整安装说明的。
v6 基础代码来自车友 **Cc**（`vw-id3-2995-carplay-fullscreen-v2.1`），已适配 ID.4 / 3001，
逐处改动见其 `PATCHES.md`。

第三方安装包在根目录 [`../packages/`](../packages/README.md) 离线镜像留存（附校验值，版权归原作者）；也可去原作者仓库 [AGL-Apps-Public Releases](https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases) 取最新版。

## 装插件通用三步

1. 到 [`../packages/`](../packages/README.md) 或原作者 Releases 找到对应插件的包，下到手机或电脑；
2. 车机商店（`http://<车机IP>:8091`）点「上传并安装」；
3. 先别开自启，验完再 `idboss on <id>`。

## 插件“装完不见了”怎么查

这类插件大多不是坏了，先按下面查，别重装：

```sh
idboss list             # 看状态：运行中 / 已启用·停 / 已禁用
idboss logs <id>        # 看它最后一次日志，报错都在这里
idboss start <id>       # 手动拉起，看 20 秒内能不能起
```

三种常见情况：

- **重启后界面变回原厂**：这类插件是运行时注入 HMI，停止插件或重启车机就恢复，属于设计如此，不是丢；重新 `idboss start` 就回来。
- **装了没任何反应**：先看对应插件 README 写的条件（ID.Light 导航提示、仪表转向箭头、手机热点/蓝牙、QNX 桥接等），框架重试 3 次（5/15/30 秒）后放弃，日志里写得很清楚。
- **开机不自动回来**：官方插件默认关自启，得 `idboss on <id>` 才会拉。

## 原则

新插件先关自启，验收过再开。