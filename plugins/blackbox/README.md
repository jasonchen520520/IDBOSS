# 黑匣子 blackbox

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

- 商店（8091）上传 `blackbox-1.0.zip`；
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
