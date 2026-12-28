## 2026-12-28 — HUD 歌词拆成两个独立插件 0.1.0（IDBOSS HUD 蓝牙歌词 / IDBOSS HUD CarLife歌词）

- **拆分**：按用户要求把原合并版 `hud-lyric-sync` 拆成两个互相独立的商店插件，显示名都以 `IDBOSS` 开头，各自带完整 HUD 公共核心，可单独装、也可同时启用：
  - `hud-bt-lyric` —「IDBOSS HUD 蓝牙歌词」：只管手机蓝牙连接/蓝牙媒体播放，`bt_watcher.sh` 看守；运行 daemon 时 `HUD_DISABLE_PLAYBACK=1` 关闭 CarLife 轮询，不会抢 CarLife 歌词。
  - `hud-carlife-lyric` —「IDBOSS HUD CarLife歌词」：只管 CarLife 连接车机播放，`carlife_watcher.sh` 看守；`HUD_DISABLE_PLAYBACK=0` 开启 CarLife 轮询。
- **并存分工**：两个看守各自独立锁/日志，通过 `/proc/$pid/environ` 检测当前 daemon 模式，模式不同才重启我方 `hud_daemon`（`start_hud.sh` 加 flock 串行化防双拉）；一边断开时若另一边仍活跃则保留 daemon，两边都空闲才清屏停后台清缓存；`run.sh` 只同步/重启本插件的看守与脚本，不互删；清掉旧合并 `hud_watcher.sh`。
- **锁车恢复**：沿用 `boot_hud.sh` + HMI 钩子 + 看守 `TERM` 待命 + 播放/连接时自动拉起 daemon/脚本并 `/on`；`bt_watcher.sh` 负责 `bt_hud_lyric.py`，CarLife 看守负责轮询，断连清屏停后台清缓存。
- **红绿灯**：`HUD_CAPTURE=0`，不抓屏、不落截图、日志不写歌词正文。
- **验证状态**：蓝牙逐句同步（v6.2）与 CarLife 直读当前行（0.2.9）已实车验证；本次 0.1.0 拆分包装/共存分工/锁车后再上车整链路尚未单独实车验收。
- **商店**：`index.json` 移除合并版 `hud-lyric-sync` 条目，上架两条新条目（`listed` / `tested_not_verified`）；旧合并版包保留仓库历史，装过旧版的先在插件页停用并卸载旧插件再装新拆分插件。
- **包**：`packages/hud-bt-lyric-0.1.0.tar.gz`（sha256 `66f3872dfef33db402c9a8b449da3804048092834439cd72a7aa3d9511bb9a14`）、`packages/hud-carlife-lyric-0.1.0.tar.gz`（sha256 `53b67cea6393686d05e21cc0b44ac73d010f233386eec151f612394d4f1c74d9`）；完整源码包 `packages/IDBOSS-HUD蓝牙歌词-0.1.0.tar.gz`、`packages/IDBOSS-HUD-CarLife歌词-0.1.0.tar.gz`。

## 2026-12-28 — IDBOSS HUD 歌词同步 0.4.0（蓝牙歌词上 HUD / 移除红绿灯 / 卡句修复）

- **蓝牙歌词上 AR-HUD**：新增 `bt_hud_lyric.py` v6.2，从车机 `btapp` 匿名 rw 堆读取 AVRCP 媒体通知 TLV（当前歌词行、曲目 id），推送到 `hud_daemon /lyric`；10Hz 快扫 + 2Hz 全堆 16MB 回退，0.8 秒续期 TTL，日志只记 `new-line id=...`，不写歌词正文。
- **修蓝牙歌词卡在上一句**：蓝牙时间戳为 32 位微秒，约 71.6 分钟回绕，且堆里残留多首旧歌 TLV；v6.2 改为 wrap-safe delta 选最新块，2.5 秒无新句自动两步 resync，解决误选旧曲目（如卡在“碎银几两”）和回绕后不动。
- **红绿灯倒计时移除**：`start_hud.sh` 设置 `HUD_CAPTURE=0` 并删除 `HUD_LIGHT_*`；`hud_watcher.sh` v5.7 不再拉起 `light_capture`，只保留蓝牙/CarLife 歌词链；清理脚本清理旧抓屏与调试残留。
- **锁车/再上车**：看守在蓝牙连接或蓝牙媒体播放/CarLife 连接时自动拉起 `bt_hud_lyric.py` 与 `hud_daemon` 并 `/on`；断连清屏停后台清缓存；收到 TERM 不退出保持待命；播放中 AR 失效/无探针时受控重启 `arcreator.service` 单服务。
- **商店托管**：`run.sh` 同步 daemon、`bt_hud_lyric.py`、`hud_watcher.sh`、`start_hud.sh`、`cleanup_cache.sh`、`stop_hud.sh` 并重启看守。
- **验证状态**：蓝牙播放歌词逐句同步 2026-12-28 已实车验证（用户确认）；CarLife 歌词直读当前行 0.2.9 已实车验证；锁车后再上车整链路未完整实车验证。
- **包**：`packages/hud-lyric-sync-0.4.0.tar.gz`（商店包，sha256 `fba9df02963a5cef49f64719e168b96dbd84f52e91261f75d2ede4e79d4ac90a`）；`packages/IDBOSS-HUD歌词同步-0.4.0.tar.gz`（完整源码包）。

## 2026-12-28 — IDBOSS HUD 同步红绿灯倒计时 0.2.7（实车抓屏修复 / CarLife 歌词 LRC）

- **抓屏读图竞态**：实车 `LayerManagerControl dump screen` 立即返回 rc=0、约 200ms 后 weston 才写完 PNG；旧代码马上读文件必失败，红绿灯永远识别不到。改为等文件出现 `IEND` 完整结束标记后再解码。
- **导航门控**：CarLife 导航时车机 1337/49533 的导航标志仍为 false，导致完全不抓屏；改为 49533 会话含 `baiduCarlife` 即抓，导航探测 10s→3s，无灯自动放慢到 1.2s。
- **歌词补齐**：新增 QQ 音乐 LRC 搜索/解析，内存缓存最多 12 首不落盘；兼容 CarLife 把「歌名 — 歌手」放 artist、title 给当前歌词行的格式；播放进度停在 0 时用本机时钟外推；无歌词回退歌名。
- **实车验证**：2026-12-28 CarLife 导航实拍下抓屏连续输出 `green 11→4→11→1`；《我想大声告诉你》加载 41 行歌词，HUD 逐句切换正常。
- **包**：`packages/IDBOSS-HUD同步红绿灯倒计时-0.2.7.tar.gz`，内含 `hud_daemon` sha256 `f4f570212958f2d15e632161a5c139334ecbc4d46f64207535de88ff43285201`、`libar_hud.so` build66。

## 2026-12-27 — IDBOSS HUD 同步红绿灯倒计时 0.2.5（抓屏识别重写 / 位置暂定 Y=580 / 车机清理）

- **抓屏识灯**：重写红/绿徽标与数字识别（薄荷绿/青绿放宽、淡粉白/浅绿白数字放宽、填充率下限 0.38→0.20、新增纵向闭运算补扫描缝、加入七段数码管模板、支持 3 位读秒 99→999、徽标数字改用 `p.digit` 提高红/黄底可读性）。用 1560×700 实拍导航截图离线验证：红 `101`、绿 `43` 均正确识别、无误报；实车上路识别待明天验证。
- **位置**：`start_hud.sh` 按实车查看结果暂定 `HUD_LIGHT_X=700 / HUD_LIGHT_Y=580 / SIZE=70 / STRETCH=100`；Y=675 落在 HUD 盲区看不到，Y=580 在 0 km/h 右侧偏上可见（底部略被压），明天继续调。歌词主线与 build66 保持不动。
- **车机清理**：`cleanup_cache.sh` 自动清理旧调试脚本、备份副本、原型程序和独立抓屏残留，用完即清。
- **包**：`packages/IDBOSS-HUD同步红绿灯倒计时-0.2.5.tar.gz`，内含 `hud_daemon` sha256 `19018cab…5ad98c`、`libar_hud.so` build66 sha256 `acb15266…7b8dd`。

## 2026-12-26 — 插件显示名统一加 IDBOSS 前缀

- 今晚发布的 HUD 歌词同步/红绿灯等插件及包内 README、manifest 显示名统一改为 `IDBOSS HUD ...`；`hud-lyric-sync-0.1.9-idboss.tar.gz` 已重打包更新校验值。
- 规则固定：以后每发布一个插件，显示名必须以 `IDBOSS ` 开头。

## 2026-12-25 — HUD 歌词同步 0.1.10：歌词亮度跟随原车 HUD 亮度（车机屏直接调）

- **改动**：daemon 每 1.5 秒读原厂 `displaycontrol` 服务的 `hud` 显示对象亮度（0-100），映射到歌词亮度 0-255；新增 `POST /level?level=follow`（level=-2）和 `/state.hud_original`。用户在车机屏「车辆 → 内部 → 抬头显示 → 亮度」调原厂 HUD 亮度，歌词跟着变；原厂接口读不到时回退白天/夜间自动，不影响出词。
- **实车状态**：车机已换 0.1.10 daemon（sha256 `04a4b8c9…80334`），`/state` 为 `level=-2, effective=255, hud_original=100`，歌词正常；原厂亮度滑条联动待实车拨动确认。旧 0.1.9 二进制备份在 `/data/local/hud/hud/hud_daemon.bak_0.1.9`。
- **车机桌面图标**：找回原「控制台」图标来源——IDBOSS 的 `bench-console` 插件（1.0.3，运行时注入应用网格，重启即消失）。已在车机装回 `/data/idboss/plugins/bench-console` 并把 `autostart` 设为 `true`；`load.sh status` 为 `owned=true grid=true`，`idboss status` 显示运行/自启。包：`packages/bench-console-1.0.3.tar.gz`（原有，未改）。
- **包**：`packages/hud-lyric-sync-0.1.10.tar.gz`，SHA-256 `01e5afa1e99ab04962110dc802924ec8a9544f24c648dfbda220bd65aad434d2`（保留 0.1.9 及更早包）。

# 更新日志

## 2026-12-25 — IDBOSS 底座本车适配 + HUD 歌词 0.1.9 接入 IDBOSS + 亮度面板

- **装了什么**：IDBOSS 1.1 底座装到 `/data/idboss`（`idboss.sh`、`idboss`、`fileman.py` 8090、`store.py` 8091、`watchdog.sh`、`web/index.html`），`boot-root.sh` 追加 `IDBOSS-CORE` 钩子；HUD 歌词 0.1.9 以 `hud-lyric-sync` 插件登记（`idboss status` 显示运行）。
- **为什么带 py311**：车机自带 Python2.7 是裁剪版，缺 `json/shutil/cgi/socket/threading` 等，8090/8091 起不来；改为 `/data/idboss/py311/bin/python3`（3.11.18 standalone），manifest、`idboss.sh`、`idboss` 同步切过去。
- **已修适配坑**：BusyBox tar 不支持 `--strip-components`；`HTTPServer.server_bind` 调 `getfqdn` 卡 10 秒已绕过；插件市场首次远程拉取被 DNS 卡 13 秒已缩超时+300 秒冷却；`start-idboss.sh` 子串判断误判已改为直接拉起靠 flock 单实例；按精确 cmdline 杀进程避免误杀 ssh shell。
- **亮度**：`hud_daemon` 监听 `0.0.0.0:8100`，已验证 `http://<车机IP>:8100/panel` 可开关/滑条调亮度/回自动；电脑直连 `10.173.189.1:8090/8091/8100` 全部 200。车机原厂语音不能加自定义指令，中控触摸面板不可行；手机浏览器面板为推荐方案。
- **包**：`packages/idboss-deploy-3001.tar.gz` SHA-256 `34d347fd8065d8456a7ab55f95691a42cc493bfff554c92a7f958306467d7208`；`packages/hud-lyric-sync-0.1.9-idboss.tar.gz` SHA-256 `92f925ede3d022ce5f2710467bf746b1243d5a3ef7ace17aef98876f05fb2e8d`。文档：[docs/IDBOSS底座与HUD歌词插件接入-0.1.9.md](docs/IDBOSS底座与HUD歌词插件接入-0.1.9.md)。

## 2026-12-25 — IDBOSS HUD 歌词同步插件 0.1.9：重启后 CarLife 播放自动恢复歌词

- **现象**：车机重启后进入 CarLife 播放歌曲，歌词不显示；日志确认 `arcreator.service` 开机约 9 秒因原厂 `std::stod` 异常退出，状态 `failed`、`MainPID=0`。`hud_daemon` 正常出词、看守已发 `/on`，但 AR 渲染进程未启动，旧看守又明确不碰 AR，导致一直无歌词。
- **修复**：看守 v5 增加受控自愈——只在 CarLife 会话存在且 `playbackState=playing` 时检查 AR 状态；若 `arcreator.service` 为 `failed`/`inactive`、且 `FailureAction=none`，才重启该单服务。20 秒冷却、连续播放最多 5 次；暂停或断开 CarLife 重置。未连 CarLife/暂停时空闲循环仍只读探测，绝不重启 AR；不重启 `vw-hmi`、不做整机重启。
- **实测**：播放中 `systemctl stop arcreator.service` 模拟失效，看守 2 秒内拉起，日志记录“CarLife 播放中但 AR=inactive → 受控重启 arcreator.service #1”，随后 `HUD_RECT_LOAD/SWAP` 正常、歌词恢复同步；未播放/断开路径不进入重启逻辑。
- **包**：`packages/hud-lyric-sync-0.1.9.tar.gz`，SHA-256 `ef84fe5357a2d4c95731952abff8902a82d90b96f426b341c336035672af5f9b`（保留 0.1.7、0.1.8 历史包；0.1.9 仅更新看守脚本与服务端热替换，daemon/探针/亮度补丁/空白欢迎图指纹不变）。`hud_watcher.sh` 6,504 B，md5 `c875bd0e0b51d0d03679c5a98675477e`。

## 2026-12-25 — IDBOSS HUD 歌词同步插件 0.1.8：修复开机钩子不执行

- **现象**：车机重启后原厂 ID 字和四个角框露出；无歌词，AR 启动失败后 HUD 不显示；看守未开机自启。
- **根因**：`/lge/app_rw/wlan/boot-root.sh` 第 114 行禁用 CFS 写成了 `: disabled_cfs ( sleep 25; ... ) &`，是无效 shell 语法，脚本执行到此处报错退出，后面的 `IDBOSS-HUD` 钩子从不执行。
- **修复**：改为合法空操作 `: disabled_cfs`；HUD 钩子改 `nohup ... </dev/null &` 防父进程退出被杀；`/vw/hmiroot.sh` 增加 `boot_hud.sh` 双保险（重启/恢复都会重挂空白欢迎图和启看守）；`install.sh` 自动清掉该语法错误并写入双保险。已在车上即时修复并验证 `sh -n` 通过、空白图 bind 生效、AR 探针在线。
- **包**：`packages/hud-lyric-sync-0.1.8.tar.gz`，SHA-256 `6b540e262001442a0499d102f033f3a0f17cab3735e056ab7236aba26e120eac`。

## 2026-12-25 — hud-lyric-sync 0.1.7：修复歌词横向跳动

- **现象**：实车播放 songs 时，歌词先显示在左侧，过一会儿往右跳一截。
- **根因**：daemon 在 `len(state.Lights)>0` 时把歌词中心从 X=560 改为 X=634、宽度 1040→760；`light_capture` 每 2.2 秒扫中控屏，偶发把音乐页上的彩色圆形元素当成红绿灯 POST `/light`，4 秒 TTL 过期后恢复，于是歌词在 560/634 之间来回跳。
- **修复**：矩形渲染路径取消红绿灯联动，歌词固定 X=560、最大宽度 1040；红绿灯仍在 X=560/Y=655 独立显示，与 Y=440 歌词不重叠。daemon 重编为 sha256 `5b408569e00b…06b7b`（md5 `984ba1e48d074dac7c19c5999244b2e5`），已热替换到车上并 `--once` 自测通过。
- **包**：`packages/hud-lyric-sync-0.1.7.tar.gz`，SHA-256 `9f0fb390d4f99f0bf13e0a30542a85cd3e74c1c92a213e755e0264a05c1da5ad`。
- **待实车复验**：播放歌曲观察歌词是否始终固定左侧；红绿灯出现时不再带动歌词横移。

## 2026-12-25 — hud-lyric-sync 0.1.6：实车终态一键包 + 从零到上完整手册

- **版本**：`hud-lyric-sync 0.1.6`（ID.4 CROZZ 3001 / HMI HCN1.1.153 / 1560×700 / 原厂 AR-HUD 实车终态；替代不完整的 0.1.5）。
- **一键包**：`packages/hud-lyric-sync-0.1.6.tar.gz`，SHA-256 `9fbc3e01425b0d7902733e48f269d52c416bfedefe273fdf3e8b9b8263ad8e7e`；包含歌词 daemon（sha256 `decdc754…7005`）、探针 build55（md5 `558d6677…`）、看守 v4、`boot_hud.sh`、`cleanup_cache.sh`、空白欢迎图（md5 `759f6c33…`）、`patch_ar_creator.py`、安装/卸载脚本、Go/C 源码与字体。
- **补齐的缺口**：安装自动用本车原厂 `AR_Creator` 打 4 字节补丁生成保留欢迎亮度本体（md5 `9855e70f…`）；自动 bind 空白欢迎图并在 `boot-root.sh` 写入 `IDBOSS-HUD` 开机钩子；`uninstall.sh` 同步撤钩子、卸欢迎图；`start_hud.sh` 采用终值（歌词 Y=440、红绿灯 560/655/46）且不再自动 `/on`。
- **完整手册**：重写 `docs/HUD歌词同步-方案步骤与避坑.md`，从 root/U盘/SSH/ADB 说明、备份、安装、红绿灯、参数、自动启停、验收、文件指纹到大坑清单和完整性核查。
- **原创声明**：本套探针/daemon/脚本/文档为项目原创，仅用于个人车辆研究与备份。
- **待实车闭环**：断开清屏生成 `hud_rect_empty.bin`、整机重启后的自启全流程；CarPlay 未验证；红绿灯新版二进制未入包（车上现有可用）。

## 2026-12-25 — hud-lyric-sync 0.1.2：探针加固（build60，未上车）

- **路径③句柄级拦截**：探针补导出 `dlsym`/`dlopen`/`dlclose`/`dlerror`，本体若自己 `dlopen+dlsym` 取 swap 函数，也能把 swap/GetProcAddress/MakeCurrent 换回我方包装；内部取真函数走静态 `real_dlsym`，不绕回导出钩子自递归。
- **取真函数去自咬**：GLES/EGL 函数解析改 `RTLD_NEXT` + `dlvsym` 版本标签兜底（2.34/2.2.5/2.0/2.17），去掉 `RTLD_DEFAULT`（会先命中自己导出 hook 递归）；`dlopen` 用 `RTLD_NOLOAD` 兜底。
- **稳健性**：加线程重入 Guard（我方内部 GL/EGL 调用重入钩子直接走真函数）；`clear_box` 等 GL 入口补空判，真函数为 NULL 不调空指针；分层日志 `INIT / FIRST_SWAP / DLSYM_HOOK`，便于上车区分"没进进程 / 没被调 / 路径没拦到"。
- **构建**：aarch64 交叉编译通过；包内 `libar_hud.so` sha256 `c3e1939c…50a30`，`hud_daemon` sha256 `0b1ec411…e8890`；`sh -n` 全过、LF 换行。
- **未闭环（上车复验）**：探针是否真接上 AR 渲染路径、自动链是否回落原厂、SMACK/AT_SECURE 是否剥预加载、双进程是否挂错，仍须上车跑 `hud_doctor.sh` 看 maps/environ/线程/wchan；本包不改动既有成功态画法。

## 2026-12-24 — hud-lyric-sync 0.1.1：投放看守准入/清屏 + 一键复验脚本（修复未上车）

- **新增 `hud_watcher.sh` 投放看守**：连上手机会话才拉起后台，断开连续 2 轮确认后先写空帧再停后台，其他时间不强拉；准入只看会话端点 data 非空，不靠常驻进程名；锁 fd9 在 fork 子进程前关闭，修掉旧看守子进程继承锁、新看守抢不到锁的毛病。
- **新增 `hud_doctor.sh` 一键复验**：进程/探针 maps/FailureAction/二进制 sha256/帧刷新/急停残留/imu.txt/空帧备份/准入端点原始响应/黑图 bind/自动链回落/第二套注入残留，逐项 PASS/WARN/FAIL 汇总；探针检查枚举全部 AR_Creator 进程（不只 MainPID），逐 pid 打 maps/environ/线程数/wchan，便于区分双进程挂错与自动链回落。
- **修帧文件残留**：`start_hud.sh`/`stop_hud.sh`/`uninstall.sh` 不再删 `/dev/shm/hud_rect.bin`（探针仍映射旧内存，删了会挂住最后一句）；停后台前先 POST `/off` 写空帧；watchdog/灯端/daemon 统一纳入停止与卸载流程。
- **安装链**：`install.sh` 装看守并由 hmiroot 钩子开机拉起；注入失败回滚一并停看守。包内二进制仍为实车验证版（daemon v82 `decdc754…7005`、light `08be34d3…6b92`、探针 so `558d6677…`），未重编。
- **未闭环（上车复验）**：探针钩子是否真接上报送路径、车上 build55 与 vm 源码 build59 版本差异、熄火再上车完整循环、黑图 bind 持久化、真实路口灯色 OCR，均待实车确认，见 HUD 成功复现手册第 9 节。

## 2026-12-24 — 新增 HUD 叠加层排查复盘：已确认坑、已判死限制与未闭环项

- **新增复盘文档**：[`docs/HUD歌词叠加-排查复盘与未决项.md`](docs/HUD歌词叠加-排查复盘与未决项.md)，记录 12-24 实车排查的分层定位顺序、本轮问题与状态分级，不重复两篇方案文档的安装步骤。
- **如实标注未根治项**：AR_Creator 偶发 `stod` 崩溃且无自动拉起、叠加层合成帧率极低、守护 watcher 锁文件描述符被继承导致起不来（根因已定位、修复未上车），均标为 🔶 未闭环；未把推断写成已交付。
- **已判死清单**：远景拉近 / 改 warp / 写近景层、锁层锁亮度接口、歌词提前半秒、中控自建触摸面板 / 自定义语音 / 塞原厂页面，均为封闭或物理光学限制，纯软件做不到，避免重复踩。
- **已上车确认**：隐藏欢迎页 ID 字 / 蓝色六边形 / 四角白框（纯黑欢迎图 bind）；判断手机已连改用会话端点而非进程名；恢复被换错的 x86_64 守护二进制。
- **隐私与红线**：不含车牌 / VIN / 私网 IP / 私钥 / 个人路径；文档重申车机不能崩、不能无限重启、未连 CarLife 守护不空转、未实车验证不说达到。

## 2026-12-23 — 新增 HUD 歌词同步、HUD 红绿灯倒计时两份手动进阶教程与插件包

- **两份独立文档**：新增 [`docs/HUD歌词同步-方案步骤与避坑.md`](docs/HUD歌词同步-方案步骤与避坑.md) 和 [`docs/HUD红绿灯倒计时-方案步骤与避坑.md`](docs/HUD红绿灯倒计时-方案步骤与避坑.md)，分别写清原理、文件、实施步骤、验收、卸载与实车踩过的坑；不包含车牌/VIN/热点密码/私网 IP/个人路径，也不含厂商二进制。
- **两个手动进阶包**：新增 `plugins/hud-lyric-sync/` → [`packages/hud-lyric-sync-0.1.0.tar.gz`](packages/hud-lyric-sync-0.1.0.tar.gz)（`hud_daemon` v81 + `libar_hud.so` + 源码 + 安装/卸载/清理）；`plugins/hud-traffic-light-hud/` → [`packages/hud-traffic-light-hud-0.1.0.tar.gz`](packages/hud-traffic-light-hud-0.1.0.tar.gz)（`light_capture` 抓屏 OCR + 源码 + 启停/自测）。均未上架商店，不动 `index.json` 的 13 个上架名额。
- **防无限重启/防占满盘**：安装脚本备份 `imu.txt` 和 `hmiroot.sh`，写 `FailureAction=none`，注入失败自动回滚原厂 AR；`cleanup_cache.sh` 清临时抓屏和过大日志，红绿灯临时 PNG 解码后立即删除、不落盘歌词/截图。
- **验证状态如实**：歌词显示已实车验证；v81 圆形红绿灯徽标用粗体实心数字（解决七段数码管“1/8 断节”）实车可见；真实 CarLife 导航红绿灯抓取尚未实车验证（当时中控为普通地图，`light_capture --debug` 返回 `none`），文档已明确标注实验性并给自测步骤。
- **车友入口**：根 `README.md` 顶部新增「2026-12-23 新增：HUD 歌词同步 / HUD 红绿灯倒计时」专区，`packages/README.md` 与 `CHECKSUMS.txt` 已同步更新。

## 2026-12-22（四次）— HyperCar 视频同款方法补全车友下载：支持安卓手机清单 + 最新 0.1.0.714 APK

- **新增上游最新包**：下载并入库 `packages/hypercar/HyperCar-0.1.0.714-release.apk`，15,526,884 字节（14.81 MB），SHA-256 `a3bd9bedc30783b9fb43379e91a34590011420cb82f51820ab5a8385dc853a34`；`CHECKSUMS.txt` 已追加并通过校验。该版本接入高德车机版导航与车机定位，完善宝马仪表复用、切歌和入网恢复。
- **写清支持哪些安卓手机**：[`docs/hypercar/README.md`](docs/hypercar/README.md) 和 [`packages/hypercar/README.md`](packages/hypercar/README.md) 新增支持表——硬条件 Android 12+ / arm64-v8a + 车机支持无线 CarPlay；OPPO/一加/真我走 Car+，小米/Redmi 走 CarWith，vivo/iQOO、荣耀、三星及其他手机走系统 CarLife+（系统必须自带）；不支持 Android 11 及以下、32 位/x86、iPhone。
- **车友下载入口**：根 README「车友从这里开始」新增第 6 条，直链最新 APK + 手机清单 + 视频步骤；原 HyperCar 教程的安装步、版本镜像说明同步改为 0.1.0.714（共 8 个版本）。本车 3001 仍如实标注未实车验证。

## 2026-12-22（三次）— 按用户指令重新上架 1~11，商店共 13 个插件，并补齐逐步操作流程

- **上架 13 个**：原有 2 个 `status=verified`（V2.2 全屏、CarLife 全屏 0.1.2）+ 用户确认可上的 11 个（`auto-day-night`、`smartlight-agl`、`vw-id-carlife-white-border-fix`、`bench-console`、`carlife-autoconnect`、`steering-key-enhance`、`ok-trip-reset`、`nsport-studio`、`favw-tencent-mycar-fix`、`blackbox`、`gaode-location-fix`）改为 `status=listed`；其余 8 个（`recon`、6 个 HUD 插件、`vw-id-lamp-panel`）继续不上架。
- **验证状态不虚标**：`listed` 插件带 `verify` 字段（2 个 `tested_not_verified` 装过车未逐项验证 + 9 个 `unverified` 未实车验证）；`index.json` 的 `risk`、商店详情和 README 均如实保留固件限制与坑。
- **底座商店代码**：`market.py` 过滤改为放行 `verified` + `listed`（`listed_only`），`store.py` 安装接口同步放行，`web/index.html` 仓库/详情页展示「未实车验证 / 装过车未逐项验证」标记；`catalog/plugins.tsv` 更新为 13 个插件；重建 `packages/IDBOSS-1.1.zip`，大小 48378 字节，SHA-256 `c07f785d0fd6e2dbf84acf312ca21a85b00be4f495a93e84c8ff6575c97717f4`。
- **安装包归位与校验**：11 个包从 `packages/unverified/` 移回 `packages/`，`CHECKSUMS.txt` 同步更新，全部 26 项 `sha256sum -c` 通过；根 README、`packages/README.md`、`plugins/README.md`、`docs/插件清单.md`、`docs/插件能不能用总表.md`、`docs/车友安装指南.md`、`docs/已上架插件操作流程.md`、`车友安装说明.txt` 全部改成「13 个上架 / 8 个未上架」口径。
- **逐步操作流程**：11 个插件 README 去掉「未上架」横幅，改为「车友安装」块并新增「具体操作流程（照做）」编号步骤（准备→同步→在线安装→启用→验收→停用/卸载/回滚）；`docs/已上架插件操作流程.md` 新增第五节，逐个写明验证状态、限制/风险、操作步骤；`index.json` 的 `guide` 同步为这些步骤，商店详情可直接看。

## 2026-12-22（再补）— 商店只上架已实车验证的 2 个插件，补齐具体操作流程

- **收紧上架规则**：`index.json` 从 21 个砍到只保留 2 个 `status=verified` 插件（V2.2 全屏、CarLife 全屏 0.1.2）；其余 19 个全部下架，从清单和底座目录移除，包移到 `packages/unverified/` 只留验证档。
- **底座商店三层拦截**：重建 `packages/IDBOSS-1.1.zip`，`catalog/plugins.tsv` 只留 2 个插件；`market.py` 只接收 `status=verified`，`store.py` 安装接口拒绝非 verified，`web/index.html` 再过滤一遍；旧缓存里的 19 个也不会显示或安装。
- **上架插件写清具体操作流程**：新增 [`docs/已上架插件操作流程.md`](docs/已上架插件操作流程.md)，并重写 `plugins/carplay-carlife-fullscreen-v6/README.md`、`plugins/carlife-fullscreen/README.md`，按“准备→同步商店→安装→启用→核对→连接手机→验收→停用/卸载/回滚→常见问题”写成逐步可照做的流程。
- 19 个未上架插件 README 顶部全部加「🚫 未上架 IDBOSS 商店」横幅，原「在线安装」改为「上架状态：未上架」；根 README、安装指南、插件清单、packages/plugins README、总表同步改为“只上架 2 个”。

## 2026-12-22（补）— 新增「21 个插件能不能用总表」，每个插件顶部写清能不能用和坑

- 新增 [`docs/插件能不能用总表.md`](docs/插件能不能用总表.md)：按「确认能用 2 个 / 装过车未逐项验证 2 个 / 未实车验证 17 个」分开列，每个插件写清支持车型固件、装前需要什么、已知坑和安装包。
- 21 个插件 README 顶部的「车友安装」块全部新增 `能不能用 / 坑` 一行，不用翻到文末就能看到关键限制（例如 auto-day-night 在 3001 可能改了不生效、ok-trip-reset 碰 OK 就清零且不能恢复、steering-key-enhance 旧守护不卸会重复触发、HUD 插件不装注入底座不显示、hud-frame 会盖原厂车道线且不能画文字等）。
- 根 README、`docs/车友安装指南.md`、`docs/插件清单.md`、`packages/README.md`、`plugins/README.md` 补上总表入口，并把“只有 2 个确认能用，其余别当成品”写明。

## 2026-12-22 — 补齐车友从零安装：底座包 + HUD 注入底座 + 21 个插件安装说明

### 新增可下载的底座和依赖
- 新增 [`packages/IDBOSS-1.1.zip`](packages/IDBOSS-1.1.zip)（46 KB）：补齐 `watchdog.sh`，新增 `addkey.sh`（把自己的 SSH 公钥加进车机），含 `install`、`rollback`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`fileman.py`、`web/index.html`、`catalog/plugins.tsv`、安装说明和设计说明。
- 新增 [`packages/hud-inject-1.0.tar.gz`](packages/hud-inject-1.0.tar.gz)（16 KB）：HUD 注入底座（`hud_inject.so`、`install.sh`、`restore.sh`、启动模板和说明）；6 个 HUD 插件必须先装它，HUD 才会读 `/dev/shm/hud_rect.bin`。
- `packages/CHECKSUMS.txt` 补上以上两个包的 SHA-256；`packages/README.md` 新增「首次必装底座」和「HUD 注入底座」两节，并修正章节编号。

### 新增完整车友安装指南
- 新增 [`docs/车友安装指南.md`](docs/车友安装指南.md)：从确认车型/固件、准备 U 盘/键盘/SSH 密钥，到安装底座、配公钥、四项验收、三种插件安装方式、HUD 注入底座、逐插件依赖表、卸载回滚和常见问题，全部写在一页。
- 根 `README.md` 顶部新增「车友从这里开始（从零安装）」置顶入口；删掉“插件框架本体不在公开区”的矛盾表述，改为底座包公开下载。
- `plugins/README.md`、`docs/插件清单.md` 补上底座/HUD 注入底座前置入口。

### 21 个插件 README 全部补齐安装信息
- 每个插件 README 顶部统一新增「车友安装（下载 / 安装 / 验收 / 回滚）」：安装包下载链接、版本/大小/SHA-256、装前依赖、在线安装步骤、离线上传/SSH 安装步骤、验收点、回滚办法、完整指南链接。
- 修正 `blackbox` 仍写旧包名 `blackbox-1.0.zip`、`gaode-location-fix` 误写 `/data/plugins/...` 路径的问题；更新 `carplay-carlife-fullscreen-v6` 中“carlife-fullscreen 只有说明无包”的过期说法。
- 所有 21 个插件 README 的下载链接和 SHA-256 均已与实际包文件逐一核对一致。

> 提示：GitHub raw 有最长 5 分钟缓存，更新清单后可能短时间读到旧版；需要立即生效可按提交号地址读取。

## 2026-12-18 — 仓库插件补齐，IDBoss 商店直连仓库在线安装

### 商店与仓库接入
- IDBoss 商店默认市场地址改为本仓库：`https://raw.githubusercontent.com/jasonchen520520/IDBOSS/main`，不再依赖 BetterMEB 商店，也不用手动上传安装包。
- 市场清单 `index.json` 升级为市场 v3：21 个插件条目，带中文名、分类、版本、包下载地址、SHA-256、大小、说明、安装指引、风险提示、验证状态和主页链接。
- 修正 `file_url` 缺少 `packages/` 目录导致线上 404 的问题；`main` 分支清单已刷新并复核。
- 按实际情况标明验证状态：仅「CarPlay/CarLife 全屏 V6 2.2」「CarLife 全屏 0.1.2」标为已实车验证，其余 19 个标为未实车验证，不虚标。

### IDBoss 商店 2.1.0
- 新增联网市场同步：商店可直接拉取仓库清单，显示可安装和可更新的插件。
- 新增远程清单缓存（5 分钟）、失败退避（25 秒），网络异常不阻塞商店其他功能。
- 新增在线下载安装接口 `/api/market/install`：下载安装包、校验 SHA-256、检查入口文件后再安装；入口缺失的包拒绝安装。
- 新增强制同步接口 `POST /api/market`；`/api/state` 返回可安装列表、联网状态和错误提示，并合并远程插件信息。
- 商店页面新增统计行、插件详情抽屉、联网状态显示，仓库页支持「在线安装」「更新安装」，已装插件可点击查看详情。
- 插件目录 `catalog/plugins.tsv` 改为 21 个中文插件名；发布包 `IDBOSS-1.1.zip` 已包含 `market.py`、新版 `store.py`、新版页面和目录。

### 插件安装包补齐与修正
- 21 个插件全部补齐为真实可安装的 `.tar.gz` 包，并逐个校验 `manifest.json`、入口脚本和版本。
- 9 个自研插件改为 IDBoss 入口约定（`run.sh` 写入就绪标记并前台常驻）：`recon`、`hud3`、`hud-frame`、`hud-lyric`、`hud-lyric-bt`、`hud-lyric-cp`、`hud-lyric-cl`、`gaode-location-fix`、`blackbox`。
- 新增/重打 `carlife-fullscreen-0.1.2.tar.gz`、`favw-tencent-mycar-fix-0.1.0.tar.gz`、`carplay-carlife-fullscreen-v6-2.2.tar.gz`、`vw-id-carlife-white-border-fix-0.1.0.tar.gz`、`vw-id-lamp-panel-0.1.0.tar.gz`。
- `carplay-carlife-fullscreen-v6-2.2` 补 `manifest.json`/`run.sh`，修正 `watch.sh` 默认 jar 指向问题。
- `vw-id-carlife-white-border-fix-0.1.0` 增加开机自动注入，兼容 `assets/agent` 路径。
- `vw-id-lamp-panel-0.1.0` 交叉编译 arm64 程序，支持 `LAMP_PANEL_PORT`（默认 8095，避开 configd 8080），内置插件开关配置，运行包只放程序与入口文件。
- 4 个第三方插件显示名改为中文：「极智灯光联动」「方向盘按键增强」「电子声浪」「终端控制台」，并重新计算包校验值。
- `hud-lyric-cl` 升级为 0.2.0，删除旧版无法安装的 0.1.0 包，补齐 `hud_render.py`、`lyric_core.py`、`lrc/`、`tools/` 等源码。
- 同步更新各插件 README 中因重打包变化的 SHA-256。

### 文档
- 重写 `README.md` 插件总表、`packages/README.md`、`plugins/README.md`、`docs/插件清单.md`，统一改为中文插件名和在线安装流程。
- 更新投屏、CarPlay 全屏、CarLife 全屏、方向盘修复、灯光面板等插件说明。
- 新增本更新日志 `CHANGELOG.md`。

### 验证结果
- 本地逐个安装 21 个安装包：全部成功。
- 本地启动商店接口测试：`/api/state` 返回 21 个可安装插件，`/api/market` 同步成功，`/api/market/install` 逐个在线安装 21 个包全部成功。
- 使用 GitHub 真实地址在线下载安装 `blackbox` 成功；`main` 清单刷新后再次确认包地址与校验信息正确。

### 未打包说明
- `vw-id-vwhub`、`vw-id-dvr-panel` 缺少原厂 `hmi.jar`/`osgi.jar`，无法编译，仅保留源码，不提供假包。
- `vw-http-3001-net-suite` 属手动系统补丁，`carplay-fullscreen` 属旧版归档，`carlife-res`/`hud360`/`carlife-fullscreen-opt`/`traffic-countdown` 属脚本、探针或文档，均不在在线市场内。

> 提示：GitHub raw 有最长 5 分钟缓存，更新清单后可能短时间读到旧版；需要立即生效可按提交号地址读取。
