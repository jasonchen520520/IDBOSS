# IDBOSS ID4 天气常驻卡片（1.0.4）

> 状态：1.0.4（v10）已在 ID.4 CROZZ / 固件 3001 / HCN1.1.153 车机装车运行；v10 以不重启车机方式热替换，桩测与实车 check 通过。
> 1.0.3（v9）、1.0.0（v4）的旧包已从 `packages/` 删除，不再提供下载；要回退整机状态用底座包自带的 `rollback`。
> 适用：一汽-大众 ID.4 CROZZ（ICAS3 / HCN1.1.153 / 3001）实车验证；同系统其他 ID 车型理论可用但未实车验证。
> 作用：纯脚本、不改固件/只读分区、不杀原厂进程。卡片没数据就自动「拉起天气 App → 每秒查状态 → 一出数回桌面」，解决车机天气卡每次上车显示「天气应用程序不可用」。
> 中文名「IDBOSS ID4 天气常驻卡片」；插件 ID `weather-card-keepalive`。

## 本次发布（1.0.4）

**问题**：1.0.3 装车后「重启后还要十几秒才出天气」仍有残留，而且日志算不出准确耗时：①开机早期车机 RTC 还没校准，日志时间戳直接跳成 `2025-12-02 02:34:39`，`date +%s` 也不单调，脚本里“前 120 秒快速窗口”和日志 cost 都算不准；②开机头 90 秒脚本每轮先查卡片状态再查前景 App（各 5 秒超时），安卓没起来时一轮白花约 10 秒才轮到“探入口”，实车从脚本启动到第一次真正补数隔了近 50 秒；③卡片有数据的保鲜分支固定死等 5 秒；④**boot 把锁遗传给 watch**：`exec 7>boot.lock` 加锁后直接 spawn watch，watch 继承 fd，锁跟着 watch 走，boot 一被杀锁不释放，新 boot 永远 `flock -n` 失败，“崩了自动就位”实际等于没有；⑤看护 30 秒才查一次 watch。

**解决了什么**：计时全换成 `/proc/uptime` 单调秒，日志每行带 `[up=Xs]`，下次开机可以直接量“从 Linux 起来到出数”几秒；开机头 90 秒只探安卓入口，入口没起来 1 秒后再试、curl 超时收到 2 秒，入口一露面立刻补数，不再白等那两轮 5 秒；保鲜刷新改成每秒比卡片内容、一变就回桌面（最多等 `WAIT_OPEN` 秒）；boot spawn watch 时 `7>&-` 关掉继承的锁；看护 30 秒 → 5 秒。实车验证：手动 kill 掉 watch，boot 5 秒内把新 watch 拉起来，`boot.lock` 不再被 watch 持有。

**本次更新了什么**：`weather_kick.sh` 升 v10；`manifest.json`/`build.json` 升 1.0.4 并同步参数与哈希；重打 `IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz`；`index.json`（1.0.4）、`CHECKSUMS.txt`、README 同步；1.0.3 / 1.0.0 包保留作回退。

**没做什么 / 还差什么**：开机总时长仍受安卓侧启动速度限制（安卓没把 `com.archermind.weatheronline` 注册进 `appEntryPoints` 之前，脚本只能 1 秒轮询等它），这不是脚本能压缩的部分；`weatherTileInfos` 没有更新时间字段，保鲜只能靠“内容变了”判断，内容本来没变时会等满 `WAIT_OPEN` 秒；v10 开机提速的确切秒数要等下一次真实冷启动看 `[up=Xs]`（本轮按要求没有重启车机）。

## 上一版（1.0.3）

**问题**：1.0.2 装车后仍然出现「重启后十几秒到几十秒才出天气」。拆开机日志看到真凶不是网络也不是取数，是两处白等：①开机时安卓侧 `appEntryPoints` 还没注册，脚本第一次去补数就 `entry not found` 失败，接着吃 15/30/60 秒退避；②更关键的是开机初期 `androidRunningApp` 挂着还在启动的安卓进程，脚本按「有前台 App 就不抢」一直不动，实测白等 40 秒，等前台空了才补——补数本身只要 2~3 秒。

**解决了什么**：开机前 120 秒不再判前台（开机阶段用户还没在用车机，抢一下无感）；入口接口没就绪时改成 2 秒后再试，不吃 15 秒退避。桩测同场景对比：前台一直有安卓进程、入口 6 秒后才就绪时，v8 完全不出数（永久卡住），v9 在入口就绪后 2 秒出数。真车补数分支实测仍是 2~3 秒。

**本次更新了什么**：`weather_kick.sh` 升 v9（上述两处）；`manifest.json`/`build.json` 升 1.0.3 并同步参数与哈希；重打 `IDBOSS-ID4-天气常驻卡片-1.0.3.tar.gz`；`index.json`（1.0.3 / status listed）、`CHECKSUMS.txt`、README 同步；1.0.0 包保留作回退。

**没做什么 / 还差什么**：开机总时长仍受安卓侧启动速度限制（安卓接口没起来时脚本只能每 2 秒轮询等它），这不是脚本能压缩的部分；卡片有数据的保鲜分支仍是固定 5 秒（`weatherTileInfos` 没有更新时间字段，缩短会刷到旧温度）。



## 1. 现象与根因（一句话版）

- 车机天气卡不是权限问题，也不是 HMI 漏发：开机第 7 秒天气 App 只取一次数，网络未就绪就失败，之后再也不重试；只有人手点开天气 App 才重新取数。
- 另一条原因：车机「连着手机热点」不等于有网——常见默认路由没装上（网关实际可能是热点手机 IP，不是 `.1`）、或 `/etc/resolv.conf` 只有本地代理导致 DNS 解析失败。
- 本插件：缺默认路由就按 ARP 表真实网关补；路由在但出口不通就重建；DNS 坏就备份后改 `223.5.5.5/119.29.29.29`；桌面天气卡非 available 且无前台 App 时拉起天气 App，每秒查状态、一出数就回桌面，失败按 15/30/60 秒退避；卡片有数据后每 30 分钟保鲜刷新一次（原厂 15 分钟自动刷新被 `isGPSUAuthorized:false` 挡掉，不刷就会一直显示开机那次的老数据）；watch 退出 5 秒内自动重起，flock 保证单实例。

**v5 为什么改（出卡慢的实测原因）**：v4 开机先死等 Linux 侧网络，最多 30 轮、每轮 `nslookup`+`curl` 各带超时，最坏要等近 10 分钟才补第一次；看守每轮还跑一次网络探测。v5 改成开机最多试 3 轮（约 10~40 秒）就去补数，看守 10 秒一轮、网络体检 60 秒限频。

## 2. 需要什么（缺一样先别装）

| 项目 | 要求 |
|---|---|
| root | **需要**。写 `/data/local/weather/`、修改 `/lge/app_rw/wlan/boot-root.sh` 自启钩子、必要时改 `/etc/resolv.conf` 都要 root。 |
| SSH | **需要**。手动安装/验收/回滚走 root SSH；车机热点网关常见 `10.173.189.1:22`，以实际为准。在线商店安装后也建议 SSH 验状态。 |
| ADB | **不需要**。本车 3001 没开 5555，本插件不走 ADB。 |
| USB 有线键盘 | 日常不用；建议留一套救机（`Ctrl+Alt+F1` 进 root 控制台，防止网络脚本把网搞坏时 SSH 进不去）。 |
| IDBOSS ID4 底座 | **在线安装需要**（`http://<车机IP>:8091` 可打开）；**纯 SSH 手动安装不需要底座**，只要 root+SSH。 |
| 车机系统 | ID.4 CROZZ / 3001 / HCN1.1.153 已实车验证；manifest 写支持 2961/2978/2995/3001，但只有 3001 实车验证。 |
| 环境文件 | 必须有 `/lge/app_rw/wlan/boot-root.sh`（可写）；车机带 Androidcontrol/displayintentcenter/天气 App。 |
| 运行依赖 | 车机 `sh`、`curl`、`flock`、`iw`、`ip`、`nslookup`、`sed`、`awk`、`grep`（均车机自带）。不需要 Java、Python3.11、ADB。 |

## 3. 里面有哪些文件/脚本

| 文件 | 用途 |
|---|---|
| `manifest.json` | 商店登记：ID `weather-card-keepalive`，显示名「IDBOSS ID4 天气常驻卡片」，版本 `1.0.0`，type `script`，入口 `weather_kick.sh`，安装脚本 `install.sh`，清理 `cleanup.sh`，支持系统版本 2961/2978/2995/3001。 |
| `install.sh` | 部署脚本：把 `weather_kick.sh` 放到 `/data/local/weather/`；备份 `/lge/app_rw/wlan/boot-root.sh` 到 `.bak_before_weather`；在 `exit 0` 前插幂等钩子 `# >>> IDBOSS-WEATHER >>>`；`sh -n` 校验后立即拉起 `boot` 常驻。 |
| `weather_kick.sh` | 主脚本 v10：`boot`（flock 只留一份，直接起看守）、`watch`（开机前 90 秒只探入口（1 秒重试）、前 120 秒 2 秒一轮、之后 10 秒；卡片没数据按 status 必补、有数据每 30 分钟保鲜，失败 15/30/60 秒退避重试，退出 5 秒内重起）、`check`（打印 route/dns/net/tile 四行状态）、`kick`（单次补数，耗时写日志）。 |
| `cleanup.sh` | 停看守 + 摘除 boot-root 钩子 + 还原本插件改过的 `/etc/resolv.conf`（有备份时）。 |
| `build.json` | 构建与运行依赖声明，`verified_on: 3001 / HCN1.1.153 / ID.4 CROZZ`。 |
| `README.md` | 本说明。 |

## 4. 安装步骤

### 方式 A：商店在线安装（推荐）

1. 车机连手机热点/家里 Wi-Fi（能联网）。
2. 浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「IDBOSS ID4 天气常驻卡片」→「在线安装」。
3. 回「插件」页点「启用」。
4. SSH 验收（第 5 节）；在线安装若失败，用方式 B 手动装（两者幂等，不要重复插钩子，脚本会识别）。

### 方式 B：SSH 手动安装（不走商店也能装）

```sh
# 把本插件目录拷到车机任意临时目录，例如 /tmp/weather-src（或从商店安装目录）
scp -O -r plugins/weather-card-keepalive root@10.173.189.1:/tmp/weather-src
ssh root@10.173.189.1 'sh /tmp/weather-src/install.sh'
# 期望：脚本部署并启动 boot/watch
```

`install.sh` 做四件事：放 `/data/local/weather/weather_kick.sh`；备份 `boot-root.sh`；在 `exit 0` 前插 `# >>> IDBOSS-WEATHER >>>` 钩子（幂等）；`sh -n` 校验后立即拉起一份 `boot` 常驻。

## 5. 验收（照顺序看）

```sh
sh /data/local/weather/weather_kick.sh check
tail -n 50 /data/local/weather/weather_kick.log
```

1. `check` 输出四行：
   - `route: default via <网关> dev wlan0`（或 `none`）
   - `dns: ok` / `broken`
   - `net: ok` / `fail`
   - `tile: status=... visible=... app=[...]`
2. 整车下电再上电（冷启动），**不要手点天气**，看桌面天气卡是否出温度，并记下日志里 `kick: done ... [up=Xs]` 的秒数。
3. 正常日志应有：`boot: net i=0 ok` → `watch: start pid=`，必要时出现一次 `kick: done status=available`。
4. 拔掉热点（或断网）再上电：卡片空属正常，网络恢复后 15 秒内应自动补上。
5. 干净验收标准：冷启动后卡片有温度，且用户全程没点过天气；真实秒数看日志 `[up=Xs]`（v10 起才有这个字段），不要看 date 时间戳（开机早期 RTC 未校准）。
6. 保鲜验收：卡片有温度后放 30 分钟以上（期间不点任何 App），日志应出现第二次 `kick: done status=available`，卡片温度/天气跟着更新。

## 6. 停用、卸载、回滚

```sh
# 商店安装可在插件页停用；命令行彻底清理（按你的安装方式选一条）：
sh /data/idboss/plugins/weather-card-keepalive/cleanup.sh   # 商店在线安装
sh /tmp/weather-src/cleanup.sh                              # SSH 手动安装（插件目录还在）
# 如需删除脚本本体：
rm -rf /data/local/weather
```

- `cleanup.sh` 会：停 `weather_kick.sh`（按 PID，不误杀当前 SSH）、摘除 `boot-root.sh` 里 `IDBOSS-WEATHER` 钩子、还原本插件改动过的 `resolv.conf`。
- 回滚后车机行为回到原厂：仍需人手点天气 App 才出数据。
- 恢复 boot-root 备份可选：`cp -p /lge/app_rw/wlan/boot-root.sh.bak_before_weather /lge/app_rw/wlan/boot-root.sh`（先确认没有其他插件钩子被覆盖）。

## 7. 文件与日志位置

| 路径 | 作用 |
|---|---|
| `/data/local/weather/weather_kick.sh` | 主脚本（boot/watch/check/kick） |
| `/data/local/weather/weather_kick.log` | 运行日志 |
| `/data/local/weather/weather_kick.lock` | 单实例锁 |
| `/data/local/weather/resolv.conf.bak` | 改 DNS 前备份 |
| `/lge/app_rw/wlan/boot-root.sh` | 自启钩子所在文件（备份 `boot-root.sh.bak_before_weather`） |
| `/tmp/androidcontrol.log` | 安卓控制日志（看事务 status、visibility） |
| `/tmp/displayintentcenter.log` | 回桌面日志（看 status:executed） |

## 8. 避坑与红线（全是实车踩出来的）

1. **连上热点 ≠ 有网**：默认路由可能没装上，网关 IP 可能不是 `.1`；先 `ip route show default` + `ip neigh` 看真实网关，别凭 Wi‑Fi 图标判断。
2. **Linux 侧没网 ≠ 安卓侧没网**：本车有「媒体流量」通道在系统网卡上看不到；脚本 v4 已取消硬网络门禁，不要拿 Linux curl 结果当唯一判据。
3. **入口 UUID 每次重启都变**：天气 App uri、HomeScreen uri 必须运行时按 `name` 查；脚本已做，别改成硬编码。
4. **必须带 `type:"showEntryPoint"`**：少了它事务只创建不执行，App 不会被拉起来。
5. **JSON 里 uri 是转义的**：grep 前先 `sed 's/\\\//\//g'` 去转义。
6. **PowerShell 管道给 ssh 会把 LF 变 CRLF**：脚本会多出 `\r` 报 `command not found`；用 `base64`/`scp` 传文件，别用裸管道。
7. **`ip link set wlan0 down` 会把车机 AP（wlap）一起弄掉**，SSH 当场断；要造断网场景用 `iw dev wlan0 disconnect`。
8. **`pkill -f weather_kick.sh` 会把执行它的 SSH 命令一起杀掉**；用 PID 或 `weather_kick[.]sh` 模式，命令行不要出现裸文件名。
9. **flock 的 fd 会被子进程 `sleep` 继承**：旧看守被杀后锁最多被占 20 秒；v7 起 watch 拿不到锁直接静默退出、boot 用 `boot.lock` 只留一份，日志不再刷 `already running`。要立刻接管先杀占锁 PID 并删 `weather_kick.lock`。
10. **rootfs 只读**：不能加 systemd 单元；自启挂在既有可写链路 `/lge/app_rw/wlan/boot-root.sh` 的 `exit 0` 之前。
11. **改定位权限没用**：`isGPSUAuthorized` 一直 false，但 App 仍能取数，别在这条路上耗时间。
12. **补数会闪一下天气界面**：卡片没数据时改成每秒查卡片状态、一出数立刻回桌面（实测 1~3 秒）；卡片有数据走保鲜时 v10 改成每秒比内容、一变就回桌面，最多等 `WAIT_OPEN` 秒；嫌闪就把 `WAIT_OPEN` 调小。
13. **保鲜刷新也是拉起天气 App**：每 30 分钟一次（`REFRESH=1800`），只在桌面且没有前台 App 时做，开车导航/投屏时不会跳。嫌闪可以把 `REFRESH` 调大，或设 `REFRESH=0` 关掉保鲜（只保留「没数据才补」）。
14. **不要靠「改定位权限」指望原厂自己刷**：`isGPSUAuthorized` 一直是 false，改权限重启也无效，所以才有保鲜刷新这条兜底。

## 9. 风险

- 只调原厂只读接口，不改固件、不替换系统文件；异常时最多多闪几次天气界面。
- 会改 `/etc/resolv.conf`（仅当原 DNS 解析失败），已备份，可还原。
- 补默认路由只影响车机自己的出网路径；CarLife 走 l2tp/br0 独立路由，不受影响。

## 10. 版本变更（1.0.2 / 2026-12-30 实车）

- **v6**：补数不再固定等 5 秒，改每秒查 `weatherTileInfos`，状态一变 available 立刻回桌面；回桌面最多等 3 秒；开机不再先跑网络体检。车机实测补数分支 3 秒。
- **v7**：开机不再等「卡片可见」（实测卡片要几十秒才可见，白等 30 秒才是「重启后十几秒才出天气」的真因）。前 90 秒不判可见性、前 120 秒 3 秒一轮；`boot` 加 `boot.lock`，重复触发不再起第二份、日志不再刷 `already running`。
- **v8**：补数不再拿「卡片可见」当门禁，按 `status` 走——没数据必补、有数据才做保鲜。修掉 v7 遗留的坑：开机补数失败（入口没起来/没网）过了 90 秒又被可见性卡住，卡片一直「不可用」就永远不再补。顺带把 status 与 visibility 合成一次请求，每轮少一次接口调用。

桩测（假接口，隔离目录）结果：

| 场景 | 旧版 | v8 |
| --- | --- | --- |
| 冷启动：卡片不可见 + 无数据 | 等可见后才补 | **3 秒出数（不等可见）** |
| 补数连续失败 3 次 | 放弃/卡住 | **退避 15/30/60 秒一直重试，成功即出数** |
| 首轮网络探测次数 | 3 | 0 |

## 11. 版本变更（1.0.4 / 2026-12-30）

- **v10**：计时改用 `/proc/uptime`（开机 RTC 未校准也不会把快速窗口算错，日志带 `[up=Xs]`）；开机头 90 秒只探安卓入口、1 秒重试、curl 超时 2 秒；保鲜刷新每秒比卡片内容，一变就回桌面；`boot` spawn `watch` 时 `7>&-`，修掉“锁被 watch 继承、boot 死后新 boot 起不来”；看护 30 秒 → 5 秒。
- 实车验证（3001，不重启车机）：`kill` 掉 watch 后 boot 5 秒内拉起新实例；`check` 显示 `tile: status=available`；手动 `kick` 返回 `rc=0 cost=6s wait=max st0=available`（保鲜分支数据没变，等满 5 秒属预期）。

- **v9**：开机前 120 秒不判前台（修「开机时安卓进程占着 androidRunningApp，脚本白等 40 秒」）；入口接口没就绪改 2 秒重试（修「entry not found 后吃 15 秒退避」）。
- 桩测（前台一直有安卓进程 + 入口 6 秒后就绪）：v8 无任何补数动作；v9 在入口就绪后 2 秒出数（日志 `kick: done status=available cost=2s wait=1s`）。
