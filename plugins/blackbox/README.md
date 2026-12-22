# 黑匣子 blackbox

> **🚫 未上架 IDBOSS 商店：还没通过实车验证，商店「同步目录」搜不到，不要给车友装；本页只留档，等实车逐项验证通过后才上架。**

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。


## 未上架验证档案（仅内部复验，不提供车友安装）

- **安装包**：[`../../packages/unverified/blackbox-1.0.1.tar.gz`](../../packages/unverified/blackbox-1.0.1.tar.gz)（1.0.1，3.6 KB，SHA-256：`4503632b5c263f32703ae5881fc0bd32d3017cd037f78a6dd6411bc94662db83`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；无额外依赖，只读 `/proc`、`dmesg`；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；只读不改原厂，风险低；车机限制 dmesg 时那行是空，其他照常；日志在 `/data/idboss/logs/blackbox.log`。
- **上架状态**：🚫 未上架 IDBOSS 商店（`index.json` 和底座目录都不收录）；本页只留验证记录，不给车友装。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/blackbox/` 后 `idboss start blackbox`。
- **验收**：启用后 5 分钟内看 `/data/idboss/logs/blackbox.log` 出现快照、端口和「缺项: 无」；`idboss logs blackbox` 无报错、进程不反复重启（`gen` 不持续上涨）。
- **回滚**：商店插件页点「卸载」；或 `idboss stop blackbox && idboss off blackbox`，再删 `/data/idboss/plugins/blackbox`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

IDBOSS 自研插件。给车机装一个「飞行记录仪」。

## 它干什么

每 5 分钟往 `/data/idboss/logs/blackbox.log` 写一段车机状态：

```
2026-12-10 19:41:41 黑匣子启动 gen=3 pid=5554 plugin_dir=/data/idboss/plugins/blackbox
2026-12-10 19:41:41 --- 快照 ---
2026-12-10 19:41:41 sshd=active core=active
2026-12-10 19:41:41 p22=1 p4445=1 p8090=1 p8091=1
2026-12-10 19:41:41 hmi=1 socat=1 plugins=3
2026-12-10 19:41:41 缺项: 无
2026-12-10 19:41:41 data_free=312M
2026-12-10 19:41:41 dmesg=...最后三行
```

- `gen`：这是第几次被拉起。数字一直涨，说明进程在反复重启。
- `pXXXX=1/0`：端口有没有在听（查 `/proc/net/tcp`，不依赖 netstat）。
- `缺项`：一行汇总，谁不在。**出问题先看这一行。**
- 日志超 512KB 自动轮转，只留两份，不会把 `/data` 撑爆。

## 为什么有用

「锁车断电再上车，又没了」这种问题，没日志只能猜。
有了它，第二天回来一看：22 在、4445 不在、HMI 在——那是 socat 没起来；
或者全 0 但 core=active——那是钩子跑了、sshd 卡在某个阶段。
`/data` 断电不丢，日志一直在。

## 装

- 商店（8091）上传 `blackbox-1.0.1.tar.gz`，或在线安装；
- 或手动：解开到 `/data/idboss/plugins/blackbox/`，然后 `idboss start blackbox`。

## 卸

商店里点「卸载」，或：

```sh
idboss stop blackbox
mv /data/idboss/plugins/blackbox /data/idboss/trash/
```

## 会不会消失

不会自己消失。它是常驻进程，挂了框架按 5/15/30 秒重试拉起，最多 3 次；
真起不来就看 `idboss logs blackbox`，或者直接读日志文件。

## 注意

- 它只读 `/proc` 和 `dmesg`，不改任何原厂东西，风险低；
- 但它是常驻进程，每 5 分钟一次 `grep /proc/net/tcp` + `ps`，负载可以忽略；
- 车机上如果 `dmesg` 被限制（`kernel.dmesg_restrict=1`），那行会是空，其它照常记。

## 契约

- `manifest.json`：`type: daemon`、`entrypoint: run.sh`、`autostart: true`、`start_timeout_sec: 60`；
- 由框架注入 `PLUGIN_DIR`、`PLUGIN_DATA_DIR`、`PLUGIN_TMP_DIR`、`PLUGIN_GENERATION`；
- 启动后写 `$PLUGIN_TMP_DIR/ready` 表示就绪。
