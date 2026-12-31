# IDBOSS ID4 HUD CarLife歌词（0.1.3）

> 状态：0.1.3 与蓝牙版同步提速。注入库取帧节流 0.5→0.125 秒，车上实测推一句词到玻璃 **127~129 毫秒**（改前 104~295 毫秒）。`hud_watcher.sh` 同时升 v5.9。
> 仍未测：CarLife 播歌从头到尾听感是否一直同步（要人听）。

## 0.1.3 发布（2026-12-30）：换掉取帧那半秒

**问题**：CarLife 歌词换行时，玻璃要晚半秒才出来。根和蓝牙版同一个——注入库 `libar_probe.so` 每 0.5 秒才取一次新帧。

**解决了什么**
- 单字节二进制补丁把总闸 `0x1c34` 从 `fmov d4,#0.5` 改成 `fmov d4,#0.125`（`6c→68`），只改总闸，其余三处 0.5 阈值不动。
- `hud_watcher.sh` 升 v5.9（车机现行版本回流）。
- 安装 `install.sh` 的 so 覆盖改成 `.new` + `mv` 换 inode，不再原地改写被 AR 映射的文件。
- 实测：推一句词到玻璃 127 / 129 / 127 毫秒。

**本次更新了什么**：`libar_hud.so` 0.125 秒版（sha256 `85465df6…`）、`hud_watcher.sh` v5.9、`install.sh`、`idboss/manifest.json` 升 0.1.3；新包 `IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz`，旧 0.1.1/0.1.2 包已删。

## 0.1.2 发布（2026-12-30）：把实车修好的本体回流仓库

**问题**：0.1.1 的包里装的仍是老本体（`bt_hud_lyric.py v6.2` + 拆开的 `bt_watcher.sh` / `carlife_watcher.sh`），而车上真正修好残留的那套（`bt_hud_lyric.py v6.8` + 统一看守 `hud_watcher.sh v5.8`）当时只在车机上，没进仓库。结果车友装 0.1.1 还是会在下次上车看到上一首歌词；自己车上因为直接改了文件所以看不到。

**解决了什么**
- 仓库里现在就是车上那一套，逐字节一致（sha256 已核）：`bt_hud_lyric.py` v6.8（14599 B）、`hud_watcher.sh` v5.8（8350 B）、`start_hud.sh` / `stop_hud.sh` / `cleanup_cache.sh` / `boot_hud.sh` / `hud_doctor.sh`、`hud_rect_empty.bin`（12 B 空帧）、`hud_daemon`（7864472 B）、`glyph36.gly`（2673604 B）。
- 残留是怎么根治的：看守开机先盖一次空帧（不依赖任何后台进程）；没连手机时开机头 120 秒每轮盖、之后每 30 秒盖；断开/暂停两轮后清屏并停后台；`stop_hud.sh` 不再删 `/dev/shm/hud_rect.bin`（删了探针就挂着最后一句）；空帧带递增序号，探针才会认。
- 蓝牙与 CarLife 现在共用这一个看守：装任一个插件都能同时管两种来源；0.1.2 会自动清掉 0.1.1 遗留的 `bt_watcher.sh` / `carlife_watcher.sh`，不会两套看守打架。

**本次更新了什么**：两个插件版本升 0.1.2，包内换成本体全套（含 daemon 与字形表）；`install.sh` 改为统一装 `hud_watcher.sh` 并落 `hud_rect_empty.bin`；`idboss/run.sh` 改为同步整套并只起统一看守；`manifest.json` 的 `match` 改成 `hud_watcher.sh`，前置说明改到底座 1.2。

**实测发现的新问题（本轮未解决）**：2026-12-30 随车只读核对，看守日志每约 3 分钟就出现一次 `watcher v5.8 start`，同时 `播放中但 AR=failed → 受控重启 arcreator.service` 已累计 32 次。原因是 AR 一重启，`/vw/hmiroot.sh` 就重跑 `start_hud.sh` + `boot_hud.sh`，把看守和 daemon 换成新实例（daemon pid 每轮都变），于是「清屏 → 投放 → 又 failed → 再重启」循环，歌词实际没投上去，玻璃上留的是旧帧。这才是『每次上车残留』的主因，空帧序号只是次要一层。

**没做什么 / 还差什么**：两个插件共用同一个看守，插件页里两个插件会同时显示在运行（同一个进程），这是预期；「锁车 10 分钟再上车、手机没连时 HUD 为空」仍未验收；AR 反复 failed 的根因要在车上继续查（要我连车机就得开热点）。本轮没重启车机。

> 适用：一汽-大众 ID.4 CROZZ / 车机软件 `3001` / HMI `HCN1.1.153` / 原厂 AR-HUD。其他固件不要装。
> 作用：只管 CarLife 连接车机播放歌曲时的歌词，逐句投到 AR-HUD。红绿灯倒计时已彻底移除（`HUD_CAPTURE=0`，不抓屏、不落截图）；只投 AR-HUD，不投中控屏；日志不写歌词正文。
> 另有独立插件「IDBOSS ID4 HUD 蓝牙歌词」只管手机蓝牙媒体，两个可同时启用、各管各的来源。

## 0.1.1 修复：没连手机前的旧歌词残留

- 根因：旧看守停 daemon 后把空帧文件直接复制回 `/dev/shm/hud_rect.bin`，序号没变，探针按 `seq` 判断新帧会直接忽略，最后一首歌词就留在玻璃上；daemon 不在时更没人去清。
- 修复：`hud_common.sh` 新增 `write_empty_frame`，每次先读当前帧序号再写“序号 +1 的空帧”，不依赖 daemon 活着；看守启动、暂停、断开、停 daemon 都走这条清屏；`start_hud.sh` 启动 daemon 前也先清一次。
- 额外：蓝牙脚本在播放停止或 `btapp` 退出/重启时主动推空歌词；蓝牙连着但没播放、CarLife 连着但没暂停时各清一次，另一个来源正在播放则不抢。
- 验收重点：车机刚上电、手机还没连之前，HUD 不应再出现上一首；连上播放后再暂停/断开，2~4 秒内清空。

## 1. 需要什么（缺一样先别装）

| 项目 | 要求 |
|---|---|
| root | **需要**。首次装 HUD 注入本体改 `/data/lge/ar_creator/imu/imu.txt`、写 `arcreator.service` override、写钩子、装底座都要 root。 |
| SSH | **需要**。在线安装前先用 root SSH 装 HUD 注入本体、验状态、回滚。车机热点网关常见 `10.173.189.1:22`，以实际为准。 |
| ADB | **不需要**。本车 3001 没开 5555，本插件不走 ADB。 |
| USB 有线键盘 | 日常不用；建议留一套救机（`Ctrl+Alt+F1` 进 root 控制台）。 |
| IDBOSS ID4 底座 | **必须先装**（`IDBOSS-ID4-1.6.5.zip`），商店 `http://<车机IP>:8091` 可用，SSH 可登录。 |
| Python 3.11 | **本插件不需要**。CarLife 看守不调用 `/data/idboss/py311`；只有蓝牙歌词插件需要 Python3.11。`install.sh` 生成/修补 HUD 配置时用系统 `python`（车机自带，若缺失可先补齐）。 |
| HUD 注入本体 | 首次要执行 `CONFIRM=YES sh /data/idboss/plugins/hud-carlife-lyric/install.sh`；已装过 IDBOSS ID4 HUD 本体的可跳过。 |
| 车辆状态 | 安装/更新/回滚必须**驻车 P 挡**，安装会重启 `arcreator.service`，HUD 闪一下。 |
| 手机/线 | 安卓手机装百度 CarLife（或手机自带 CarLife），USB 线能传数据；无线按原车方式。 |
| 运行依赖 | 车机 `sh`、`curl`、`flock`、`awk`、`sed`、`grep`、`ps`、`pidof`、`systemctl`、`python`（安装时配置用）、`/data/local/hud/hud_daemon`（本包带 arm64 二进制）、`libar_hud.so`。 |

## 2. 里面有哪些文件/脚本

| 文件 | 用途 |
|---|---|
| `idboss/manifest.json` | 商店登记：ID `hud-carlife-lyric`，显示名「IDBOSS ID4 HUD CarLife歌词」，版本 `0.1.2`，入口 `idboss/run.sh`，匹配进程 `hud_watcher.sh`，`autostart:true`，并带完整操作指引。 |
| `idboss/run.sh` | IDBOSS ID4 托管入口：把公共核心、`hud_watcher.sh`、空帧、daemon、字形表从插件目录同步到 `/data/local/hud`，清掉 0.1.1 遗留的 `bt_watcher.sh` / `carlife_watcher.sh`，必要时重启看守，拉起统一看守 `hud_watcher.sh`。 |
| `install.sh` | **首次装 HUD 注入本体**（驻车 P 挡、`CONFIRM=YES sh install.sh`）：备份原厂 `imu.txt`/`/vw/hmiroot.sh` → 放 daemon/探针/看守脚本 → 改 `imu.txt`、写 systemd override（`FailureAction=none`）、写 boot-root 钩子、挂阻塞欢迎图 → 重启 `arcreator.service` 并验证 `libar_probe.so` 映射；失败自动回滚。 |
| `uninstall.sh` | **回原厂**：清屏、杀 watcher/daemon、删 systemd override、摘 boot-root 钩子、还原 `imu.txt`/`hmiroot.sh`、删探针与临时帧，重启 `arcreator.service`，输出 `STOCK_OK`。两个 HUD 歌词插件共用此本体，执行前先停用两个插件。 |
| `start_hud.sh` | 启动 `hud_daemon`（带 flock 串行）；CarLife 模式 `HUD_DISABLE_PLAYBACK=0`，开启 daemon 播放轮询。 |
| `stop_hud.sh` | 停我方 `hud_daemon`（只停自己的进程）。 |
| `boot_hud.sh` | boot-root 开机钩子调用：等 HMI/AR 就绪后拉起本插件看守。 |
| `hud_watcher.sh` | 统一看守 v5.8（锁 `/data/local/hud/hud_watcher.lock`，日志 `hud_watcher.log`）：每 2 秒只读探测 CarLife 会话与蓝牙媒体是否在播 → 需要时拉起 `hud_daemon` 与 `bt_hud_lyric.py` 并 `POST /on`；断开/暂停两轮确认后清屏、停后台、清缓存；**开机先盖一次空帧，没连手机时开机头 120 秒每轮盖、之后每 30 秒盖**（残留根治点）；播放中 AR 异常仅受控重启 `arcreator.service`（先确认 FailureAction=none，20 秒冷却、最多 5 次），绝不整机重启。 |
| `hud_daemon` | 自研 HUD 叠加守护（arm64），状态 HTTP `127.0.0.1:8100`（`/state`、`/lyric`、`/on`、`/off`），只写 AR-HUD screen1/layer4000；CarLife 播放时读当前歌词行（0.2.9：`title=当前歌词行、artist=歌名 — 歌手`直接采用当前行，不再按 LRC 时间轴错推）。 |
| `libar_hud.so` | 注入 `AR_Creator` 的叠加库（通过 `imu.txt` 路径加载），只画歌词，不抓屏。 |
| `patch_ar_creator.py` | 生成/修补 HUD 注入配置的辅助脚本。 |
| `ar_start_wait.sh` | 等待 `arcreator.service` 启动/映射探针的辅助脚本。 |
| `blank_welcome_1225x490.png` | 启动时阻塞原厂欢迎图，防止原厂元素盖歌词；回滚时 umount 还原。 |
| `cleanup_cache.sh` | 清 `/dev/shm` 帧、off 标记、`__pycache__` 等残留；不删探针仍映射的帧文件。 |
| `hud_doctor.sh` | 一键诊断：进程、8100 端口、探针映射、日志、帧文件、亮屏状态。 |
| `README.md` | 本说明。 |

## 3. 安装前清旧版

1. 商店「插件」页先停用并卸载旧「IDBOSS ID4 HUD 歌词同步」（`hud-lyric-sync` 0.4.0）及旧 `hud-lyric`、`hud-lyric-cl`、`hud-traffic-light-hud` 等旧插件。
2. 如果装过旧的红绿灯倒计时/抓屏插件，确保已卸载；本插件 `HUD_CAPTURE=0` 不抓屏。
3. 若同时要用蓝牙歌词，另装「IDBOSS ID4 HUD 蓝牙歌词」；两个插件共用 `/data/local/hud` 公共核心，**不要**再手动运行旧 `hud_watcher.sh`（`run.sh` 会自动清掉）。
4. 核对没有旧进程：`ps -ef | grep -E 'hud_watcher|hud_daemon|bt_hud_lyric|light_capture' | grep -v grep`。

## 4. 安装步骤

### 第 1 步：首次装 HUD 注入本体（驻车 P 挡）

先装好 IDBOSS ID4 底座（见 [车友安装指南](../../docs/车友安装指南.md)），然后：

```sh
# 商店在线安装插件后（或先把本插件包解到 /data/idboss/plugins/hud-carlife-lyric）
ssh root@10.173.189.1
CONFIRM=YES sh /data/idboss/plugins/hud-carlife-lyric/install.sh
```

期望输出：`INJECT_OK daemon_pid=<pid>` 和「已安装 IDBOSS ID4 HUD CarLife歌词。红绿灯倒计时已关闭，只投 AR-HUD 歌词。」。安装会重启 `arcreator.service`，HUD 闪一下属正常；失败会自动回滚并打印 `INJECT_FAIL`（保留 `/tmp/ar_override.log` 与 `/data/local/hud/backup_*` 排查）。

### 第 2 步：商店在线安装并启用

1. 车机连手机热点/家里 Wi-Fi。
2. 浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」。
3. 找到「IDBOSS ID4 HUD CarLife歌词」→「在线安装」。
4. 到「插件」页点「启用」。启用后 `idboss/run.sh` 会把插件里的最新文件同步到 `/data/local/hud` 并拉起统一看守 `hud_watcher.sh`；重启车机后 `autostart:true` 自动拉起。

### 方式 B：SSH 手动安装（商店不可用时）

```sh
scp -O packages/IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz root@10.173.189.1:/tmp/
ssh root@10.173.189.1
mkdir -p /data/idboss/plugins/hud-carlife-lyric
tar -xzf /tmp/IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz --strip-components=1 -C /data/idboss/plugins/hud-carlife-lyric
chmod +x /data/idboss/plugins/hud-carlife-lyric/*.sh /data/idboss/plugins/hud-carlife-lyric/hud_daemon
CONFIRM=YES sh /data/idboss/plugins/hud-carlife-lyric/install.sh
# 商店登记/同步后启用，或手动执行 idboss/run.sh
```

## 5. 使用与验收

1. 手机打开百度 CarLife，用能传数据的 USB 线连车机（无线按原车方式），车机「App-Connect」→「Baidu CarLife」。
2. 在 CarLife 里放歌（音乐 App 支持歌词显示；CarLife 当前媒体信息带歌词行）。
3. 看 AR-HUD：歌词逐句出现、跟当前句同步；中控屏不出 HUD 歌词。
4. SSH 核对：

```sh
wget -qO- http://127.0.0.1:8100/state | head -c 500; echo
sh /data/local/hud/hud_doctor.sh
ps -ef | grep -E 'hud_watcher\.sh|hud_daemon' | grep -v grep
tail -n 40 /data/local/hud/hud_watcher.log
tail -n 40 /data/local/hud/hud.log
```

- `state` 有返回；CarLife 放歌时 `lyric.text` 随歌词逐句变化。
- 断开 CarLife 两轮后：若蓝牙歌词插件没在活跃，HUD 清空、停 `hud_daemon`、清缓存；若蓝牙插件在播放则保留 daemon 给蓝牙。
- **锁车后再上车**：锁车断开时看守先盖空帧再停后台，所以下次上车、手机还没连时 HUD 是空的；蓝牙/CarLife 重新连上播放后看守自动拉起 daemon 与歌词读取并 `/on`，不用手动开关（v5.8 已在本车实车验证）。
- 同时装了蓝牙歌词插件时：两边各守各的来源，CarLife 连着时蓝牙看守把 daemon 切到混合模式（CarLife 轮询开、蓝牙脚本仍管蓝牙）；断开时只清自己那边，不互杀。

## 6. 停用、卸载、回滚

```sh
# 1) 暂时不用：商店「插件」页点停用（停统一看守 hud_watcher.sh；HUD 注入本体保留）
sh /data/local/hud/cleanup_cache.sh

# 2) 只卸载 CarLife 歌词插件：商店点卸载；插件目录删除后不影响蓝牙歌词插件
rm -rf /data/idboss/plugins/hud-carlife-lyric

# 3) 彻底回原厂（两个 HUD 歌词插件都停用后执行）：
CONFIRM=YES sh /data/idboss/plugins/hud-carlife-lyric/uninstall.sh
# 或以前装过留下的 /data/local/hud/uninstall.sh
# 期望输出：RESTORED pid=... 和 STOCK_OK
```

- `uninstall.sh` 会清掉公共 HUD 核心、探针、daemon、两个看守；如果还要用蓝牙歌词，之后需重新安装或重跑对应插件 `install.sh` + 启用。
- **不要删除 `/dev/shm/hud_rect.bin` 等正在映射的帧文件**（会导致探针挂住最后一句），用 `cleanup_cache.sh`/`uninstall.sh` 规范清理。

## 7. 避坑与红线

1. **禁止整机重启；禁止 `systemctl stop/restart vw-hmi`**：会触发整车重启。只允许插件在特定条件下受控重启 `arcreator.service` 单服务。
2. **必须驻车 P 挡安装/回滚**：安装/卸载会重启 `arcreator.service`，HUD 会闪，开车中不要做。
3. **必须先装 HUD 注入本体再启用插件**：只装商店包没跑 `install.sh`，`idboss/run.sh` 会在日志提示「HUD 本体未安装」并退出，HUD 不会亮歌词。
4. **本插件不需要 Python3.11**：不要再为它装/改 `/data/idboss/py311`；那是蓝牙歌词插件专用。`install.sh` 需要车机 `python` 用于配置生成。
5. **旧合并插件不能留**：旧 `hud-lyric-sync`、`hud_watcher.sh` 会和新看守抢 HUD，`run.sh` 会自动杀旧并删除，但装前仍应卸载旧插件。
6. **不要碰原厂 `vw-hmi`**：只停/启我方 `hud_daemon` 和两个看守。
7. **不写歌词正文到日志，不落截图**：红绿灯抓屏已移除（`HUD_CAPTURE=0`）；调试文件只走 `/dev/shm`，用完立即清；`cleanup_cache.sh` 和 `uninstall.sh` 会清残留。
8. **不要手动改 `imu.txt`/`/vw/hmiroot.sh`**：安装脚本已备份原厂到 `/data/local/hud/imu.txt.orig`、`hmiroot.sh.orig`；回滚用 `uninstall.sh`。
9. **安装失败自动回滚**：看到 `INJECT_FAIL` 不要反复重装，先保留 `/tmp/ar_override.log` 和 `/data/local/hud/backup_*` 再查。
10. **保留 SSH 或 USB 键盘退路**：HUD 异常时先停插件，再断电重启中控。
11. **只投 AR-HUD，不投中控屏**：只写 screen1/layer4000；如果歌词跑到中控屏或倒立，说明装错旧包/旧插件，卸载重装本包并重启中控。