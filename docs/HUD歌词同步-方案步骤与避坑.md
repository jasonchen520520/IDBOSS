# ID.4 CROZZ AR-HUD 歌词同步：从零到上完整手册（2026-12-25 终态）

> 适用：一汽-大众 ID.4 CROZZ，ICAS3 Gen1，固件 **3001**，HMI **HCN1.1.153**，屏幕 **1560×700**，原厂 AR-HUD。其他车型/固件不要直接照搬参数。
> 已在实车跑通的部分：安卓手机 CarLife 播放歌曲 → 歌名/歌词行显示在 AR-HUD 远场层；CarLife 导航画面出现红绿灯 → 左侧圆形倒计时（抓屏识别，约 0.4 秒延迟）。CarPlay 未实车验证。
> 本手册不含私钥、VIN、车牌；所有操作必须**驻车、P 挡、拉电子手刹**。

---

## 0. 先给结论：齐不齐？

- **车上现在跑的这套：齐，正在运行。** 探针、daemon、看守 v5、亮度补丁本体、空白欢迎图、开机钩子全部在位，指纹见第 10 节。
- **原来的仓库一键包 0.1.5：不齐，直接拿去重装会出问题。** 缺 6 样：① 最关键的“保留欢迎亮度”补丁本体；② 空白欢迎图和它的开机重挂脚本；③ 开机 `boot-root.sh` 钩子；④ 终版参数（0.1.5 里是旧坐标 Y=450、灯 X=880/64）；⑤ 看守是旧版（不是 v5）；⑥ 卸载不清理开机钩子。
- **已补齐：** 仓库已改成 **hud-lyric-sync 0.1.9**，包含上述所有脚本、参数、空白图、“从本车原厂 AR_Creator 自动打 4 字节补丁”的脚本，以及 CarLife 播放中 AR 崩溃自愈；新包位置：`IDBOSS-repo/packages/hud-lyric-sync-0.1.9.tar.gz`。
- **仍要如实说明的缺口（不影响本次使用）：**
  1. 厂商 `AR_Creator` 原文件不随包分发，用本车原厂文件现场打 4 字节补丁生成（已实车验证能生成同一 MD5）。
  2. 红绿灯新版二进制（车上 9,945,909 字节）没打进 0.1.9，仓库红绿灯包仍是旧版 0.1.0；车上现有可直接用，重装需以车上现文件或 `lc_v2` 源码为准。
  3. ADB 不是本方案必需；当前车只对外开 22（SSH）和 4445（裸 shell），5555 ADB 没开。
  4. 车机重启后歌词恢复已查实：原厂 `AR_Creator` 开机约 9 秒会偶发 `std::stod` 异常退出，0.1.9 看守会在「CarLife 已连且正在播放」时受控重启 `arcreator.service` 单服务（已用停止 AR 模拟实测 2 秒拉起）；未连 CarLife/暂停时绝不重启。完整「重启→连 CarLife→放歌」实车闭环仍建议下次上车按第 9 节确认。断开清屏的空帧备份 `hud_rect_empty.bin` 同样待下次断开会话确认。
  5. CarPlay 未验证；只验证了安卓 CarLife。

---

## 1. 它是怎么工作的（一张图看懂）

```
手机 CarLife（放歌/导航）
        │
        ▼
车机 CarLife 本机服务（localhost:49533）
   playbackItems  → 当前歌名/歌词行
        │
        ▼
hud_daemon（Go 程序，本机 8100 端口）
   把文字/圆灯画成矩形 → 写 /dev/shm/hud_rect.bin
        │
        ▼
libar_probe.so（预加载进原厂 AR_Creator 的探针）
   原厂每刷新一帧，就顺手把这些矩形画到 AR-HUD 远场层
        │
        ▼
AR-HUD 上看到歌词 / 圆形红绿灯

红绿灯另有一路：
CarLife 导航画面 → light_capture 每 0.4 秒截中控屏识别 → POST /light → daemon

自动启停：
hud_watcher.sh v5 每 2 秒只读查 CarLife 会话
   连上 → 拉起 daemon/light_capture → POST /on
   播放中且 AR 服务 failed → 校验 FailureAction=none 后重启 arcreator.service 单服务
   断开两轮 → 写全透明空帧清屏 → 停后台 → 清缓存
```

关键点：
- 歌词不是手机另装 App 推的，是车机自己 CarLife 会话里的“当前播放项”，所以**只有一行歌名/标题，不是逐字滚动的 LRC 歌词**。
- 不保存歌词画面、不存歌词缓存；运行时只有共享内存帧 `/dev/shm/hud_rect.bin`。
- 探针锁死 **build55**（91,480 字节，md5 `558d66773f139090703d222d05bef4cb`），后续重编的 build56dbg/build62/build63 都有毛病，不要换。

---

## 2. 要准备什么

### 2.1 硬件

| 东西 | 要求 | 用途 |
|---|---|---|
| 车 | ID.4 CROZZ，3001 固件，原厂 AR-HUD | 目标车 |
| U 盘 | FAT32，≥8G，普通 U 盘 | 第一次进 root 装底座 |
| 有线 USB 键盘 | USB-A 口，不要无线接收器 | 第一次进控制台 |
| Type-C 转 USB-A 母口 | 车机只有 Type-C | 插键盘 |
| Windows 笔记本 | 自带 OpenSSH（ssh/scp） | 同网段 SSH 到车机、传文件 |
| 安卓手机 | 装好百度 CarLife 或手机自带 CarLife 互联，支持 USB/无线投屏 | 数据源 |
| 数据线 | 能传数据的 USB 线 | 手机连车机投屏 |

### 2.2 软件和安装包

| 东西 | 位置 | 作用 |
|---|---|---|
| IDBoss 底座 | 仓库 `IDBOSS-repo/packages/idboss-deploy-3001.tar.gz` 或文档里的 `IDBOSS-1.1.zip` | 提供 root 提权、SSH、持久化；**第一次必须** |
| SSH 私钥/公钥 | 笔记本 `%USERPROFILE%\.ssh\id4_ed25519` 和 `.pub` | 免密登录车机 |
| HUD 歌词一键包 | 仓库 `packages/hud-lyric-sync-0.1.9.tar.gz`（插件目录 `plugins/hud-lyric-sync/`） | 装歌词/看守/开机自启 |
| 红绿灯包 | 车上已有；仓库 `plugins/hud-traffic-light-hud`（旧版 0.1.0） | 可选，红绿灯倒计时 |
| 交叉编译环境（只在要重编时用） | 云电脑 `/opt/go/bin/go`（Go 1.23）、zig 或 aarch64 交叉 gcc、Python 3 | 编 daemon/探针；正常安装不需要 |
| 手机 CarLife | 安卓手机应用 | 放歌、导航 |

### 2.3 明确不需要的

- **不需要 ADB**（本方案不装安卓 App，不依赖 5555 通道）。
- 不需要解锁 Bootloader、不需要刷机、不需要改固件包。
- 不需要额外中控硬件；控制走 daemon 自带 8100 接口/网页。

---

## 3. 第一步：拿到 root + SSH（第一次做，现有车已做好）

> 现有车已经能 SSH 的话，直接跳到第 4 节；SSH 登不上再按本节做。

### 3.1 笔记本生成密钥

```powershell
ssh-keygen -t ed25519 -C "mycar" -f $env:USERPROFILE\.ssh\id4_ed25519 -N '""'
```

生成：
- `C:\Users\你的用户名\.ssh\id4_ed25519`：私钥，自己留着，不外发；
- `C:\Users\你的用户名\.ssh\id4_ed25519.pub`：公钥，拷到 U 盘根目录。

### 3.2 U 盘准备

U 盘根目录放 IDBoss 安装文件（文件名不能改），至少包含：

```
U盘/
  install
  addkey.sh
  rollback
  idboss.sh
  idboss
  compat.sh
  configd.py
  store.py
  fileman.py
  watchdog.sh
  id_ed25519.pub   ← 自己刚生成的公钥
```

### 3.3 车机进 root 控制台

1. 车机开机进主界面，挂 P 挡；
2. **先插 U 盘，再插键盘**（顺序反了偶发认不到盘）；
3. 按 `Ctrl+Alt+F1`（个别固件 `Alt+F3`）；
4. 屏幕黑是正常，不要拔键盘；
5. 用户名输 `root`，密码直接回车（出厂空密码）；
6. 敲 `id`，必须看到 `uid=0(root)`，看不到就停。

### 3.4 装底座、装公钥

```sh
ls /tmp/swdlusb          # 车机 U 盘挂这里，不是 /media
sh /tmp/swdlusb/install  # 约 1 分钟；屏幕/U盘生成“安装结果.txt”
```

验收（缺一项都别继续）：
- `sshd单元: active`
- `框架单元: active`
- `22端口: 1`
- `>>> 提权测试通过`

然后：

```sh
sh /tmp/swdlusb/addkey.sh    # 看到“共添加 1 条”
reboot                        # 这里是第一次装底座时的手动重启，之后日常维护禁止整机重启
```

拔 U 盘、键盘。

### 3.5 连车机热点、SSH 登录

- 笔记本连车机热点 `My VW xxxx`（不是手机热点/家里 WiFi）；
- 笔记本应是 `10.173.189.x`，车机固定 `10.173.189.1`；
- 登录：

```powershell
ssh -i $env:USERPROFILE\.ssh\id4_ed25519 -o StrictHostKeyChecking=no root@10.173.189.1
```

进去后 `id` 是 `uid=0(root)`、`idboss list` 有输出，底座就通了。
备用通道：SSH 不通时可用 `ncat 10.173.189.1 4445`（只认 `10.173.189.*` / `192.168.254.*` 网段裸 shell）。

> 云电脑/外网机器连不上车机是正常的：车机在车内局域网，只能同网段的笔记本跳板。
> 现有 JASON 笔记本连接命令：
> `ssh -i C:\Users\Administrator\.ssh\id4_ed25519 -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes root@10.173.189.1 "<命令>"`

### 3.6 ADB 说明（可选，和 HUD 无关）

- 本套 HUD 歌词/红绿灯 **完全不需要 ADB**。
- 当前车实测只监听 22（SSH）和 4445（裸 shell），**5555 没开**。
- 只有要装安卓 App（比如联网白名单管理器）时，才需要另按 `plugins/vw-http-3001-net-suite/README.md` 走 `hook.sh --adb` 打开 AGL↔Android 5555，再在电脑上 `adb connect 10.173.189.1:5555`。不要把 ADB 当成本方案的前置。

---

## 4. 第二步：上车前核对与备份

### 4.1 核对车型/系统

车机：设置 → 系统信息，确认：
- 软件版本 `3001`
- HMI `HCN1.1.153`
- 屏幕 `1560×700`

### 4.2 先备份这些原厂文件（只备份一次，丢了后面很难恢复）

在车机 SSH 里执行：

```sh
# 原厂 AR 启动脚本
cp -p /data/lge/ar_creator/imu/imu.txt /data/local/hud/imu.txt.orig
# 原厂 HMI 启动脚本
cp -p /vw/hmiroot.sh /data/local/hud/hmiroot.sh.orig
# 开机 root 钩子
cp -p /lge/app_rw/wlan/boot-root.sh /data/local/hud/boot-root.sh.bak_before_hud
# 原厂 AR_Creator（只读比对用，不动它）
md5sum /lge/app_ro/ar_creator/AR_Creator
# 原厂欢迎图
cp -p /lge/app_ro/ar_creator/data/static_welcome/static_welcome_vw.png /data/local/hud/static_welcome_vw.orig.png
```

原厂 `AR_Creator` 应为 14,477,856 字节，md5 `745b9ccb4a0628ab386300a3afa5bbcc`。
原厂 `imu.txt` 约 277 字节；如果车上已经装过 HUD，`imu.txt.orig` 可能已存在，不要覆盖旧备份。

### 4.3 安全红线（先记住）

- 任何改 AR 的操作前先 `sh -n 脚本` 查语法。
- **禁止整机 `reboot` / 断电重启**来“试一下”（除非用户自己下车锁车做完整验证）；维护只允许重启 `arcreator.service` 单服务。
- **禁止** `systemctl stop/restart vw-hmi`（本车会触发整车重启）。
- 改文件用 `cat 新文件 > 目标` 覆写，**不要 `rm` 后重建**（会丢 SMACK 标签，原厂程序可能无权限）。
- 驻车 P 挡再动手；车在行驶中不操作 SSH。

---

## 5. 第三步：安装 HUD 歌词主程序（0.1.9 一键包）

### 5.1 传到车机

方式一（scp 能用时）：

```sh
scp -i C:\Users\Administrator\.ssh\id4_ed25519 packages\hud-lyric-sync-0.1.9.tar.gz root@10.173.189.1:/tmp/
```

方式二（scp 被拒时的实际做法）：本地转 base64 用 SSH 传，或从云电脑取下载链接在车机 `wget`（车机在同网段时才通）。实际维护中常用：
`[Convert]::ToBase64String([IO.File]::ReadAllBytes("本地文件")) | ssh ... "base64 -d > /tmp/xxx.tar.gz"`（busybox 可能报 invalid input，但文件 md5 对就行）。

### 5.2 解压安装

```sh
mkdir -p /tmp/hud-lyric-sync
tar -xzf /tmp/hud-lyric-sync-0.1.9.tar.gz -C /tmp/hud-lyric-sync --strip-components=1
CONFIRM=YES sh /tmp/hud-lyric-sync/install.sh
```

看到 **`INJECT_OK daemon_pid=...`** 即成功。失败会输出 `INJECT_FAIL` 并自动回滚原厂 AR、imu、hmiroot、开机钩子，不会让车停在启动循环里；此时保留 `/tmp/ar_override.log` 和 `/data/local/hud/backup_<时间>/` 再排查。

### 5.3 0.1.9 脚本实际做的事（核对用）

1. 停旧 HUD 后台；旧文件备份到 `/data/local/hud/backup_<时间>/`；
2. 铺 `hud_daemon`（sha256 `5b408569…06b7b`）、`start_hud.sh`（终值 Y=440、灯 560/655/46）、`stop_hud.sh`、`cleanup_cache.sh`、`hud_watcher.sh`（v5）、`hud_doctor.sh`、`boot_hud.sh`、`patch_ar_creator.py`、`blank_welcome_1225x490.png`；
3. 备份原厂 `imu.txt`、`/vw/hmiroot.sh`（只首次）；
4. 把 build55 探针铺到 `/data/lge/ar_creator/imu/libar_probe.so`；
5. **生成补丁本体**：包目录若自带 `AR_Creator_realcar_keep_welcome_brightness` 就复制；否则用 `patch_ar_creator.py` 对 `/lge/app_ro/ar_creator/AR_Creator` 在偏移 `0xE01C8` 把 4 字节 `54 D4 0D 94` 改成 `1F 20 03 D5`（BL→NOP，即保留欢迎画面亮度），校验 md5 必须为 `9855e70fcbc2a71a8e8864bfa9ac5803`；
6. 用 `cat >` 覆写 `imu.txt`：预加载 `libar_probe.so`、`HUD_MODE=overlay`、`HUD_SLEEP_PUMP=1`，最后 `exec /data/local/hud/AR_Creator_realcar_keep_welcome_brightness "$SET_MODE"`；
7. 写 `/vw/ar_start_wait.sh`、`/vw/arcreator_override.conf`（`FailureAction=none`、清空 `ExecStartPre`、`ExecStart=/vw/ar_start_wait.sh`）、`/vw/arcreator_install_override.sh`，并复制到 `/run/systemd/system/arcreator.service.d/override.conf`；
8. 往 `/vw/hmiroot.sh` 头部幂等插入 3 行：重装 override、启动 `start_hud.sh`、启动 `hud_watcher.sh`；
9. 把空白欢迎图 `mount --bind` 到 `/lge/app_ro/ar_creator/data/static_welcome/static_welcome_vw.png`；往 `/lge/app_rw/wlan/boot-root.sh` 末尾 `exit 0` 前幂等插入 `IDBOSS-HUD` 钩子，开机跑 `boot_hud.sh`；
10. 只重启 `arcreator.service`，最多等 25 秒确认 `libar_probe.so` 出现在 AR 进程 `/proc/<pid>/maps`，然后拉起 `hud_daemon` 和 `hud_watcher`，输出 `INJECT_OK`。

### 5.4 为什么亮度和画面要对这两处动手

- **亮度低**：原厂 `AR_Creator` 在欢迎画面结束后会主动把远场亮度压暗。把压暗那一条调用（`0xE01C8` 的 BL 跳转）改成空操作 NOP（`1F 20 03 D5`），欢迎画面结束后亮度就保持住。只改这 4 个字节，文件长度不变（14,477,856 字节）。
- **原厂欢迎页有 ID 字/蓝框/两侧框**：把一张 1225×490 的全空白 PNG 用 `mount --bind` 盖到原厂 `static_welcome_vw.png` 上。bind 重启会掉，所以 `boot_hud.sh` 每次开机重新挂。

---

## 6. 第四步：红绿灯倒计时（可选，车上已装）

### 6.1 现状

- 车上已装：`/data/local/hud/light_capture`（9,945,909 字节，sha256 `e05127df57bde8ddd2ab05963d1de7525ede2fc9c206623ca019fb07e7486f53`）以及 `start_light_capture.sh` / `stop_light_capture.sh`；
- `start_hud.sh` 结束会自动调用 `start_light_capture.sh`；
- 圆形徽标位置由 `HUD_LIGHT_X=560`、`HUD_LIGHT_Y=655`、`HUD_LIGHT_SIZE=46` 决定；有灯时 daemon 自动把歌词起点从 X=560 改到 634，给左侧圆灯让位；
- 工作方式：每 0.4 秒截中控屏 → 识别红/绿/黄圆灯和白色倒计时数字 → `POST /light {"color":"green","sec":18}` → daemon 本地每秒递减，1.5 秒识别不到灯就清灯，4 秒无刷新过期；临时截图解码后立即删除。

### 6.2 仅这里要注意

- 只有 **CarLife 导航界面确实显示红绿灯** 时才有数据；普通地图页、后台导航、倒车影像、弹窗遮挡时识别不到是正常的。
- 不是 CAN 级同步，延迟约 0.4 秒；驾驶以肉眼和实际信号为准。
- 仓库 `hud-traffic-light-hud` 还是旧版 0.1.0（7,274,648 字节，sha `08be34d3…`），**不要拿旧包覆盖车上新版**；要重装红绿灯，以车上现有 `/data/local/hud/light_capture` 备份或 `HUD_RESEARCH_20261223/lc_v2` 源码编译为准。
- 自测命令（驻车）：
  ```sh
  /data/local/hud/stop_light_capture.sh
  /data/local/hud/start_light_capture.sh
  # 或直接给 daemon 发假灯测试显示
  curl -s -X POST http://127.0.0.1:8100/light -H 'Content-Type: application/json' -d '{"color":"green","sec":18}'
  curl -s -X POST http://127.0.0.1:8100/light/off
  ```

---

## 7. 第五步：参数终值（别改回旧值）

| 参数 | 终值 | 位置 | 说明 |
|---|---|---|---|
| `HUD_BITMAP` | `0` | `start_hud.sh` | 走矩形通道，不要改回位图大帧 |
| `HUD_FRAME` | `/dev/shm/hud_rect.bin` | `start_hud.sh` | 共享帧通道，永不删除 |
| `HUD_LYRIC_MAIN_Y` | `440` | `start_hud.sh` | 用户实车确认“正常”；450 会被底部截成残条 |
| `HUD_LIGHT_X` | `560` | `start_hud.sh` | 圆灯横坐标 |
| `HUD_LIGHT_Y` | `655` | `start_hud.sh` | 圆灯纵坐标 |
| `HUD_LIGHT_SIZE` | `46` | `start_hud.sh` | 圆灯直径 |
| 歌词横向（无灯/有灯） | X=560 宽 1040 / X=634 宽 760 | `hud_daemon` 内置 | 不启用额外横向偏移 |
| 亮度 | 白天 255 / 夜间 128，可 `/level?level=` 覆盖 | daemon | `/state` 可见 effective |
| `HUD_SLEEP_PUMP` | `1` | `imu.txt` | 探针随原厂 swap 泵帧 |

改参数的正确步骤：改 `/data/local/hud/start_hud.sh` → 先 `pkill hud_daemon`（脚本开头有“已在跑就早退”），再 `/data/local/hud/start_hud.sh`；只改文件不重启进程不会生效。

---

## 8. 第六步：自动启停与“下车不留残留”

### 8.1 开机自启链路（双保险）

1. `/lge/app_rw/wlan/boot-root.sh`（开机 root 钩子）末尾有：
   ```sh
   # >>> IDBOSS-HUD >>>
   nohup /bin/sh /data/local/hud/boot_hud.sh >>/data/local/hud/boot_hud.log 2>&1 </dev/null &
   # <<< IDBOSS-HUD <<<
   ```
   `boot_hud.sh`：等 `/data` 挂好（最多 30 秒）→ 等欢迎图出现（最多 90 秒）→ 若没挂空白图就 `mount --bind` → 清一次旧缓存 → 没有看守就后台启动 `hud_watcher.sh`。
2. `/vw/hmiroot.sh` 开头有 HUD 启动行：重装 `arcreator` 的 override、执行 `start_hud.sh`（幂等，已有进程就退出）。

### 8.2 看守 v5（`hud_watcher.sh`，6,504 B，md5 `c875bd0e0b51d0d03679c5a98675477e`）

- 单实例锁：`/data/local/hud/hud_watcher.lock`（flock fd9；拉子进程前 `9>&-` 关锁 fd，防子进程继承锁）。
- 启动后先等 `GRACE=15` 秒；之后每 2 秒只读探测：
  - `http://[::1]:49533/smartphoneintegration/phoneInstances/` 的 `data` 非空，或
  - `.../smartphoneIntegrationSessions/` 的 `data` 非空，或
  - `http://127.0.0.1:49531/phoneconnectionmanager/services/` 出现 `connected`/`connecting`。
- 任一命中（手机 CarLife 连上）：
  - 没有 `hud_daemon` 就调用 `start_hud.sh` 拉起（单个进程最多重试 `MAXFAIL=5` 次，成功即清零）；
  - 没有 `light_capture` 就调用 `start_light_capture.sh`；
  - 之前没开投放就 `POST /on`，并记日志“会话已连 → 投放开启”。
- 播放中 AR 自愈（0.1.9 新增，解决重启后无歌词）：
  - 只有同时满足「CarLife 会话在 + `smartphoneIntegrationSessions` 里 `playbackState":"playing"`」才进入 AR 检查；未播放/暂停/断开直接跳过。
  - 检查 `systemctl is-active arcreator.service`；只有 `failed`/`inactive` 这类非运行状态才处理，`active/activating/deactivating/reloading` 不动。
  - 重启前必须核对 `systemctl show arcreator.service -p FailureAction --value` 为 `none`；不是 `none` 就记“安全拦截”并拒绝重启，防止触发原厂 `reboot-immediate`。
  - 满足条件才执行 `systemctl reset-failed arcreator.service` + `systemctl restart arcreator.service`（只动 AR 单服务）；20 秒冷却，连续播放最多 5 次，暂停或断开 CarLife 后次数清零。日志写“CarLife 播放中但 AR=… → 受控重启 arcreator.service #N”。
  - 实测：播放中 `systemctl stop arcreator.service` 模拟崩溃，看守 2 秒内拉起，随后 `HUD_RECT_LOAD`/`HUD_RECT_SWAP` 正常、歌词恢复同步。
- 没连（手机断开/没开 CarLife）：连续 `DISCONNECT_ROUNDS=2` 轮确认后：
  1. `POST /off` 写全透明空帧，把空帧保存到 `/data/local/hud/hud_rect_empty.bin`；
  2. 再用 `cat 空帧 > /dev/shm/hud_rect.bin` 回填一次（保证探针收到新序号、擦掉上一块画面）；
  3. 杀掉 `light_capture`、`hud_daemon`（先普通 kill，1 秒后还在才 kill -9）；
  4. 再回填空帧一次，清 `/dev/shm/hud_rect.bin.tmp`，执行 `cleanup_cache.sh`；记日志“会话断开 → 已清屏、停后台、清缓存”。
- 看守的边界（硬红线）：除「CarLife 播放中 + AR 非运行 + `FailureAction=none`」这一条受控路径外，只允许启停我方 `hud_daemon` / `light_capture`；没连 CarLife/没放歌时只做只读 HTTP 查询，**不拉起任何东西、不碰 AR、不碰其他系统服务**；**永不重启 `vw-hmi`、永不做整机重启**。
- 为什么不会无限重启：AR 单服务已被 override 成 `FailureAction=none`（且看守重启前再次校验），即使 AR 又崩也只停在 failed，不会触发整车重启；每次播放最多自动拉 5 次，20 秒冷却，不会死循环强拉。

### 8.3 关于“下车锁车自动清理”

- 实际触发点是 **CarLife 会话断开**：手机断开/退出 CarLife 后，看守 2 轮确认（约 4 秒）加上清屏/停进程/清缓存动作，通常十几秒内把歌词和灯清掉，并清理临时截图/大日志。
- 锁车熄火后车机下电，HUD 本身会灭；下次上电由 `boot_hud.sh` 先清一次旧缓存、重挂空白欢迎图、再启看守。
- **验证状态要说明**：这段逻辑已部署（核对时看守 v5 进程在跑，日志有“watcher v5 start / 会话已连 → 投放开启”）；播放中 AR 失效自愈已实测。断开会话清屏（生成 `hud_rect_empty.bin`）和完整整机重启→连 CarLife 放歌仍建议下次上车按第 9 节再确认一遍。

---

## 9. 第七步：验收清单（逐项过）

### 9.1 一键只读检查

```sh
sh /data/local/hud/hud_doctor.sh
```

要求没有 `FAIL`；常见 `WARN`：
- `hud_rect_empty.bin 不存在`：首次断开会话清屏后会自动生成，属正常；
- 帧 1.5 秒没变化：当时没在放歌/导航，属正常。

### 9.2 手动核对

```sh
pidof hud_daemon hud_watcher light_capture
md5sum /data/lge/ar_creator/imu/libar_probe.so        # 应为 558d66773f139090703d222d05bef4cb
md5sum /data/local/hud/AR_Creator_realcar_keep_welcome_brightness  # 应为 9855e70fcbc2a71a8e8864bfa9ac5803
grep libar_probe.so /proc/$(systemctl show -p MainPID --value arcreator.service)/maps
systemctl show arcreator.service -p FailureAction     # 必须 none
curl -s http://127.0.0.1:8100/state
```

### 9.3 功能验收（驻车）

1. **歌词显示**：手机连 CarLife 打开音乐播放，约 1–2 秒 HUD 远场出现当前歌名/歌词行，位置在 Y=440（不受底部车速/限速区遮挡）。
2. **切歌**：切歌后 1–2 秒内文字更新。
3. **断开清屏**：退出 CarLife 或断开手机，等约 15–20 秒，HUD 上歌词/圆灯全部消失，不留最后一句；再回来看 `pidof hud_daemon` 应为空、`hud_rect_empty.bin` 应已生成。
4. **急停**：`touch /dev/shm/hud_off` 立刻不画（回到原厂画面）；`rm -f /dev/shm/hud_off` 恢复。
5. **红绿灯**：CarLife 导航出现红绿灯时 HUD 左侧出现对应颜色圆环+倒计时，约 0.4 秒延迟；退出导航后 1.5–4 秒内消失。
6. **整机重启/锁车再上电验证（待做）**：手动熄火下电锁车，等车机彻底黑屏，再上电；检查：
   - `pidof hud_watcher` 有进程；
   - `/proc/mounts` 里 `static_welcome_vw.png` 有 bind 挂载；
   - 播放 CarLife 歌曲歌词正常；
   - `cat /data/local/hud/boot_hud.log` 有 `welcome blank bind ok` 和 `hud_watcher launched from boot`。

---

## 10. 文件清单与指纹（车上当前终态）

### 10.1 车上运行文件

| 路径 | 大小 / 指纹 | 作用 |
|---|---|---|
| `/data/local/hud/AR_Creator_realcar_keep_welcome_brightness` | 14,477,856 B，md5 `9855e70fcbc2a71a8e8864bfa9ac5803` | 保留欢迎亮度的补丁本体 |
| `/lge/app_ro/ar_creator/AR_Creator` | 14,477,856 B，md5 `745b9ccb4a0628ab386300a3afa5bbcc` | 原厂本体（不要改） |
| `/data/lge/ar_creator/imu/libar_probe.so` | 91,480 B，md5 `558d66773f139090703d222d05bef4cb` | 探针 build55（稳定锁定） |
| `/data/lge/ar_creator/imu/imu.txt` | 323 B | 预加载探针 + exec 补丁本体 |
| `/data/local/hud/hud/hud_daemon` | 7,536,792 B，sha256 `5b408569…06b7b`，md5 `984ba1e48d074dac7c19c5999244b2e5` | Go 歌词/圆灯后台（v81） |
| `/data/local/hud/light_capture` | 9,945,909 B，sha256 `e05127df57bde8ddd2ab05963d1de7525ede2fc9c206623ca019fb07e7486f53` | 抓屏识别红绿灯 |
| `/data/local/hud/hud_watcher.sh` | 6,504 B，md5 `c875bd0e0b51d0d03679c5a98675477e` | 看守 v5（会话投放/清屏 + 播放中 AR 自愈） |
| `/data/local/hud/cleanup_cache.sh` | 791 B，md5 `ad3c9737927cf37f3c35414ac42411f3` | 清缓存 |
| `/data/local/hud/boot_hud.sh` | 1,137 B，md5 `12b89bdb0ddf76fa4e38945dabf1e4eb` | 开机挂空欢迎图+启看守 |
| `/data/local/hud/start_hud.sh` | 809 B，md5 `ad1700d311e0d8460060e09a7c71331f` | 启动 daemon |
| `/data/local/hud/blank_welcome_1225x490.png` | 3,442 B，md5 `759f6c33a44c9a73824e69a33118ea80` | 空白欢迎图 |
| `/data/local/hud/start_light_capture.sh` / `stop_light_capture.sh` | — | 启停抓屏 |
| `/data/local/hud/stop_hud.sh` / `restart_ar.sh` | — | 停后台 / 只重启 AR 单服务 |
| `/data/local/hud/hud_doctor.sh` | — | 只读自检 |
| `/data/local/hud/hud_pref.json` | `{"enabled":true,"level":255}` | 亮度/开关偏好 |
| `/data/local/hud/hud_rect_empty.bin` | 首次断开会话后生成 | 断连清屏回填用空帧 |
| `/dev/shm/hud_rect.bin` | 永不删除 | 共享帧（探针映射中） |

### 10.2 启动链文件

| 路径 | 内容/作用 |
|---|---|
| `/data/lge/ar_creator/imu/imu.txt` | `LD_PRELOAD=/data/lge/ar_creator/imu/libar_probe.so`、`HUD_MODE=overlay`、`HUD_SLEEP_PUMP=1`、读 variant_id、source config.env、`exec 补丁本体 "$SET_MODE"` |
| `/vw/ar_start_wait.sh` | 等 weston socket + MIBMain（最多 120 秒）→ sleep 10 → imu 含探针就 exec imu，否则回落原厂 `ar_run.sh` |
| `/vw/arcreator_override.conf` | `FailureAction=none`、`ExecStartPre=`、`ExecStart=`、`ExecStart=/vw/ar_start_wait.sh` |
| `/vw/arcreator_install_override.sh` | 把 override 复制到 `/run/systemd/system/arcreator.service.d/` 并 daemon-reload |
| `/vw/hmiroot.sh` | 头部插入 3 行：装 override、启 `start_hud.sh`、启 `hud_watcher.sh` |
| `/lge/app_rw/wlan/boot-root.sh` | 末尾 `exit 0` 前插入 `IDBOSS-HUD` 块，开机跑 `boot_hud.sh` |

备份文件（车上 `/data/local/hud/`）：
`imu.txt.orig`、`imu.txt.bak_factory_1322`、`imu.txt.bak_factory_test`、`imu.txt.bak_before_red`、`hmiroot.sh.orig`、`boot-root.sh` 备份 `boot-root.sh.bak_before_hud`（如已生成）、旧版 `hud_watcher.sh.bak_v3_1225`、`cleanup_cache.sh.bak_v3_1225`、`start_hud.sh.bak_*`。

### 10.3 源码与云电脑材料

统一根目录：`/home/user/Doubao/chats/38458067998301698/IDBOSS-repo/`

| 文件 | 作用 |
|---|---|
| `plugins/hud-lyric-sync/src/hud_daemon.go`、`bitmap.go`、`textrect.go`、`go.mod`、`go.sum`、`NotoSC-Bold-Sub.ttf` | daemon Go 源码 + 内嵌字体 |
| `plugins/hud-lyric-sync/src/build.sh` | daemon 交叉编译脚本（Go 1.23，`GOOS=linux GOARCH=arm64 CGO_ENABLED=0`） |
| `plugins/hud-lyric-sync/src/ar_hud.c` | 重编版探针源码（build63 期，**不要拿去替换车上 build55**；稳定 build55 对应早期 `ref-id4-hud-lyrics/src/hud_inject.c` 894 行） |
| `plugins/hud-lyric-sync/libar_hud.so` | build55 探针二进制（md5 558d…） |
| `plugins/hud-lyric-sync/hud_daemon` | daemon 二进制（sha 5b408569…） |
| `plugins/hud-lyric-sync/patch_ar_creator.py` | 从本车原厂 AR 生成亮度补丁本体（4 字节，已实车验证可生成同 MD5） |
| `plugins/hud-lyric-sync/blank_welcome_1225x490.png` | 车上同款空白欢迎图（3442B，md5 759f…） |
| `plugins/hud-lyric-sync/boot_hud.sh` / `start_hud.sh` / `stop_hud.sh` / `cleanup_cache.sh` / `hud_watcher.sh` / `hud_doctor.sh` / `install.sh` / `uninstall.sh` / `ar_start_wait.sh` | 运行与安装脚本 |
| `packages/hud-lyric-sync-0.1.9.tar.gz` | 补齐后的一键包 |
| `plugins/hud-traffic-light-hud/` | 红绿灯插件旧版 0.1.0（含源码 src/main.go、ocr.go；车上新版源码见 `38458067998301698/HUD_RESEARCH_20261223/lc_v2/`） |
| `docs/HUD歌词同步-方案步骤与避坑.md` | 本手册仓库副本 |

### 10.4 附带装着的其他 IDBoss 插件（和歌词核心解耦）

| 插件 | 状态 | 和 HUD 的关系 |
|---|---|---|
| `carplay-carlife-fullscreen-v6` | 已装 | 投屏全屏，不是歌词必需；方便看中控 CarLife 画面/抓灯 |
| `hmi-reboot-guard-3001` | 已装 | 防无限重启保护，独立于 HUD；HUD 自己也把 `FailureAction` 改成 none |
| `carlife-autoconnect-v3001` | 已装 | 自动连接手机 CarLife，便利项，不是歌词必需 |
| `hud-lyric-sync` | 手动部署 | **核心**：歌词/圆灯/看守/自启 |
| `hud-traffic-light-hud` | 手动部署 | 可选：红绿灯抓屏识别 |

---

## 11. 避坑清单（都是这次实际踩过的）

1. **U 盘插拔顺序**：先插 U 盘再插键盘；键盘必须 Type-C 转接 + 有线；车机黑屏是控制台正常界面。
2. **U 盘路径**：是 `/tmp/swdlusb`，不是 `/media`。
3. **SSH 进不去**：先确认笔记本连的是车机热点、IP 是 `10.173.189.x`；再确认 `addkey.sh` 出过“共添加 1 条”。换外网/云电脑一定连不上；备选 4445 只认指定网段。
4. **当前车只开 22 和 4445**：5555 ADB 没开，别按有 ADB 的前提排障。
5. **禁止用 `systemctl restart vw-hmi`**：本车会触发整车重启；只允许 `systemctl restart arcreator.service` 单服务。
6. **`FailureAction=reboot-immediate` 是原厂雷**：不改 none，AR 一启动失败就整车反复重启。override 源文件 `/vw/arcreator_override.conf` 和 `/vw/hmiroot.sh` 里的复制行**不能丢**；`/run` 是内存盘，重启会清空。
7. **改文件保 SMACK**：`imu.txt`、`hmiroot.sh`、`boot-root.sh` 一律 `cat 新 > 旧` 覆写，不 `rm` 重建；先 `sh -n` 查语法。
8. **开机钩子里每行必须后台 `&`**：`boot-root.sh` 被上游 `wlanmgr.service` 拉起，失败可能触发整车重启；写错会重启循环，只能 USB 键盘救。
9. **探针别换**：build55（md5 `558d6677…`）是实车稳定版；build56dbg 在泵里加 `glReadPixels/glGetError` 会把画面弄哑（swap 返回成功但不上屏）；build62/63 上车十几秒 SEGV。重编探针可能加载失败/崩溃，别拿车上赌。
10. **不要开 `HUD_BITMAP=1`**：旧位图大帧吃内存带宽，现在统一矩形通道 `HUD_BITMAP=0`。
11. **不要删 `/dev/shm/hud_rect.bin`**：探针映射着它，删文件会挂住最后一句；清屏只能写空帧（`/off` 或 `cat hud_rect_empty.bin >`）。
12. **断开清屏顺序**：先 `/off` 写空帧 → 再停 daemon，顺序反了最后一帧会留在 HUD。
13. **看守锁 fd 不能被继承**：`hud_watcher.sh` 拉子进程前必须 `9>&-`，否则新看守抢不到锁直接退出；改脚本别删。
14. **空闲绝不能拉车机**：看守无会话/未播放时只读 HTTP，不要任何脚本去 restart AR、不要碰系统服务、不要循环拉起；只有 0.1.9 看守在「CarLife 播放中 + AR failed/inactive + FailureAction=none」时允许受控重启 `arcreator.service` 单服务（20 秒冷却、最多 5 次），且永不重启 `vw-hmi`/整机。
15. **看守的 `was_on` 与 start_hud 的 `/on`**：0.1.9 的 `start_hud.sh` 不再自动 `/on`，由看守会话连上后发；如果自己手动加回 `/on`，可能出现断开清屏后又被打开、残留最后一句。
16. **坐标不要回到旧值**：`HUD_LYRIC_MAIN_Y=450` 会被底部截成残条；实车终值是 `440`。红绿灯是 `X=560/Y=655/尺寸46`（不是旧包 880/64）。
17. **歌词不能塞近景车速表**：原厂近景是独立硬件层，没有注入入口；只能走 AR 远场层（约 10 米），硬挪会错位/重影。
18. **红绿灯不是 CAN**：靠截中控屏 OCR；普通地图页/后台导航/倒车影像/弹窗遮挡时识别不到是正常；有约 0.4 秒延迟；抓屏临时 PNG 用完即删。
19. **不要同时装多套 HUD 注入**：`hud-inject`、旧 `hud-lyric-bt/cp/cl` 会抢 `/dev/shm/hud_rect.bin`、`imu.txt`、8100 端口；只留一套。
20. **`/data` 只有约 1GB**：不要把截图、旧安装包堆 `/data`；测试文件放 `/tmp` 并当场删；`cleanup_cache.sh` 会清临时抓屏/大日志，不动帧文件和设置。
21. **“锁车自动清”靠断开+下电，不是门锁监听**：实际逻辑是 CarLife 会话断开触发清屏停后台；熄火下电 HUD 自然灭，下次开机 `boot_hud.sh` 清缓存+挂空欢迎图+启看守 v5（播放中按需自愈 AR）。完整重启→连 CarLife 放歌一轮仍建议下次按第 9 节确认。
22. **控制面接口**：daemon 自带 `http://127.0.0.1:8100/panel` 网页和 `/on` `/off` `/toggle` `/level` `/lyric` `/light` 接口；如果车上另有中控下拉开关/亮度条，它调用的是同一套 8100 接口，不属于 0.1.9 包安装内容，重装系统后需要单独恢复。

---

## 12. 日常控制与应急命令

```sh
# 状态
curl -s http://127.0.0.1:8100/state

# 手动开关投放
curl -s -X POST http://127.0.0.1:8100/on
curl -s -X POST http://127.0.0.1:8100/off

# 手动亮度（0~255）
curl -s -X POST 'http://127.0.0.1:8100/level?level=200'

# 紧急停止叠加（不改任何设置）
touch /dev/shm/hud_off
rm -f /dev/shm/hud_off

# 临时停 HUD 后台（先清屏再停）
/data/local/hud/stop_hud.sh

# 只重启 AR 单服务（不要整机 reboot）
/data/local/hud/restart_ar.sh

# 只读自检
sh /data/local/hud/hud_doctor.sh
```

完整恢复原厂：

```sh
sh /tmp/hud-lyric-sync/uninstall.sh    # 看到 STOCK_OK
```

手动兜底回滚 AR（不卸 HUD，仅恢复原厂 AR 启动）：

```sh
cat /data/local/hud/imu.txt.orig > /data/lge/ar_creator/imu/imu.txt
systemctl restart arcreator.service
```

---

## 13. 完整性核查表（本手册是否齐）

| 项 | 是否齐全 | 说明 |
|---|---|---|
| 车型/固件前置条件 | 齐 | 3001 / HCN1.1.153 / 1560×700 / 原厂 AR-HUD |
| 第一次 root 方法 | 齐 | U 盘+Type-C 有线键盘+Ctrl+Alt+F1+空密码 root+IDBoss install/addkey |
| SSH 方法/密钥/热点 IP | 齐 | 生成密钥、addkey、连 My VW、10.173.189.1、4445 兜底、Windows 跳板命令 |
| ADB | 说明清楚 | 非必需；当前车未开 5555；要 ADB 另走联网套件 hook.sh --adb |
| 安装流程 | 齐 | 0.1.9 install.sh 一键：铺文件、生成补丁本体、写 imu/override/hmiroot/boot-root、挂空白欢迎图、重启 AR、验收 |
| 亮度补丁 | 齐（脚本生成） | 4 字节 BL→NOP，实车验证生成 md5 9855e70f…；不随包分发厂商原文件 |
| 空白欢迎图/隐藏原厂欢迎 ID | 齐 | 3442B 空白图进包；安装时立即 bind + boot_hud 开机重挂 |
| 歌词主程序/字体/源码 | 齐 | daemon 二进制（sha 5b408569…）、Go 源码、字体、build.sh 在仓库 |
| 探针源码/稳定二进制 | 齐（锁定 build55） | 稳定二进制 md5 558d… 在仓库/包内；重编版源码也在但不要替换 |
| 红绿灯抓取 | 车上齐，仓库包旧 | 车上 9,945,909B sha e051… 已运行；仓库 0.1.0 旧包别覆盖；新版源码在 `HUD_RESEARCH_20261223/lc_v2` |
| 自动启停/锁车清残留 | 代码齐，部分实测 | watcher v5 + boot_hud + 双开机钩子已部署；播放中 AR 失效自愈已实测，断开清屏/完整重启后放歌下次上车确认 |
| 配置终值 | 齐 | Y=440、灯 560/655/46、HUD_BITMAP=0、亮度 255/128 |
| 避坑 | 齐 | 本手册第 11 节 22 条 |
| 回滚/卸载 | 齐 | stop_hud、touch hud_off、uninstall.sh（会清 boot-root 钩子、卸空白图）、手动回 imu.orig |
| 其他插件说明 | 齐 | 全屏/防重启守护/自动连接与歌词解耦，单独列出 |

**一句话：车上这套是齐的、能用的；仓库已升级到 0.1.9。重启后无歌词的根因（原厂 AR 偶发 stod 崩、旧看守不拉）已用“播放中受控自愈 AR 单服务”补上并实测；剩下断开清屏空帧和完整重启后放歌下次上车再确认。**

---

## 14. 版本变更（0.1.5 → 0.1.6 → 0.1.8 → 0.1.9）

- **0.1.9 重启后歌词恢复**：车机重启后进入 CarLife 放歌，现场查实 `arcreator.service` 开机约 9 秒因原厂 `std::stod` 异常退出（failed/MainPID=0），daemon 有词、看守发了 `/on`，但 AR 渲染进程没起来。看守 v5 新增受控自愈：仅在 CarLife 已连且 `playbackState=playing`、AR 为 failed/inactive、`FailureAction=none` 时重启 `arcreator.service` 单服务（20 秒冷却、最多 5 次；暂停/断开重置）；未播放绝不拉。实测播放中停止 AR 后 2 秒自动拉起并恢复叠加帧。
- **0.1.8 开机钩子修复**：旧 `boot-root.sh` 里禁用 CFS 的行 `: disabled_cfs ( ... ) &` 是语法错误，导致后面的 HUD 钩子永远执行不到（重启后空白欢迎图不重挂、看守不启动，原厂 ID/四框露出）。已改为合法空操作 `: disabled_cfs`；HUD 钩子改 `nohup ... </dev/null &`；`/vw/hmiroot.sh` 增加 `boot_hud.sh` 双保险；`install.sh` 同样处理。
- 安装包新增 `boot_hud.sh`、`blank_welcome_1225x490.png`、`patch_ar_creator.py`；
- `install.sh` 自动生成补丁本体并校验 md5、绑定空白欢迎图、写 `boot-root.sh` 的 `IDBOSS-HUD` 钩子；失败回滚会一起撤掉钩子；
- `uninstall.sh` 补上移除 `IDBOSS-HUD` 钩子、卸载空白欢迎图；
- `start_hud.sh` 改用实车终值（Y=440 / 灯 X=560 Y=655 尺寸46）并去掉自动 `/on`；
- 0.1.8 包内看守为 v4、清理脚本为终版；0.1.9 起看守升级为 v5（含播放中 AR 自愈）。