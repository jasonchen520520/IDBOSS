# HUD 歌词叠加层：排查复盘、已确认坑与未决项（2026-12-24）

> 适用：ID.4 CROZZ（ICAS3 Gen1，固件 3001）AR-HUD 歌词 + 圆灯叠加层。
> 本页是在两篇方案文档之后的一次实车排查复盘，**只补这一轮踩过的坑、定位过程和还没解决的问题**；原理、安装步骤、验收和回滚请看：
> - [IDBOSS HUD 歌词同步：方案、步骤、文件与避坑](HUD歌词同步-方案步骤与避坑.md)
> - [IDBOSS HUD 红绿灯倒计时：方案、步骤与避坑](HUD红绿灯倒计时-方案步骤与避坑.md)
>
> 状态分级（如实标注，不把推断写成已交付）：
> - ✅ **实车确认生效**：车上看到现象、改动已生效并经用户确认。
> - 🔶 **已定位根因或有推断，但未上车 / 未坐实 / 未根治**：下次上车还要继续。
> - ❌ **已判死**：封闭或物理光学限制，纯软件做不到，别重复踩。
>
> 本页不含车牌、VIN、私网 IP、私钥、个人本地路径等隐私信息，也不含厂商二进制。

---

## 1. 这一轮是怎么分层排查的（可复用顺序）

现象：手机连着 CarLife、正在放歌，但 HUD 看不到歌词。按从数据到画面的顺序逐层核对，哪一层断了就先修哪一层：

1. **连接准入**：先看守护是不是把“手机已连”判断对了。判连接不能靠进程名（见 2.5），要看手机集成会话端点返回的 `data` 数组非空。
2. **后台守护**：`hud_daemon` 是否存活、`/state` 里有没有当前主行歌词 `lyric.text` 和下一句 `next`、`src` 是不是轮询拿到的。
3. **共享帧**：`/dev/shm/hud_rect.bin` 矩形帧是否在持续刷新（序号 `seq` 递增、体积约十余 KB）。
4. **探针注入**：注入库是否在 AR 进程 maps 里，表面分辨率 `1120×780`，`RECT_LOAD / RECT_SWAP / CAPTURE` 日志是否打出。
5. **帧坐标**：解析帧里的矩形，确认 y、宽、灰度、透明度都在画面内，没有出界或被裁掉。

本轮排查时，第 1~5 层读到的数据、帧、探针都在正常产出；问题集中在下面 2.1、2.2、2.3 三处。

---

## 2. 本轮记录的问题与坑

### 2.1 🔶 AR_Creator 偶发 `stod` 崩溃，崩了不会自动拉起

- **现象**：`arcreator.service` 一度进入 failed，信号 ABRT，报 `std::invalid_argument`，`what()` 是 `stod`（字符串转数字失败）。宿主进程没起来，叠加层自然不显示。
- **核对**：把原厂 `AR_Creator` 和本机打过补丁的副本做二进制比对，两者等长，只有 4 字节差异（一处 BL 指令被 NOP 成 `0xD503201F`，即既往的欢迎页 / 亮度补丁）。
- **对照实验**：切回原厂本体后同样抛 `stod`，过一会又自行 active；切回补丁版，帧率表现相同。
- **结论**：`stod` 原厂版和补丁版都偶发，**和那 4 字节补丁无关**；触发更像启动时序 / 数据未就绪时的偶发解析失败。
- **现状**：服务 override 是 `FailureAction=none`、`Restart=no`，崩了**不会自动拉起**，要人工重启 AR。崩溃转储落在 `/var/lib/nav/coredump/`，尚未做栈分析定位是哪段字符串转数字失败。
- **状态**：🔶 原厂二进制 `stod` 触发点尚未定位，但 **0.1.9 已加受控自愈**：看守 v5 只在 CarLife 已连且 `playbackState=playing`、AR 为 `failed/inactive` 且 `FailureAction=none` 时重启 `arcreator.service` 单服务（20 秒冷却、最多 5 次）；未播放/断开绝不拉，不重启 `vw-hmi`/整机。播放中模拟停 AR 已实测 2 秒拉起并恢复叠加帧。

### 2.2 🔶 叠加层合成帧率极低，歌词时有时无

- **现象**：歌词偶尔能看到，多数时候不显示；原厂欢迎层和叠加帧交替闪。
- **探针日志读到的量**：
  - `HUD_PERF fps=0.03 frames=2 avg_paint_us≈4671`；
  - `HUD_ENTRY` 里原厂 swap / damage / khr 入口次数很少（原厂几乎没进 swap 路径）；
  - 调用计数日志里实际绘图层数几乎不涨。
- **探针有两条画法**（以当前 `ar_hud.c` 源码为准）：
  1. 原厂 `eglSwapBuffers` / damage / khr 入口路径：在真正 swap 前补画，并写调用 / 性能计数；
  2. `nanosleep` pump 路径：需要已捕获显示连接（`g_captured`）、拿到 pump 显示/表面/上下文，且当前线程等于渲染线程时，才 `make_current` 后绘制。
- **推断**：矩形帧在不断加载（`RECT_LOAD` 在涨），但实际绘图层数几乎不涨，疑似 pump 路径画到了一个没有绑定有效 GL 表面的上下文上，帧没被合成到可见画面。
- **状态**：🔶 根因尚未坐实，也没改。不要只凭日志 `RECT_LOAD` 在涨就判断画面一定画出来了，必须同时看实际绘图层数和实车 / 抓屏。
- **2026-12-24 复发现场补充**：AR 服务 active running、probe so 在 maps 有 7 段、`LD_PRELOAD/HUD_MODE=overlay/HUD_SLEEP_PUMP=1` 环境变量齐全；daemon `/state` 有歌词文本、`/dev/shm/hud_rect.bin` 满帧（HUDR/seq26/count381/7632B）、无 `hud_off/hud_hold` 遮挡；CarLife sessions 非空、playbackState=playing。但 AR 进程约 7 分钟 CPU 仅约 0.3s、几乎静止；探针应写的启动/调用日志（现行源码写 `/tmp/hud_ar.log`，旧版可能写 `/tmp/hud_trace.log`、`/tmp/hud_perf.log`、`/dev/shm/hud_calls.log`）全部不存在，被拦截的 EGL swap 路径一次都没进。
  - **已排除**：probe so 架构为 aarch64（ELF machine 0xB7）、`install` 构造函数在代码段、`.init_array` 的 RELATIVE 重定位正确指向 `install(0x118b0)`、导出 `eglSwapBuffers/eglMakeCurrent/eglQuerySurface/nanosleep` 等符号、文件路径与执行权限正确、本体依赖清单无独立 `libEGL/libGLES`（图形调用走 `libmali.so.0.18.0`，进程 maps 已加载该库）。
  - **未坐实（不要当定论）**：本体 14.47MB 二进制目前只拉到排查用的 Windows 本地，尚未中转到云电脑做 readelf/objdump；车上又没有 readelf/objdump/strace。现有证据只来自进程 maps 与 strings：本体未独立加载 `libEGL.so`/`libGLESv2.so`，图形实现直连 `libmali.so.0.18.0`。这些 EGL/GLES 符号到底是 PLT 动态导入（LD_PRELOAD 可覆盖）还是已被静态链进本体 / 经内部函数指针绕过，**尚未解析，"静态链死"既没证实也没排除**。必须先把本体 ELF 拉回云电脑 `.dynsym`/PLT 解析坐实，再判断探针能不能接。
  - **未坐实**：constructor 为什么没留下启动日志。剩余可能——① constructor 被执行了，但 `open("/tmp/...")` 被 SMACK/SELinux 拦掉（`fd<0` 静默返回）；② LD_PRELOAD 虽把 so 映射进 AR 进程，但预加载/构造时机未生效，或 probe 挂到了非渲染进程。下一步优先：用 `LD_DEBUG=1` 临时起一次 AR 看预加载是否生效、确认 probe 是否被挂到实际渲染的本体进程；再核对 SMACK 标签是否拦 probe 写 `/tmp`。重启 AR、重启 daemon 均无效；vm 无 clang / aarch64 sysroot，当晚无法现场重编 probe so。
  - **勘误（降级）**：此前曾怀疑"EGL 符号被静态链进本体导致 LD_PRELOAD 拦不住"，也一度写成"已被 dynsym 解析推翻、符号全为动态导入"；这两个方向都**缺本体二进制 readelf 实证**，暂不保留任何一方结论，待本体 ELF 拉回分析后再定。
- **2026-12-24 早复测（现场仍未出歌词）**：
  - **数据链路正常**：daemon `/state` 回当前歌词（`lyric.text`）、`enabled=true`、`effective=255`、`src=poll`、`lights=[]`；`/dev/shm/hud_rect.bin` 持续刷新（seq 递增、count 数百）；daemon / light_capture / watcher 三个后台进程都存活；手机 CarLife 连着、在放歌。
  - **帧结构已复核**：Go 端与 C 端帧头顺序一致（`magic[4]` + `seq` + `count`，小端序）；`rect_entry` = `int32 x,y,w,h` + 4×`uint8`（20 字节）；矩形坐标都在 1120×780 画布内，排除“画到可见区外”。
  - **卡点坐实**：probe 构造函数确实执行过——journal 里有两行 `HUD_BUILD 55`（dprintf 走 stderr 进了 journal）；但 `eglMakeCurrent` / `eglSwapBuffers`（含 EXT/KHR damage）钩子一次都没被调用，探针所有日志文件（新 `/tmp/hud_ar.log`、`/tmp/hud_inject.log`，旧 `/tmp/hud_trace.log`、`/tmp/hud_perf.log`、`/dev/shm/hud_calls.log`）全部不存在；AR 主线程停在 `hrtimer_nanosleep`，CPU 几乎不动。（早期曾据"原厂车速/限速 HUD 正常"推断本体 EGL 渲染循环活着，该判据已废弃，见下条勘误。）
  - **车上跑的是 build55 旧 so**（`libar_hud.so` 91480B，`HUD_BUILD 55`，md5 `558d6677…`）；vm 源码已是 build59，两边不一致，旧版日志路径 / 行为不能直接按新源码推断。本地对该 so 做了 readelf/strings 核对：build55 写的日志是 `/dev/shm/hud_calls.log`、`/tmp/hud_perf.log`、`/tmp/hud_trace.log`（**没有** build59 的 `/tmp/hud_ar.log`、`/tmp/hud_inject.log`）；导出 hook 为 `eglSwapBuffers / eglSwapBuffersWithDamageEXT / eglSwapBuffersWithDamageKHR / eglGetProcAddress / eglMakeCurrent`。另有一个 18216B 早期版 `libar_probe.so`（只 hook `eglSwapBuffers`，写 `/dev/shm/ar_probe.log`），不是当前在用的版本，上车排查别挂错。
  - **当前环境阻塞**：排查中途上车机的 Windows 离线、另一台办公机 22 端口不通、云主机 SSH banner 交换超时，三个环境都连不上车机，现场未能继续。
  - **编译环境已补齐（2026-12-24 vm 本地）**：官方源 `apt update` 卡住，换成阿里云 Ubuntu jammy 源后可正常安装；已装 `gcc-aarch64-linux-gnu`（11.4.0，含 `libc6-dev-arm64-cross`）。build59 源码可交叉编译通过：`aarch64-linux-gnu-gcc -shared -fPIC -O2 -std=c11 -D_GNU_SOURCE -o libar_hud_build59.so ar_hud.c -ldl`，产物 ELF machine 0xB7（aarch64）。探针不依赖系统 EGL/GLES 头文件（符号全部自带 typedef + dlsym），编译时只需交叉 libc。**注意：根因尚未坐实，改探针前先按第 5 节上车验证，不要凭推断直接换 so。**
  - **版本错位（已核对本地）**：仓库装车包 `libar_hud.so` 与车上在用 so 是同一枚 build55（91480B，md5 `558d6677…`）；而源码 `ar_hud.c` 已经是 build59（`HUD_BUILD 59`），仓库里**没有** build59 的编译产物，两边不一致。旧 build55 的日志路径是 `/dev/shm/hud_calls.log`、`/tmp/hud_perf.log`、`/tmp/hud_trace.log`，别按 build59 源码里的新路径去车上找日志。
  - **源码画帧前提（build55，`ref-id4-hud-lyrics/src/hud_inject.c`，已逐行核对）**：① 探针导出的 hook 只有 `eglSwapBuffers` / `eglSwapBuffersWithDamageEXT` / `eglSwapBuffersWithDamageKHR` / `eglGetProcAddress` / `nanosleep`，**没有独立导出 `eglMakeCurrent` 钩子**；渲染上下文（dpy/surf/ctx/tid）是在 swap 钩子末尾的 `capture_render()` 里抓的。② 画帧主路径是本体渲染循环调用上面三个 swap 入口之一 → 进我们钩子 → `surface_ok()` → `paint_timed()`；pump 路径还要先 `g_captured=1`。③ `paint_body()` 第一关就是 `hud_off()`：`/dev/shm/hud_off` 或 `/tmp/hud_off` 任一存在就直接 return，什么都不画。推论（🔶）：只要本体不走这三个被覆盖的 swap 入口（经 `eglGetProcAddress` 取函数指针、或走 Mali 内部入口），钩子就一次不进，捕获和画帧都不会触发。
  - **12-23 16:11 现场（PID 30149，重启 AR 后）journal 实测**：`HUD_BUILD 55 pump=0 overlay=1`（constructor 跑了）→ `HUD_SURFACE ptr=0x5572787b20 1120x780`（至少有一次 swap 钩子进过）→ `HUD_OFF on shm=0 tmp=-1`（`/dev/shm/hud_off` 存在、`/tmp/hud_off` 不存在）。即那次是被残留的 `hud_off` 关闭开关挡住、paint 直接 return，不是钩子完全没接。注意这与本轮 PID 23115"日志全空、journal No entries"是两次不同现场，不能混为一个结论；下次上车先清 `hud_off`/`hud_hold` 残留再复测钩子是否进。
- **2026-12-25 上车实测（经 WIN 中转 SSH）**：
  - **直接原因坐实**：`arcreator.service` 12-24 22:52:07 被 SIGABRT(信号6) 杀掉，override `FailureAction=none`/`Restart=no`，崩后躺平；手动 `systemctl restart arcreator.service`（只重启 AR 单服务）拉起，PID 29762→812→1657。后台 watcher/daemon/light_capture 存活，daemon v82（sha `decdc754…7005`），`/state` 有歌词+绿灯，`hud_rect.bin` seq401/count393/7872B 持续刷新。
  - **探针预加载生效**：maps 含 libar_probe.so，environ 齐全，journal `HUD_BUILD 55 pump=0 overlay=1`，无 hud_off/hud_hold，未回落原厂链。
  - **ELF 已在车上用 python2 解析（`/tmp/elf_dump.py`，纯标准库），推翻"静态链死"悬案**：本体导入 egl/gl 共 91 个全部 shndx=0（未定义，PLT 动态导入，LD_PRELOAD 可覆盖），NEEDED 无独立 libEGL/libGLES（直连 libmali.so.0.18.0）；探针 NEEDED libpthread/libc/libdl，导入 22 个无 egl/gl，导出 eglGetProcAddress/eglSwapBuffers×3/damage EXT/KHR/nanosleep，**无独立 eglMakeCurrent 钩子**。本体导入表**不含 eglGetProcAddress**（EGL 函数直接 PLT 导入）。
  - **仍未进钩子**：本体走完 welcome start→ready（`ANT 1 0` 后 ready），但 CPU≈0、主线程 nanosleep、17 线程待命；整条 journal 无 `HUD_SURFACE/CAPTURE/ENTRY/RECT_SWAP`，探针 4 个日志文件全不存在。
  - **GOT 层已验证（12-25 补做，排除"覆盖没接上"）**：纯 python2 解析本体 `.rela.plt` JUMP_SLOT、读 `/proc/<pid>/mem` 槽位（加本体加载基址）。实测 PID1657：`eglSwapBuffers` 槽位 ptr `0x7f85420c94` 落在 `libar_probe.so` 范围（0x7f8540d000–0x7f85443000）内，**LD_PRELOAD 覆盖生效**；`eglMakeCurrent/CreateContext/GetDisplay/Initialize/Terminate` 槽位仍指 libmali（探针只 hook swap 系列，符合设计）。钩子没进 = **本体根本没调 eglSwapBuffers**，不是覆盖没挂上。
  - **CPU 实测**：2 秒采样 ticks delta=0；主线程 `hrtimer_nanosleep`，`rcvHandler0` 等 RSI/IPC socket，一个 `D down_timeout`；fd 含 dri/card0、mali0、wayland-0、vector_basic_ipc、RSIClient。链路连上了但本体不在渲染循环。
  - **勘误**：早复测"原厂车速/限速正常→本体渲染活"依据不足——近景车速/限速是独立硬件层，不经 AR_Creator；不能用近景显示反推远景本体在出帧。
  - **待目视**：远景 AR 层（车道线/导航箭头）显不显示；挂挡/给车速/开导航后本体 CPU 与 swap 钩子是否起帧。
  - **另发现**：纯黑欢迎图 bind 重启后丢失（`mount | grep static_welcome` 为空），欢迎层回原厂图。
  - 详见会话目录 `hud-diag/现场诊断记录-2026-12-25.md`。

### 2.2b 🔶 昨晚手动能出、今早自动起不出：两条启动链差别（待上车核对）

- **昨晚最后一次成功（用户确认“可以了 / 好了好了”）的动作顺序**：① `restore_patched.sh` 切回补丁本体并重启 AR；② `start_hud.sh` 拉起 daemon / 采集端后台；③ 上传纯黑欢迎图并 `mount --bind` 覆盖原厂欢迎图（藏 ID 字 / 蓝六边形 / 四角白框）；④ `restart_ar.sh` 重启 AR 重载黑图。这次成功是**人工手动逐段拉起**出来的一次性状态。
- **今早熄火再开机走的是自动链**：`/vw/hmiroot.sh` 钩子 → `/vw/ar_start_wait.sh`（等 weston socket 与 `MIBMain` 就绪，再 `sleep 10`）→ 脚本里先 `grep -q 'libar_probe.so' /data/lge/ar_creator/imu/imu.txt`，**匹配到才 `exec imu.txt`（带 LD_PRELOAD 探针）**；匹配不到就回落原厂 `ar_run.sh`（不带探针）。
- **✅ 已坐实并修复（12-25 现场诊断记录 §0.1，覆盖上面旧假设；此项不再列为待核对）**：自动链回落原厂的真正病根是 **systemd override 源文件丢失**——`/run/systemd/system/arcreator.service.d/` 为空、源配置 `/vw/arcreator_override.conf` 不存在（install_override.sh 的 cp 静默失败），服务回退 vendor 单元 `ar_run.sh`，探针没挂进去。已重建 `/vw/arcreator_override.conf` 与 `/vw/arcreator_install_override.sh`，`systemctl cat` 确认 ExecStart=ar_start_wait.sh、FailureAction=none、ExecStartPre 已清空，病根已修复闭环。旧"上车再核对 imu.txt so 名/grep 匹配/environ"仅作兜底复核保留，不再当主病根。
- **12-23 07:13 采集包实物佐证**：当时 AR 由 `/lge/app_ro/ar_creator/ar_run.sh` 拉起 `./AR_Creator`（PID 6245），进程命令行与环境里未见 `imu.txt` / `LD_PRELOAD` / 探针 so；即那次现场走的是原厂回落路径。注意这是 12-23 早上的快照，我们的补丁链路当晚才装，不能直接等同于今早状态，但和“回落原厂链就没探针”的假设方向一致。

### 2.3 🔶 守护 watcher 起不来：锁文件描述符被子进程继承（根因已定位，修复未上车）

- **现象**：守护进程 `watcher` 消失，红绿灯采集端连带退出，后台变成“没人盯着”的状态。
- **排查**：
  - `watcher` 脚本本身是 `while true`，正常不该退出；日志里也没有主动放弃（gave up）的记录。
  - 查守护锁文件时，占用锁的是更早留下来的旧后台进程，而不是新 watcher。
- **根因**：`watcher` 用文件描述符 9 持有 `flock` 排他锁；它 fork 出的后台守护、采集端子进程**继承了 fd9**。`watcher` 退出后，子进程仍占着这把锁；新 `watcher` 用 `flock -n 9` 抢不到锁，直接退出，连启动日志都不写。
- **修法（尚未上车）**：在拉起后台守护 / 采集端脚本里、`fork` 后台之前关闭继承下来的锁描述符（`9>&-`），让锁只归 `watcher` 持有。
- **状态**：🔶 根因已定位，脚本改动没上车；旧后台进程仍持锁时，新 watcher 也驻留不住。下次上车先把持锁的旧进程清掉 / 重启释放锁，再上修过的脚本。

### 2.4 ✅ 隐藏原厂欢迎页的 ID 字 / 蓝色六边形 / 四角白框

- **现象**：HUD 开机欢迎态中间有白色 “ID.” 字、下方蓝色六边形、四角白色 L 形框，需要藏掉。
- **核对**：这三类元素全部在静态欢迎图 `static_welcome_vw.png`（1225×490）里，不是动态车道线，改静态图即可。
- **坑**：车上原来备份的那张“空白欢迎图”是**纯白**，而 HUD 是黑底，直接套白图会反白，不能用。
- **做法**：生成一张纯黑 1225×490 PNG 覆盖欢迎图（原白图另存备份），`mount --bind` 到静态欢迎图路径，重启 AR 后生效。用户确认“ID 字、蓝框、两边框已隐藏，歌词正常”。
- **状态**：✅ 已上车、已确认。
- **待复验**：开机脚本每次重启后重新 `bind` 是否仍指向这张黑图；车机重启一次后欢迎页是否仍是黑底（见第 5 节）。

### 2.5 ✅ 判断“手机已连”不能靠进程名

- **坑**：用 `pidof carlife / mirrorlink / carplay` 之类判断连接不可靠——这些进程常驻，没连手机也在跑。
- **正确做法**：看手机集成会话 / 实例端点返回的 `data` 数组是否非空；非空才认为手机连着，守护才拉起叠加层；没连就不反复拉扯。
- **状态**：✅ 已作为准入判断依据。

### 2.6 ✅ 后台二进制架构被换错（x86_64 无法在车机执行）

- **坑**：守护二进制一度被换成 x86_64 版本，车上直接报 `cannot execute binary file`，起不来；车机是 aarch64。
- **做法**：恢复为 arm64 静态二进制。
- **状态**：✅ 已恢复。以后上传二进制前先确认架构，不要只看文件名。

---

## 3. ❌ 已判死：封闭 / 物理光学限制，别重复踩

以下都是这轮核对过、纯软件做不到的，接手时不要再试：

1. **HUD 远景歌词“拉近”、改 warp 表、写进近景层**：可注入的只有 AR 远场层（投影距离约 10 米，固定）；近景（车速表那一层，约 3 米）没有写入入口，投影距离由原厂光学标定决定，软件改不了。
2. **靠锁层 / 锁显示亮度**：`brightness_lock` / `layer_lock` / `displaycontrol` 这类亮度 POST 会导致中控屏和小屏持续闪烁，**禁止使用**；保亮度只能走二进制 NOP 补丁，不要去写显示控制接口。
3. **歌词提前半秒**：CarLife 会话不下发下一句时间戳，也不下发逐句时间轴，做不到提前半句 / 逐字对齐；源端只给当前标题时就只显示当前标题，这是数据源限制。
4. **中控自建触摸下拉面板、自定义车载语音、往原厂 MIB Java 里塞页面、实体按键塞控件**：原厂 HMI 封闭，没有可写入的触摸层 / 语音入口 / 页面挂载点。
5. **独立 Wayland 客户端直接覆盖 HUD 层**：早期试过，只能落到别的层或中控侧，拿不到 HUD 合成层，不稳定，不是可用方案。
6. **纯蓝牙出红绿灯倒计时：做不到。** 倒计时来自手机端高德 Link / CarLife 导航通道（`simplenavigation/drivingContexts|maneuvers`），蓝牙 A2DP/AVRCP 不传导航与红绿灯数据；没开导航投屏时 HUD 上就没有倒计时，这是数据源封闭，不是代码能补的。
7. **纯蓝牙出逐句歌词：协议层不直接给。** AVRCP 标准字段只有 title/artist/album/时长，没有歌词字段。手机音乐 App 开“车载蓝牙歌词”后，是把当前唱的一句**塞进 title 字段**、唱一句改一次发给车机 btapp；逐句时间轴蓝牙不传。能读的只是 btapp 内存里这份 title，且前提是手机 App 开了该开关；不开就只有静态歌名。既往写过扫 btapp 进程内存取 title 的早期脚本（`bt_lyric_hud_sync.py` / v5），未并进现在的 C 探针 + daemon 链路。

---

## 4. 上车工程环境坑（这轮新踩，补充到方案文档之外）

1. **后台进程必须完整 detach**：SSH 会话里用 `nohup` 起进程可能随会话回收；要 `setsid` 脱离会话、断开标准输入，进程才留得住。
2. **busybox sh 会拆引号和括号**：复杂命令、带引号 / 括号 / 命令替换的写法，在车机 shell 里容易被拆坏。做法：把命令写成 **LF 脚本**，base64 上车再解码执行，别在 SSH 命令行里拼复杂引号。
3. **脚本必须纯 LF**：CRLF 末行会让 busybox `sh` 语法报错、后续子进程起不来；上车前先 `sh -n` 校验。
4. **scp / sftp 不通**：文件传输子系统被拒（Connection closed），大文件走不了 scp；小文件和脚本走 base64 上传。
5. **`ss` / `netstat` 在 busybox 上会挂起**，不要用来探活；`timeout` 命令车机也不存在，别写进脚本。
6. **受 SMACK 标签保护的文件要覆写、不要删了重建**：用 `cat 新文件 > 目标路径` 保留原标签；`rm` 重建会掉标签，程序可能无权执行。
7. **临时探测脚本 / 抓屏用完就清**：调试用的 `diag*.sh`、临时 PNG、过大日志不要留在 `/data`；`/dev/shm` 是内存盘，正在用的 `/dev/shm/hud_rect.bin` 不要删。

---

## 5. 未闭环 / 下次上车要复验的清单

- [ ] **2.3 锁 fd 继承修复上车**：后台拉起前关闭继承的锁 fd（`9>&-`）；清掉旧持锁进程后确认 watcher 能常驻、采集端被正确拉起。
- [ ] **2.1 AR `stod` 崩溃**：分析 coredump 栈，定位是哪段字符串转数字；评估是否需要在 AR 退出后做受控自愈（不能触发整车重启）。
- [ ] **2.2 低帧率 / 时有时无**：确认 pump 路径的 GL 上下文 / 表面绑定是否有效，坐实帧没合成的根因后再改。
- [x] **2.2 ELF/PLT/GOT 已解析（12-25 车上实测）**：本体 91 个 EGL/GL 全部 PLT 动态导入、NEEDED 无 libEGL/libGLES；GOT 实测 `eglSwapBuffers` 槽位已覆盖到探针，其余 EGL 透传 libmali。覆盖生效，卡点是本体不调 swap。脚本归档 `hud-diag/scripts/`（elf_dump.py / got_check.py / diag_threads.sh）。
- [ ] **2.2 上车优先验证（不重编探针先做）**：① 带 `LD_DEBUG=1` 临时起一次 AR，确认 probe 挂到的是不是实际渲染本体进程（GOT 已证符号接到本体 PLT，此条降级为核对进程身份）；② 核对 SMACK/SELinux 是否拦探针写 `/tmp`；③ 看 AR 进程 `wchan`、子进程、wayland surface 数量，判断本体在等哪个事件；④ ~~查本体是否经 `eglGetProcAddress`/内部函数指针绕过 PLT~~（已排除：本体导入表无 eglGetProcAddress，EGL 直接 PLT 导入，GOT 实证覆盖生效）；⑤ ~~build55 so 导出符号核对~~（已完成）。
- [ ] **2.2b 自动链回落核对**：看车上 `imu.txt` 的 `LD_PRELOAD` 实际 so 名、`/vw/ar_start_wait.sh` 的 `grep libar_probe.so` 是否匹配到、AR 实际是 `exec imu.txt` 还是回落 `ar_run.sh`；抓 AR 进程命令行和 `/proc/<pid>/environ` 里有没有探针路径，对比昨晚手动起与今早自动起两条链的差别。
- [ ] **蓝牙歌词兜底（未上车核实）**：纯蓝牙连接时，先确认手机音乐 App 已开“车载蓝牙歌词”；再上车抓 btapp/media-mgr 进程名、内存里 title 字符串位置和对外可读接口（49533 playbackItems / 49253 媒体接口在纯蓝牙下返回什么），确认能稳定读到当前句后，再把蓝牙 title 作为 daemon 第二歌词数据源（CarLife 优先、蓝牙兜底）。倒计时蓝牙链路不接。
  - **12-23 采集包实物核对到的进程与端口**：蓝牙本体 `/lge/app_rw/bt/infi/btapp`（壳脚本 `/lge/app_rw/bt/btapp_boot.sh`）；媒体管理器 `/lge/app_ro/media/media-mgr`；另有 audiogateway、audiomgnt、waveplayer。49533 上跑 `simplenavigation` + `smartphoneintegration`，`playbackItems` 字段为 title/artist/album/cover/currentPlayPosition/duration/genre/id/name/uri（采集当时未连手机，title 为空）。**49252 全量 404**，媒体 sources/connections/globals 在 **49253**。
  - **兜底 producer 已在云电脑备好（未实车）**：`HUD_CODE/car/bt_lyric_push.py`（交付副本在会话目录 `hud-bt-lyric/`，含 README、只读采集脚本 `bt_diag.sh`）。两段数据源：先 HTTP 读 49533 playbackItems，拿不到再扫 btapp/media-mgr 内存；只取文本，POST 给现有 daemon `/lyric`，不自己画帧；`--probe` 只采一轮不推送。本地自测通过：HTTP 取词（对象/数组顶层都兼容）→POST 闭环正常、无蓝牙进程时不崩溃、占位/词作/空句过滤正常；py2/py3 兼容、纯标准库。上车仍需核实：纯蓝牙下 playbackItems 返回、内存记录格式（7 字节 rid+3 字符串/8 字节对齐）与偏移，确认后再交 watcher 常驻。
- [ ] **熄火锁车后链路是否干净退出、下次上车连 CarLife 自动拉起**：本轮没实车观察过一个完整“熄火—再上车”循环；需要看断开后后台是否退出、下次连上是否自动出歌词和圆灯。
- [ ] **2.4 黑欢迎图持久化**：车机重启后确认开机脚本重新 `bind` 仍指向黑图，欢迎页保持黑底、不回白图。
- [ ] **清理车上临时探测脚本**：排查用的 `diag*.sh` 等副本在交付前清掉，只留运行脚本和必要备份。
- [ ] **真实 CarLife 导航红绿灯抓取**：仍是实验性，需在真实路口按红绿灯文档 4.4 自测，识别准确率以实车为准。

## 6. 接手红线

- **车机不能崩、不能无限重启、不能随便重启**；任何改动先有回滚手段，再上车。
- **没用 CarLife 时守护不要反复拉起**；只有判断到手机已连才启动叠加层，避免在车机还没启动完或没投屏时空转拉扯。
- **没实车看到的，不说达到**；推断、未上车、未坐实的结论按 🔶 标注，不写成已交付。
- 反复重启 AR 只会让 HUD 黑一下，不解决数据问题；先按第 1 节分层定位，再动手。

---

## 7. 2026-12-25 凌晨 上车实测记录（build62/63 崩溃 → 回滚 build55 稳定）

### 7.1 本轮车上实测结论（有 journal/文件证据）
- **build61**：上车报 `relocation error: libar_probe.so: symbol dlsym version GLIBC_2.17 not defined in file libc.so.6`，加载失败回滚。根因：交叉 libc 2.35 把 libdl 并入 libc，`-ldl` 让公开 dlsym/dlopen 记到 libc.so.6；车机 2.28 是 libc/libdl 拆分库，dl* 在 libdl.so.2。
- **build62**：链独立 sysroot libdl 后加载成功，探针进 maps、EGL swap 钩子有 `HUD_RECT_LOAD/SWAP` 流约 18 秒，随后 AR 进程 `signal=SEGV (core-dump)`，探针被回滚成旧 build55。
- **build63**：源码回退 + 独立 libdl/libpthread、关 fortify/栈保护；readelf 终检 NEEDED=libdl/libpthread/libc、全 GLIBC_2.17、导出面与旧二进制一致。**上车仍在约 32 秒后 SEGV**（MainPID 27029，00:05:42 加载 → 00:06:14 dumped），无 backtrace，coredump 未落盘。
- **回滚后现状**：preload `/data/lge/ar_creator/imu/libar_probe.so` = build55 稳定二进制（91,480B，md5 `558d66773f139090703d222d05bef4cb`，sha256 `95510768…d8f9842`）；重启 AR 后 PID 28683 稳定 active，越过此前 18–32 秒崩溃窗口，daemon v81 / light_capture / watcher 常驻。

### 7.2 关键判断（已坐实 / 未坐实分开）
- 已坐实：稳定二进制 91k 的 NEEDED=libpthread/libc/libdl，全部符号 GLIBC_2.17，兼容车机 glibc 2.28；它在车上长期稳定运行。
- 已坐实：repo 里 `HUD_CODE/car/ar_hud.c`（md5 `f5c567de…`，38,903B）就是 91k 二进制对应的源码快照；交叉工具链重编产物（build60–63）在该车机上要么加载失败、要么 SEGV，**重编产物与稳定二进制的差异根因未在本环境坐实**（缺原工具链/无 coredump 栈）。
- **2026-12-25 静态复核纠正**：上条源码归属有误。91,480B 二进制 `strings` 自报 `HUD_BUILD 55`、`readelf dyn-syms` 无 `eglMakeCurrent` 导出（swap-only）；而 `ar_hud.c`（f5c567de，38,903B，960 行）是 BUILD59、源码含 eglMakeCurrent 函数体（MC 型），两者不是一套。91k 真正对应源码是 894 行 `ref-id4-hud-lyrics/src/hud_inject.c`（BUILD55，swap-only）。探针分两类（有无 eglMakeCurrent 导出钩子）详见 vm `38460906148550402/HUD探针静态分析突破-2026-12-25.md`。
- 未坐实：SEGV 究竟来自重编 codegen/ABI、还是残留源码改动；不再用重编产物上车，避免车机停崩溃态。

### 7.3 本轮包改动（0.1.5，vm `IDBOSS-repo/packages/hud-lyric-sync-0.1.5.tar.gz`）
- 探针锁定稳定 build55 二进制（`libar_hud.so` 91,480B，md5 `558d6677…`）；daemon 仍 v81（sha `decdc754…7005`）。
- `hud_doctor.sh`：探针期望值改回 91k；watcher 检测从 `pidof hud_watcher` 改为扫 `/proc/*/cmdline` 匹配 `hud_watcher.sh`（watcher 以 `/bin/sh` 起，pidof 取不到 comm）。
- `start_hud.sh`：拉起 daemon 后立即 POST `/on`，修 daemon 重启后内存 enabled 复位、watcher 因 `was_on=1` 不再重发 /on 的缺口。
- `stop_hud.sh` / `install.sh`：watcher 终止同样改 cmdline 扫描，避免漏杀 sh 包装进程。
- 包 sha256 `62525a4f14f66e2252b745ee8f8624f4351db34b3398995bb5fd8c8fcbfef368`。

### 7.4 上车待复验（热点机联网 SSH 后，按顺序）
1. 现状车机已跑 build55 稳定；先不重装包。手动 `curl -X POST http://127.0.0.1:8100/on`，看 `/state` 的 `enabled` 是否变 true、`/dev/shm/hud_rect.bin` 是否在刷新；连手机放歌后实车确认 HUD 最下可见带有歌词行、红绿灯胶囊。
2. 物理可见后，再装 0.1.5 持久化 watcher/start_hud 修复；装完跑 `hud_doctor.sh`，探针应为 91k PASS、watcher 检测 PASS、帧在刷新。
3. 若仍要重编探针：先拿到能复现 91k 二进制的原工具链/编译参数，重编后先在非渲染路径验证；禁止再把未验证重编产物直接上车。

### 7.5 另一话题 0.1.3 包核对（12-25 下午）
- 用户贴来的 0.1.3（sha `5bab7993…406ac95`）解包核对：探针 35,536B md5 `9aa660a4…` = build62 崩溃版，不是新的可用探针；daemon 与 0.1.5 同一版（md5 `d0f8c93f…`）。脚本差异仅为 0.1.5 已修的 watcher 识别 / /on 重发两处。结论：该包内没有可替代的稳定探针，稳定二进制仍是车上 91k build55。
- 连通性实测（12-25 下午）：vm 到 10.173.189.1:22 能握手但 kex 阶段被关（源 IP 不在白名单）；JASON 以太网 192.168.102.17、WLAN 192.168.105.146，ping/22 均不通；唯一跳板 WIN-20250630GHJ 离线。当前唯一卡点=没有到车机的 SSH 跳板。
