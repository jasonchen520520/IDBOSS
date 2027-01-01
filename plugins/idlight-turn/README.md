# IDBOSS ID4 转向灯联动ID.Light

- 插件 ID：`idlight-turn`
- 当前版本：`1.0.3`（适用 ID.4 CROZZ 3001 / HCN1.1.153）
- 安装包：`IDBOSS-ID4-转向灯联动ID.Light-1.0.3.tar.gz`

## 功能说明

只打转向灯、没开导航时，复用原厂 SmartLight 导航转向用途：左转灯带往左打、右转往右打；转向灯亮着期间持续循环播放，原厂一次队列项播完自动续播，转向灯熄灭后取消本插件自己的队列项，不干预原厂氛围灯随外部光线自动开关逻辑。队列里已有原厂导航或其它请求时不抢（导航优先）；双闪默认不触发；不改原厂文件、不重启车机/HMI/服务。

## 安装与验收

1. 商店 8091「仓库」同步目录后在线安装「IDBOSS ID4 转向灯联动ID.Light」并启用；或离线解压到 `/data/idboss/plugins/`（顶层为 `idlight-turn/`）后执行 `/data/idboss/idboss start idlight-turn` 与 `/data/idboss/idboss on idlight-turn`。
2. 健康检查：`curl -s http://127.0.0.1:47720/health` 应返回 `ok=true` 且 `version=1.0.3`。
3. 实车验收：不开导航打左/右转向灯，挡风玻璃下灯带持续向对应方向流水，灯灭约 1.2 秒后停止；导航开启时导航灯效优先；双闪不触发。
4. 停用：`/data/idboss/idboss stop idlight-turn`。日志在 `/data/idboss/state/idlight-turn.log`。

## 风险与边界

只调用原厂公开 SmartLight HTTP 接口（与导航转向同一套用途），不做内存写入、不 Java attach、不改布局、不重启任何服务。若车机没有导航转向用途或队列被占用，本插件会跳过并写日志，不影响原车灯与转向灯功能；卸载/停用不会遗留原厂设置。双闪默认不触发。
