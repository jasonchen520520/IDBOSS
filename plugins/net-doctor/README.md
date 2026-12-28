# IDBOSS ID4 联网体检 1.0.0

## 状态

**只读诊断件，实车待跑。** 它不修网络、不改白名单、不动 iptables，只把车机联网栈拍成一份证据包。

配套攻略：[联网黑白名单 · 避坑攻略](../../docs/联网黑白名单-避坑攻略.md)

## 它解决什么

车机联网被拦，先别猜是哪一层。这个插件一次收齐四类证据：

- 网卡、路由、DNS 配置
- iptables filter/nat/mangle 全表，单独抽出 **ANDROID_ISOLATION_OUT_FILTER / IN_FILTER** 两条链
- nft 规则（有就收）
- 名字里带 white / allow / netpol / firewall 的文件路径
- 23002 / 23003 / 8091 等关键端口监听
- 百度、GitHub、车机 8091 的连通性 + DNS 解析

## 怎么用

1. 装好 IDBOSS 底座，能 SSH 进车机。
2. 插件页启用，或直接：

```sh
sh /data/idboss/plugins/net-doctor/run.sh
```

3. 结束会打印：

```
证据包：/data/idboss/state/net-doctor/<时间>/report.tar.gz
```

4. 拉回电脑看：

```sh
scp -i ~/.ssh/id4_ed25519 root@10.173.189.1:/data/idboss/state/net-doctor/*.tar.gz .
```

## 报告怎么读

| 文件 | 看什么 |
|---|---|
| `20-iptables-filter.txt` | 有没有 `ANDROID_ISOLATION_*`、有没有 DROP/REJECT 规则 |
| `22-android-isolation.txt` | 隔离链里到底放行了哪些端口/网段 |
| `24-whitelist-files.txt` | 白名单可能的落点（只有路径，不含内容） |
| `30-listen.txt` | 23002/23003 是否在跑（应用联网白名单后端常见端口） |
| `40-connect.txt` | 哪个域名不通、DNS 是否解析 |

## 红线

- 本插件**只读**。任何 `iptables -A/-I/-D`、改白名单文件、重启网络服务的动作，都不在它的范围内。
- 真要动规则，先 `iptables-save > /data/idboss/state/iptables-backup-$(date +%s).rules`，并确保 SSH 退路还在。
- 车机断网可能连 SSH 一起断，动手前先想好 U 盘 + OTG 键盘这条路。

## 停用/清理

插件页停用即可。历史报告留在 `/data/idboss/state/net-doctor/`；执行 `cleanup.sh` 只保留最新一份，其余删除。
