# IDBOSS 高德联网与定位修复 0.1.0


## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。


## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/gaode-location-fix-0.1.0.tar.gz`](../../packages/gaode-location-fix-0.1.0.tar.gz)（0.1.0，8 KB，SHA-256：`993d3ce7db5fe241719423f1b4b61745faf945b4fb3a81b72166d5eda5f6d272`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；默认只诊断不改系统，要自动修复需按本页说明把配置改为 `apply=true`（会改时间/GPS 节点权限/DNS，均有备份）；适用 2961/2978/2995/3001；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；**装上不等于修好，默认只诊断**；`C_NO_GPS`（硬件没节点）修不了；放开权限后高德仍不读的需更深注入、不在本版范围；安卓车机不适用。
- **上架状态**：✅ 已上架 IDBOSS 商店（用户确认可上架；原有验证状态与限制仍看下面，先看清坑再装）。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「高德联网与定位修复」→「在线安装」→ 回「插件」页点「启用」，再按下面流程验收。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/gaode-location-fix/` 后 `idboss start gaode-location-fix`。
- **验收**：先开高德再启用插件，看日志里的结论码（`E_NO_APP` / `A_NO_NET` / `B_TIME_BAD` / `C_NO_GPS` / `D_HW_OK_APP_NOT_READ` / `F_OK`）是否和车机实际一致；不开 `apply=true` 时不应改任何系统项。
- **回滚**：商店插件页点「卸载」；或 `idboss stop gaode-location-fix && idboss off gaode-location-fix`，再删 `/data/idboss/plugins/gaode-location-fix`；已做的修复按日志里的备份还原。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

给 Linux / AGL 车机（ICAS3，固件 2961 / 2978 / 2995 / 3001）用的**后台插件**，先查清高德到底是“没网”“没 GPS”，还是“有 GPS 但它不用”，只对能确定的问题动手。

作者：jasonchen520520（IDBOSS）。上游生态：AGL-Apps-Public 插件契约。

### 具体操作流程（照做）

1. 适用 Linux/AGL 车机（2961/2978/2995/3001），安卓车机不适用；先打开高德。
2. 车机浏览器 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「高德联网与定位修复」→「在线安装」→ 回「插件」页「启用」（默认只诊断，不改系统）。
3. SSH 看结论：`cat /data/idboss/state/gaode-location-fix.log`；看完整报告：`cat /data/idboss/state/gaode-location-fix.report`。
4. 按结论码处理：`E_NO_APP` 先开高德；`A_NO_NET` 要 `fix_dns=true` 才补 DNS（有备份）；`B_TIME_BAD` 要 `apply=true` 才校时；`C_NO_GPS` 硬件没节点修不了；`D_HW_OK_APP_NOT_READ` 要 `apply=true` 才放开 GPS 节点权限；`F_OK` 不动。
5. 要自动修复：编辑 `/data/idboss/config/gaode-location-fix.json`，按需设 `apply: true`、`fix_dns: true`（不要盲开），重启插件后复查日志。
6. 停用/卸载：商店「停用」→「卸载」；停止会调 `cleanup.sh` 还原权限/DNS/临时文件，已做修复按日志备份还原。

## 它不承诺什么

这插件不会一装上就把高德修好。原因很简单：Linux 车机上高德拿定位的路不止一条——有的读 GPS 串口，有的读系统共享内存，有的根本是投屏过来的。不先看清楚，改什么都是瞎改。

所以它第一件事是**查**，把结论写成一句话给你看。

## 它怎么判

六种结论，对应六种病根：

| 结论码 | 含义 | 插件会做什么 |
| --- | --- | --- |
| `E_NO_APP` | 车机上没找到高德进程 | 什么都不做，提示先打开高德 |
| `A_NO_NET` | 没有默认路由，或域名连不通 | `fix_dns=true` 且原 DNS 为空时补公共 DNS，并留备份 |
| `B_TIME_BAD` | 网通，但系统时间偏超过 5 分钟，TLS 握手失败 | `apply=true` 时按服务器时间校时 |
| `C_NO_GPS` | 系统没有任何 GPS 设备节点 | 只报告。硬件没有，软件修不了 |
| `D_HW_OK_APP_NOT_READ` | 有 GPS 设备，但高德进程没打开它 | `apply=true` 时放开节点读权限（记录原权限，可还原） |
| `F_OK` | 高德在读 GPS 且网络正常 | 不动 |

判定依据都是硬证据，不靠猜：

- 进程：遍历 `/proc/*/cmdline`，认 autonavi / amap / 高德，并排除 shell 和插件自己；读 `/proc/<pid>/exe`、`/proc/<pid>/maps` 判断 native / jvm / android
- 高德是否真在读 GPS：看 `/proc/<pid>/fd` 里有没有指向 `/dev/ttyHS*`、`/dev/gps*`、`/dev/gnss*` 的句柄——这是它真在读串口的直接证据
- 网络：`/proc/net/route` 有无默认路由、`/sys/class/net` 网卡、`/etc/resolv.conf` 里的 DNS、`curl` 探测 amap.com
- 时间：从 HTTP `Date` 头反算与本机时间的差值——时间偏大是 TLS 失败最常见的坑
- GPS：`/dev/ttyHS* /dev/ttyUSB* /dev/ttyACM* /dev/ttyGPS* /dev/gps* /dev/gnss*`、`/sys/class/gnss`、常见 NMEA 文件

## 配置

优先级：`/data/idboss/config/gaode-location-fix.json` > 框架下发的 `PLUGIN_CONFIG` > 包内 `config.default.json`。

```json
{
  "apply": false,
  "fix_dns": false,
  "interval": 30
}
```

- `apply`：默认 **false**，只诊断。改 true 才允许校时、放开 GPS 节点权限
- `fix_dns`：默认 **false**。只在你原 DNS 一个都没有时才补，且写入前备份
- `interval`：复查间隔秒，最小 5

## 装和用

```sh
cd /data/idboss/plugins/gaode-location-fix
sh /data/idboss/compat.sh --force
/data/idboss/idboss start gaode-location-fix
cat /data/idboss/state/gaode-location-fix.log
cat /data/idboss/state/gaode-location-fix.report
```

停止会调用 `cleanup.sh`：恢复 GPS 节点原权限、恢复 DNS 配置、删临时文件。卸载后车机跟没装过一样。

## 日志和报告

- 日志：`/data/idboss/state/gaode-location-fix.log`，每轮一行结论码
- 报告：`/data/idboss/state/gaode-location-fix.report`，完整诊断明细（网卡、路由、DNS、HTTP 码、时间偏移、GPS 节点、高德进程与它打开的 GPS 句柄）

## 边界

- 只支持 Linux / AGL 车机。安卓车机不适用
- 不注入、不 Hook、不改原厂文件，也不改高德自己的安装包
- 如果结论是 `C_NO_GPS`（硬件没节点）或整机 4G 模块被锁，插件帮不上，得从硬件或网络侧解决
- 若结论是 `D_HW_OK_APP_NOT_READ` 且放开权限后高德仍不读，说明它走的是另一条定位通道，需要往它进程里喂坐标——那是下一步的 Java agent 工作，不在本版范围

## 验证状态（如实说）

- 已做：三个脚本 `sh -n` 语法检查；本地模拟环境跑通全流程——进程识别（含排除 shell 与自身）、GPS 节点识别、结论判定、`apply=true` 权限修复、`cleanup.sh` 权限还原、`CLEAN` 状态写入
- 未做：实车验证。车机当前不可达，真实的高德进程名、GPS 节点路径、DNS 配置需上车后跑一轮确认
