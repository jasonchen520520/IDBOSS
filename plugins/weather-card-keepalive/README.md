# IDBOSS 天气常驻卡片（ID.4 天气卡上车不显示，一次根治）

> 一句话：车机天气卡不是权限问题，也不是 HMI 漏发；是**开机那次取数失败后天气 App 再也不重试**，叠加**车机“连着热点但没有默认路由 / DNS 坏”整机其实没网**，所以只有人点开天气 App 才有数据。本插件开机自动修网 + 自动“拉起天气 → 等推数 → 回桌面”，做到上车不用点。

- 车型/固件：一汽-大众 ID.4 CROZZ（ICAS3 / HCN1.1.153 / 3001）实车验证；其他 ID 系列理论通用（同样走 androidcontrol / displayintentcenter）
- 类型：纯脚本，不动固件、不改只读分区、不杀原厂进程
- 实车结果：重启后桌面天气卡自动显示「南沙区 10°C，14/5°C，寒冷，AQI 26」，手点与非手点均正常

---

## 一、现象

1. 冷启动后桌面天气卡显示「天气应用程序不可用」；
2. 手点开天气 App，约 2~3 秒后卡片就有实时天气；
3. 把定位权限改成“始终允许”、允许后台，重启后依旧不出数据；
4. 用户反馈“车机肯定有网，连着热点还能放歌”。

## 二、根因（两条，缺一都不成立）

**A. 天气 App 只取一次，失败不重试**

- 开机第 7 秒 `refresh all` → `BackendRequest onFailure`（网络还没就绪）；
- 之后只 `goAgain/forAsleep`，不再发取数请求；
- 每 15 分钟 `Timer check city` 走到 `getWeatherInfoDataForDESCCP isGPSUAuthorized:false`，6 次全 false，随后无请求；
- HMI 侧没问题：`visibility:true` 准时发出，安卓 `onWidgetVisibilityChanged visibility : true` 同毫秒收到，App 什么都不做；
- 只有人手点开 App（AppEntryTransaction success）后 2.3 秒才推 available 数据。

**B. “连着热点”不等于“有网”**

实测同一台车：

- `iw dev wlan0 link` 显示连着 `realme GT 7 Pro FF12`（-34dBm）；
- 但 `ip route show default` 为空；ARP 里 `192.168.34.1`（常规热点网关）**FAILED**，手机真实地址是 `192.168.34.27`（AP MAC `6a:69:16:8a:c1:db`）REACHABLE；
- `ping 223.5.5.5` → `Network is unreachable`，`curl` 全 000；
- `/etc/resolv.conf` 只有 `::1` / `127.0.0.1` 本地代理，`nslookup hu-mod4.mosc.faw-vw.com` 超时；指定 `223.5.5.5` 立刻返回 `101.42.127.20`。

修复验证：补 `ip route add default via 192.168.34.27 dev wlan0` → ping 通（28ms）；DNS 改成 `223.5.5.5/119.29.29.29` → `curl https://hu-mod4.mosc.faw-vw.com` 返回 200；再拉起天气 App，12 秒后瓦片 `status:available`。

> 注意：用户明确说车机有“媒体流量”，不连 Wi‑Fi 点天气也能出数据。所以**不要把“Linux 侧探测不到网”当成唯一判据**（见坑 2），脚本 v4 已取消硬网络门禁。

## 三、方案（weather_kick.sh）

三件事，全部只调车机自带接口：

1. **网络自愈**：缺默认路由时，按 `iw dev wlan0 link` 拿热点 BSSID，从 ARP 表反查真实网关补默认路由；路由在但出口不通就拆掉重建；DNS 解析不了就改写 `/etc/resolv.conf`（有备份）。
2. **补数**：桌面天气卡 `visibility:true` 且 `status != available` 且没有前台安卓应用时，`开天气 App → 等 6 秒 → 回桌面`，成则 60 秒后再看，失败按 30s→60s→120s→300s→600s 退避。
3. **常驻**：`boot` 模式先修网（最多 2 分钟），再拉起 `watch`，watch 退出 10 秒内自动重起；flock 保证单实例。

接口（都在本机 loopback）：

- 开 App：`POST http://[::1]:49703/androidcontrol/appEntryTransactions/`，body `{"entryPoint":"<天气入口 uri>","status":"pending","type":"showEntryPoint"}`
- 回桌面：`POST http://[::1]:49704/displayintentcenter/displayIntents/`，body `{"parameter":"","showIntent":"<HomeScreen uri>","status":"pending"}`
- 读卡片：`GET http://[::1]:49703/androidcontrol/weatherTileInfos/`（看 `curentCityWeatherTile` 的 `status/visibility/currentTemperature`）
- 看前台应用：`GET http://[::1]:49703/androidcontrol/informations/` 的 `androidRunningApp`（空 = 桌面）

## 四、坑（全是实车踩出来的，按顺序看）

1. **连上热点 ≠ 有网**：默认路由可能根本没装上，网关 IP 也可能不是你以为的 `.1`。先 `ip route show default` + `ip neigh` 看真实网关，别凭 Wi‑Fi 图标判断。
2. **Linux 侧没网 ≠ 安卓侧没网**：这台车安卓与 Linux 同一网络命名空间（`/proc/<pid>/ns/net` 相同），但车机自带“媒体流量”通道在系统网卡上看不到。脚本不要拿 Linux curl 结果当唯一门禁，否则会误判“没网，不补”。
3. **入口 UUID 每次重启都变**：`/androidcontrol/appEntryPoints/` 里天气 App 的 uri、`/displayintentcenter/entryPoints/` 里的 HomeScreen uri 都会变，必须运行时按 `name` 查（本脚本已做）。硬编码 = 重启后事务只创建不执行。
4. **必须带 `type:"showEntryPoint"`**：少了它事务只会 `onCreateElement`，App 不启动，你以为发出去了其实没拉起来。
5. **JSON 里 uri 是转义的**：`\/androidcontrol\/appEntryPoints\/...`，grep 前先 `sed 's/\\\//\//g'` 去转义。
6. **PowerShell 管道给 ssh 会把 LF 变 CRLF**：脚本末尾多出 `\r`，车机上直接 `line N: : command not found`。用 `base64` 传（本仓 install.sh 也按这个思路）。
7. **`ip link set wlan0 down` 会把车机自己的 AP（wlap）一起弄掉**，SSH 当场断，只能等它自己恢复。要制造“断网”场景，用 `iw dev wlan0 disconnect`（AP 不掉，但 wlanmgr 会很快自动重连）。
8. **`pkill -f weather_kick.sh` 会把执行它的那条 SSH 命令一起杀掉**（命令行里含脚本路径），表现为 exit -1 / 连接中断。用 `pgrep` 取 PID，或模式写 `weather_kick[.]sh` 且命令行里不要再出现裸文件名。
9. **flock 的 fd 会被子进程 `sleep` 继承**：看守被杀后，锁最多还被 `sleep` 占 20 秒，新实例会打印 `watch: already running` 后退出——这是正常现象，等下一轮；要立刻接管就先杀掉占锁 PID（`/proc/*/fd` 里指向 `weather_kick.lock` 的那个）。
10. **rootfs 只读**：不能加 systemd 单元。自启挂在既有可写链路 `/lge/app_rw/wlan/boot-root.sh` 的 `exit 0` 之前，由 `wlan_startup.sh` 以 root 拉起。
11. **改定位权限没用**：`isGPSUAuthorized` 一直是 false，但 App 依然能取数（人点开就出），说明它不是必要开关，别在这条路上耗时间。
12. **补数会闪约 6 秒天气界面**：等待时长是 `WAIT_OPEN`，觉得闪就调小，但太小会取不完数据。

## 五、安装（SSH 手动部署，不走商店）

```sh
# 1) 把本目录拷到车机任意临时目录，例如 /data/local/weather-src
# 2) 执行
sh /data/local/weather-src/install.sh
# 3) 看状态
sh /data/local/weather/weather_kick.sh check
```

`install.sh` 做四件事：把 `weather_kick.sh` 放到 `/data/local/weather/`；备份 `boot-root.sh`；在 `exit 0` 前插入 `# >>> IDBOSS-WEATHER >>>` 钩子（幂等）；`sh -n` 语法校验后立即拉一份 `boot` 常驻。

## 六、验收（照这个顺序看）

1. `sh /data/local/weather/weather_kick.sh check` 输出四行：
   - `route: default via <网关> dev wlan0`（或 none）
   - `dns: ok` / `broken`
   - `net: ok` / `fail`
   - `tile: status=... visible=... app=[...]`
2. 整车下电再上电（冷启动），**不要手点天气**，等 30~90 秒看桌面天气卡是否出温度；
3. 看日志：`tail -f /data/local/weather/weather_kick.log`，正常应有 `boot: net i=0 ok` → `watch: start pid=`，必要时出现一次 `kick: done status=available`；
4. 拔掉热点（或断网）再上电：卡片空属正常，网络恢复后 20 秒内应自动补上；
5. 干净验收标准：冷启动 90 秒内卡片有温度，且用户全程没点过天气。

## 七、回滚

```sh
sh /data/local/weather-cleanup.sh   # 即本目录 cleanup.sh：停看守 + 摘钩子 + 还原 resolv.conf（若有备份）
```

回滚后车机行为回到原厂：仍需人手点天气 App 才出数据。

## 八、文件与日志

| 路径 | 作用 |
|---|---|
| `/data/local/weather/weather_kick.sh` | 主脚本（boot/watch/check/kick） |
| `/data/local/weather/weather_kick.log` | 运行日志 |
| `/data/local/weather/weather_kick.lock` | 单实例锁 |
| `/data/local/weather/resolv.conf.bak` | 改 DNS 前的备份 |
| `/lge/app_rw/wlan/boot-root.sh` | 自启钩子所在文件（备份 `boot-root.sh.bak_before_weather`） |
| `/tmp/androidcontrol.log` | 安卓控制日志（看事务 status、visibility） |
| `/tmp/displayintentcenter.log` | 回桌面日志（看 status:executed） |

## 九、风险

- 只调原厂只读接口，不改固件、不替换系统文件；异常时最多多闪几次天气界面。
- 会改 `/etc/resolv.conf`（仅当原 DNS 解析失败），已备份，可还原。
- 补默认路由只影响车机自己的出网路径；CarLife 走 l2tp/br0 独立路由，不受影响。
