# IDBOSS ID4 HUD 蓝牙歌词（0.1.1）
> ⚠️ 已知问题（2026-12-30）：0.1.1 包里的歌词本体仍是 `v6.2` / 看守 `bt_watcher.sh` 旧版。实车已在跑 `bt_hud_lyric.py v6.8` + `hud_watcher.sh v5.8`（修复上车没连手机时残留、假播放不清屏），但那份代码还没回流仓库，**装 0.1.1 仍可能在下次上车看到上一首残留**。下一步：回流 v6.8/v5.8 并另发 0.1.2，不覆盖 0.1.1。

> 状态：底层蓝牙歌词读取器 `bt_hud_lyric.py` v6.2 已在 0.4.0 合并版实车验证（2026-12-28）；本 0.1.1 修复版增加了启动/暂停/断开时递增序号空帧清旧歌词；与 CarLife 歌词并存、锁车后再上车整链路仍需实车复验。
> 适用：一汽-大众 ID.4 CROZZ / 车机软件 `3001` / HMI `HCN1.1.153` / 原厂 AR-HUD。其他固件不要装。
> 作用：只管手机蓝牙（A2DP 已连接或蓝牙媒体播放）的歌词，逐句投到 AR-HUD。红绿灯倒计时已彻底移除（`HUD_CAPTURE=0`，不抓屏、不落截图）；只投 AR-HUD，不投中控屏；日志不写歌词正文。
> 另有独立插件「IDBOSS ID4 HUD CarLife歌词」只管 CarLife，两个可同时启用、各管各的来源。

## 0.1.1 修复：没连手机前的旧歌词残留

- 根因：旧看守停 daemon 后把空帧文件直接复制回 `/dev/shm/hud_rect.bin`，序号没变，探针按 `seq` 判断新帧会直接忽略，最后一首歌词就留在玻璃上；daemon 不在时更没人去清。
- 修复：`hud_common.sh` 新增 `write_empty_frame`，每次先读当前帧序号再写“序号 +1 的空帧”，不依赖 daemon 活着；看守启动、暂停、断开、停 daemon 都走这条清屏；`start_hud.sh` 启动 daemon 前也先清一次。
- 额外：蓝牙脚本在播放停止或 `btapp` 退出/重启时主动推空歌词；蓝牙连着但没播放、CarLife 连着但没暂停时各清一次，另一个来源正在播放则不抢。
- 验收重点：车机刚上电、手机还没连之前，HUD 不应再出现上一首；连上播放后再暂停/断开，2~4 秒内清空。

## 1. 需要什么（缺一样先别装）

| 项目 | 要求 |
|---|---|
| root | **需要**。首次装 HUD 注入本体改 `/data/lge/ar_creator/imu/imu.txt`、写 `arcreator.service` override、写钩子，必须 root；装 IDBOSS ID4 底座也需要 root。 |
| SSH | **需要**。在线安装前先用 root SSH 装 HUD 注入本体、验状态、回滚。车机热点网关常见 `10.173.189.1:22`，以实际为准。 |
| ADB | **不需要**。本车 3001 没开 5555，本插件不走 ADB。 |
| USB 有线键盘 | 日常不用；建议留一套救机（`Ctrl+Alt+F1` 进 root 控制台）。 |
| IDBOSS ID4 底座 | **必须先装**（`IDBOSS-ID4-1.1.zip`），商店 `http://<车机IP>:8091` 可用，SSH 可登录。 |
| Python 3.11 | **蓝牙歌词必需**：脚本写死 `/data/idboss/py311/bin/python3`；车机自带 Python2.7 是被裁的，不能替代。先检查 `ls -l /data/idboss/py311/bin/python3`；没有就按第 4 节用 `install-py311.sh` 装。 |
| HUD 注入本体 | 首次要执行 `CONFIRM=YES sh /data/idboss/plugins/hud-bt-lyric/install.sh`；已装过 IDBOSS ID4 HUD 本体的可跳过。 |
| 车辆状态 | 安装/更新/回滚必须**驻车 P 挡**，安装会重启 `arcreator.service`，HUD 闪一下。 |
| 手机/媒体 | 手机蓝牙连车机并播放音乐（AVRCP 媒体通知带歌词；部分播放器歌词由本脚本从车机蓝牙堆读取）。 |
| 运行依赖 | 车机 `sh`、`curl`、`flock`、`awk`、`sed`、`grep`、`ps`、`pidof`、`systemctl`、`python3.11`、`/data/local/hud/hud_daemon`（本包带 arm64 二进制）、`libar_hud.so`。 |

## 2. 里面有哪些文件/脚本

| 文件 | 用途 |
|---|---|
| `idboss/manifest.json` | 商店登记：ID `hud-bt-lyric`，显示名「IDBOSS ID4 HUD 蓝牙歌词」，版本 `0.1.1`，入口 `idboss/run.sh`，匹配进程 `bt_watcher.sh`，`autostart:true`，并带完整操作指引。 |
| `idboss/run.sh` | IDBOSS ID4 托管入口：把公共核心、`bt_watcher.sh`、`bt_hud_lyric.py` 从插件目录同步到 `/data/local/hud`，清旧 `hud_watcher.sh`，必要时重启看守，拉起 `bt_watcher.sh`。 |
| `install.sh` | **首次装 HUD 注入本体**（驻车 P 挡、`CONFIRM=YES sh install.sh`）：备份原厂 `imu.txt`/`/vw/hmiroot.sh` → 放 daemon/探针/看守脚本 → 改 `imu.txt`、写 systemd override（`FailureAction=none`）、写 boot-root 钩子、挂阻塞欢迎图 → 重启 `arcreator.service` 并验证 `libar_probe.so` 映射；失败自动回滚。 |
| `uninstall.sh` | **回原厂**：清屏、杀 watcher/daemon/bt 脚本、删 systemd override、摘 boot-root 钩子、还原 `imu.txt`/`hmiroot.sh`、删探针与临时帧，重启 `arcreator.service`，输出 `STOCK_OK`。两个 HUD 歌词插件共用此本体，执行前先停用两个插件。 |
| `install-py311.sh` | 给裁剪过的车机 Python2.7 装独立 Python3.11 到 `/data/idboss/py311`。用法 `sh install-py311.sh /tmp/py311.tar.gz`；需要外部 Python3.11 压缩包（见第 4 节）。 |
| `start_hud.sh` | 启动 `hud_daemon`（带 flock 串行），设置 `HUD_DISABLE_PLAYBACK` 等环境，不碰原厂 HMI。 |
| `stop_hud.sh` | 停我方 `hud_daemon`（只停自己的进程）。 |
| `boot_hud.sh` | boot-root 开机钩子调用：等 HMI/AR 就绪后拉起本插件看守。 |
| `bt_watcher.sh` | 蓝牙看守（锁 `/data/local/hud/bt_watcher.lock`，日志 `/data/local/hud/bt_watcher.log`）：检测蓝牙连接/播放→拉起 daemon（按需模式 1 关闭 CarLife 轮询）、拉起 `bt_hud_lyric.py`、`POST /on`；断开两轮确认后杀脚本、清屏、停 daemon、清缓存；播放中 AR 异常时仅受控重启 `arcreator.service`（20 秒冷却、最多 5 次）。 |
| `bt_hud_lyric.py` | 蓝牙歌词读取器 v6.2：读 `btapp` 匿名 rw 堆 AVRCP 媒体通知；10Hz 快扫 + 2Hz 全堆 16MB 回退；时间戳回绕纠偏；2.5 秒卡滞 resync；0.8 秒 keepalive；调 `127.0.0.1:8100/lyric` 推歌词。 |
| `hud_common.sh` | 两个 HUD 插件共用：蓝牙/CarLife 连接判定、清屏、空闲收尾、AR 自愈。 |
| `hud_daemon` | 自研 HUD 叠加守护（arm64），状态 HTTP `127.0.0.1:8100`（`/state`、`/lyric`、`/on`、`/off`），只写 AR-HUD screen1/layer4000。 |
| `libar_hud.so` | 注入 `AR_Creator` 的叠加库（通过 `imu.txt` 路径加载），画歌词，不抓屏。 |
| `patch_ar_creator.py` | 生成/修补 HUD 注入配置的辅助脚本；不在原厂文件上留调试垃圾。 |
| `ar_start_wait.sh` | 等待 `arcreator.service` 启动/映射探针的辅助脚本。 |
| `blank_welcome_1225x490.png` | 启动时阻塞原厂欢迎图，防止原厂元素盖歌词；回滚时 umount 还原。 |
| `cleanup_cache.sh` | 清 `/dev/shm` 帧、off 标记、`__pycache__` 等残留；不删探针仍映射的帧文件。 |
| `hud_doctor.sh` | 一键诊断：进程、1100/8100 端口、探针映射、日志、帧文件、亮屏状态。 |
| `README.md` | 本说明。 |

## 3. 安装前清旧版

1. 商店「插件」页先停用并卸载旧「IDBOSS ID4 HUD 歌词同步」（`hud-lyric-sync` 0.4.0）及旧 `hud-lyric`、`hud-lyric-bt`、`hud-traffic-light-hud` 等旧插件。
2. 如果装过旧的红绿灯倒计时/抓屏插件，确保已卸载；本插件 `HUD_CAPTURE=0` 不抓屏。
3. 若同时要用 CarLife 歌词，另装「IDBOSS ID4 HUD CarLife歌词」；两个插件共用 `/data/local/hud` 公共核心，**不要**再手动运行旧 `hud_watcher.sh`（`run.sh` 会自动清掉）。
4. 核对没有旧进程：`ps -ef | grep -E 'hud_watcher|bt_hud_lyric|hud_daemon|light_capture' | grep -v grep`。

## 4. 安装步骤

### 第 0 步：检查/安装 Python 3.11（蓝牙歌词必需）

```sh
ssh root@10.173.189.1 '/data/idboss/py311/bin/python3 -V && /data/idboss/py311/bin/python3 -c "import json,socket;print(\"PY3_OK\")"'
```

如果提示不存在：

1. 电脑下载 `cpython-3.11.18+20261215-aarch64-unknown-linux-gnu-install_only_stripped.tar.gz`（28,926,096 字节），改名为 `py311.tar.gz`，传到车机 `/tmp/py311.tar.gz`：

```sh
scp -O py311.tar.gz root@10.173.189.1:/tmp/py311.tar.gz
scp -O plugins/hud-bt-lyric/install-py311.sh root@10.173.189.1:/tmp/install-py311.sh
```

2. 车机 root shell 执行：

```sh
sh /tmp/install-py311.sh /tmp/py311.tar.gz
# 期望输出：Python 3.11.18 / PY3_OK
```

> 本仓库不携带 28MB 的 Python 压缩包；只带了安装脚本。没有这个运行时，蓝牙看守不会报错退出，但不会启动歌词读取器，HUD 不会有蓝牙歌词（日志会有 `bt_hud_lyric.py` 未拉起/无歌词）。

### 第 1 步：首次装 HUD 注入本体（驻车 P 挡）

先装好 IDBOSS ID4 底座（见 [车友安装指南](../../docs/车友安装指南.md)），然后：

```sh
# 商店在线安装插件后（或先把本插件包解到 /data/idboss/plugins/hud-bt-lyric）
ssh root@10.173.189.1
CONFIRM=YES sh /data/idboss/plugins/hud-bt-lyric/install.sh
```

期望输出：`INJECT_OK daemon_pid=<pid>` 和「已安装 IDBOSS ID4 HUD 蓝牙歌词。红绿灯倒计时已关闭，只投 AR-HUD 歌词。」。安装会重启 `arcreator.service`，HUD 闪一下属正常；失败会自动回滚并打印 `INJECT_FAIL`（保留 `/tmp/ar_override.log` 与 `/data/local/hud/backup_*` 排查）。

### 第 2 步：商店在线安装并启用

1. 车机连手机热点/家里 Wi-Fi。
2. 浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」。
3. 找到「IDBOSS ID4 HUD 蓝牙歌词」→「在线安装」。
4. 到「插件」页点「启用」。启用后 `idboss/run.sh` 会把插件里的最新文件同步到 `/data/local/hud` 并拉起 `bt_watcher.sh`；重启车机后 `autostart:true` 自动拉起。

### 方式 B：SSH 手动安装（商店不可用时）

```sh
scp -O packages/IDBOSS-ID4-HUD蓝牙歌词-0.1.1.tar.gz root@10.173.189.1:/tmp/
ssh root@10.173.189.1
mkdir -p /data/idboss/plugins/hud-bt-lyric
tar -xzf /tmp/IDBOSS-ID4-HUD蓝牙歌词-0.1.1.tar.gz --strip-components=1 -C /data/idboss/plugins/hud-bt-lyric
chmod +x /data/idboss/plugins/hud-bt-lyric/*.sh /data/idboss/plugins/hud-bt-lyric/hud_daemon
CONFIRM=YES sh /data/idboss/plugins/hud-bt-lyric/install.sh
# 商店登记/同步后启用，或手动执行 idboss/run.sh
```

## 5. 使用与验收

1. 手机蓝牙连车机，打开音乐播放器放歌（歌词源要带歌词；部分 App 需在 App 里开桌面歌词/车载歌词）。
2. 看 AR-HUD：歌词逐句出现在 HUD 上、跟当前句同步，中控屏不出歌词。
3. SSH 核对：

```sh
wget -qO- http://127.0.0.1:8100/state | head -c 500; echo
sh /data/local/hud/hud_doctor.sh
ps -ef | grep -E 'bt_watcher\.sh|bt_hud_lyric\.py|hud_daemon' | grep -v grep
tail -n 40 /data/local/hud/bt_watcher.log
tail -n 40 /data/local/hud/bt_hud_lyric.log
```

- `state` 有返回；播放时 `lyric.text` 随歌词逐句变化。
- 断开蓝牙/停止播放两轮后：HUD 清空，`bt_hud_lyric.py` 被杀，若 CarLife 也没连则 `hud_daemon` 停、缓存清空。
- **锁车后再上车**：蓝牙重新连上/播放后，`bt_watcher.sh` 自动拉起 daemon 和 `bt_hud_lyric.py` 并 `/on`，不用手动开关（本拆分包的该链路待实车复验）。
- 同时装了 CarLife 歌词插件时：蓝牙看守在 CarLife 活跃时会让位（daemon 开轮询给 CarLife），断开只清蓝牙自己，不抢 CarLife。

## 6. 停用、卸载、回滚

```sh
# 1) 暂时不用：商店「插件」页点停用（停 bt_watcher.sh 和 bt_hud_lyric.py；HUD 注入本体保留）
# 停用后若 HUD 还有残留字：断电锁车等中控黑屏再上电，或先执行 cleanup_cache.sh
sh /data/local/hud/cleanup_cache.sh

# 2) 只卸载蓝牙插件：商店点卸载；插件目录删除后不影响 CarLife 歌词插件
rm -rf /data/idboss/plugins/hud-bt-lyric

# 3) 彻底回原厂（两个 HUD 歌词插件都停用后执行）：
CONFIRM=YES sh /data/idboss/plugins/hud-bt-lyric/uninstall.sh
# 或以前装过留下的 /data/local/hud/uninstall.sh
# 期望输出：RESTORED pid=... 和 STOCK_OK
```

- `uninstall.sh` 会清掉公共 HUD 核心、探针、daemon、两个看守；如果还要用 CarLife 歌词，之后需重新安装或重跑对应插件 `install.sh` + 启用。
- **不要删除 `/dev/shm/hud_rect.bin` 等正在映射的帧文件**（会导致探针挂住最后一句），用 `cleanup_cache.sh`/`uninstall.sh` 规范清理。

## 7. 避坑与红线

1. **禁止整机重启；禁止 `systemctl stop/restart vw-hmi`**：会触发整车重启。只允许插件在特定条件下受控重启 `arcreator.service` 单服务。
2. **必须驻车 P 挡安装/回滚**：安装/卸载会重启 `arcreator.service`，HUD 会闪，开车中不要做。
3. **必须已有 `/data/idboss/py311/bin/python3`**：没有就先跑 `install-py311.sh` 并确认 `PY3_OK`，否则蓝牙歌词不会启动。
4. **必须先装 HUD 注入本体再启用插件**：只装商店包没跑 `install.sh`，`idboss/run.sh` 会在日志提示「HUD 本体未安装」并退出，HUD 不会亮歌词。
5. **旧合并插件不能留**：旧 `hud-lyric-sync`、`hud_watcher.sh` 会和新看守抢 HUD，`run.sh` 会自动杀旧并删除，但装前仍应卸载旧插件。
6. **不要碰原厂 `vw-hmi`**：只停/启我方 `hud_daemon`、`bt_hud_lyric.py`、两个看守。
7. **不写歌词正文到日志，不落截图**：红绿灯抓屏已移除（`HUD_CAPTURE=0`）；调试文件只走 `/dev/shm`，用完立即清；`cleanup_cache.sh` 和 `uninstall.sh` 会清残留。
8. **不要手动改 `imu.txt`/`/vw/hmiroot.sh`**：安装脚本已备份原厂到 `/data/local/hud/imu.txt.orig`、`hmiroot.sh.orig`；回滚用 `uninstall.sh`。
9. **安装失败自动回滚**：看到 `INJECT_FAIL` 不要反复重装，先保留 `/tmp/ar_override.log` 和 `/data/local/hud/backup_*` 再查。
10. **保留 SSH 或 USB 键盘退路**：HUD 异常时先停插件，再断电重启中控。
11. **只投 AR-HUD，不投中控屏**：只写 screen1/layer4000；如果歌词跑到中控屏或倒立，说明装错旧包/旧插件，卸载重装本包并重启中控。