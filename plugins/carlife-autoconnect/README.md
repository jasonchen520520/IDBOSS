# CarLife 自动连接 carlife-autoconnect

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。

## 安装包（本仓库镜像留存）

- 下载：[`../../packages/carlife-autoconnect-0.1.2.tar.gz`](../../packages/carlife-autoconnect-0.1.2.tar.gz)
- 版本：0.1.2　大小：9.8 KB
- SHA-256：`e174cd7ad42e4674320eed8f3f13ce857a662221914f2eb37fbcf9724cb83992`
- 版权归原作者所有，本仓库仅镜像留存；**建议优先从原作者渠道获取最新版**：
  [AGL-Apps-Public Releases](https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases)

## 是什么

手机连上车机热点与蓝牙、发起无线 CarLife 后，插件通过车机本地服务请求连接，不用手动点。BetterMEB 托管前台进程，默认关自启。

## 作者与出处

作者 **jackyyc**，版本 0.1.2（预发布，修复未出现无线服务时约 40 秒退出的问题）。

## 支持固件

**ID.6 X 中国版 ICAS3 S2995 / HCN1.1.134。ID.4 的 3001 没验证，别装。**

## 前置条件

1. 车机连手机热点、蓝牙也开着；
2. 运行依赖 S2995 的 `rsi-send`、`rsi-subscribe`、`flock`；抓包模式还需 `tcpdump` + root/CAP_NET_RAW（抓包失败自动降级 rsi）。

## 怎么用

1. BetterMEB 商店/本地上传装入，默认关自启，手动启动；
2. 手机发起无线 CarLife，插件识别后自动请求连接；
3. **以车机实际进入 CarLife、日志出现 `已 connected` 为准**，就绪不代表手机已连上。

## 避坑 / 已知问题

- 热点或蓝牙没开，它就不动；
- 从 0.1.0 升级：先在 BetterMEB 停旧版并确认清理完成，再传新版；旧 PID 残留时新版报冲突拒绝启动；
- 从 hook 自启切换：先备份 `/data/lge/wlan/hook.sh`，移除调用 `carlife-boot.sh` 的四行，停掉旧 `carlife-autoconnect.service`，保持一套实例；
- 默认关自启，每次上车手动开或自己开自启；
- 不是 2995 的车别装。

## 风险与回退

- 停止后检查 `$PLUGIN_TMP_DIR/cleanup.status`，`CLEAN` 才能升级/卸载/切回 hook；`FAILED` 保留记录可重试；
- 回退 hook：停并禁用插件，从备份恢复 `hook.sh` 的 CarLife 调用，原厂脚本无需改动；
- 本仓库未实车验证，上车先关自启观察。
