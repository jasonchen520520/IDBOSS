## 2027-01-01 底座 1.6.8 / 商店 2.3.1 / 底座更新 1.0.6：改用 jsDelivr 免费加速源 + GitHub/fastly 兜底，修复中文文件名下载

**问题**：Gitee 账号 `chen520538` 无登录密码，Gitee 要求完成 2FA 或绑定第三方才能创建公开仓库，无法建立可用 Gitee raw 公开源；旧清单默认 Gitee 地址会 404，插件下载会卡在「正在下载」。另外旧 `http_get` 未对中文文件名百分号编码，走 CDN 下载中文包会报错。

**解决了什么**：主源改为 `https://cdn.jsdelivr.net/gh/jasonchen520520/IDBOSS-ID4@main`（免费 CDN，加速 GitHub 公开仓库，无需账号/域名/额外空间）；GitHub raw 与 fastly jsDelivr 做备用源；`http_get` 对路径做百分号编码，修复中文包名下载；`_pin_ref` 对 jsDelivr `@main` 同样钉到最新提交/版本，避免 12 小时缓存拖住发版。老车机不用卸载重装，装一次「底座更新 1.0.6」后商店/插件恢复联网更新。

**本次更新了什么**：`base/market.py`（默认主源、备用源、中文路径编码、jsDelivr 引用钉住、旧 Gitee/GitHub 配置自动迁移）；`base/store.py`（商店 2.3.1、界面更新默认地址）；`base/index.html`（界面 2027-01-01.2、文案）；`plugins/selfupdate` 升 1.0.6 并重打 `packages/IDBOSS-ID4-底座更新-1.0.6.tar.gz`；新底座 `packages/IDBOSS-ID4-1.6.8.zip`（删除旧 1.6.6.zip）；`index.json` 9 个插件 homepage 改 GitHub、selfupdate 条目与 meta 更新；`CHECKSUMS.txt`、README、docs、selfupdate README、catalog/plugins.tsv 同步。

## 2027-01-01 底座 1.6.6 / 商店 2.3.0 / 底座更新 1.0.5：默认下载源迁到 Gitee raw，GitHub 兜底

**问题**
- 旧商店默认走 GitHub raw，国内车机网络常卡在「正在下载」；旧 `market.py` 不会跟 Gitee raw 的 302 跳转，直接把市场源换成 Gitee 会下载失败。
- 旧 `store.py` 的界面更新地址写死 GitHub raw；`index.json` 每个插件的 `file_url` 都是绝对 GitHub 地址，换源要改整份清单。

**解决了什么**
- 商店默认市场源改为 `https://gitee.com/jasonchen520520/IDBOSS-ID4/raw/main`，失败自动按备用源切 GitHub raw；`http_get` 支持 301/302/303/307/308 跳转（Gitee raw 会 302 到 `raw.giteeusercontent.com`），跨域名跳转不带 token；`_POOL_LOCK` 改 `RLock` 避免跳转递归重入死锁。
- 插件下载支持相对 `file_url`（`packages/...`），按主源/备用源依次拼地址下载，仍按 sha256 校验；界面更新也按同一顺序取 `/base/index.html`。
- 老车机不用卸载重装整个底座，装一次「底座更新 1.0.5」替换 `store.py` / `market.py` / `web/index.html` 后，就在 8091 商店里正常同步、下载、更新、安装全部插件。

**本次更新了什么**
- `base/market.py`（默认 Gitee 主源 + GitHub 兜底、跳转跟进、RLock、相对路径下载）、`base/store.py`（商店 2.3.0、`DEFAULT_UI_URL`/`_ui_candidates`）、`base/index.html`（界面版本 `2027-01-01.1`，文案改 Gitee 主源/GitHub 兜底）、`base/catalog/plugins.tsv`。
- 插件 `selfupdate` 升 `1.0.5`，新包 `packages/IDBOSS-ID4-底座更新-1.0.5.tar.gz`（39,662 B，sha256 `a2ca6f4aed5d183b81c5b9cb07f5e902338911bee003f0eab2f7b0b9b9469971`）。
- 新底座 `packages/IDBOSS-ID4-1.6.6.zip`（75,724 B，sha256 `d5c1c3c80cc382b3e119fd04219d12e15140191f7031c29ff367f5ea0fee0272`），保留 1.6.5 全部文件并替换新版 `store.py`/`market.py`/`web/index.html`/`catalog/plugins.tsv` 与包内说明。
- `index.json` 9 个插件下载地址改相对路径，`homepage` 改 Gitee，同步底座更新 1.0.5 条目与说明；`packages/CHECKSUMS.txt`、README、docs 同步。
- GitHub 继续保留原仓库和兜底源，Gitee 仓库就绪后作为国内主源。

**没做什么 / 还差什么**：Gitee 账号/仓库未就绪，暂未实际上传 Gitee，也还没做 Gitee 线上真实下载验证；待 Gitee 仓库推送后补测 `fetch_index` 与插件下载。

## 2026-12-31 插件 voice-expand 0.2.9：语音扩展包上架商店，修「下一首/上一首」不切歌

**问题**
- 车机上的语音扩展包 `0.2.7` 日志显示：说「下一首/上一首」时连续打出 `[放行] media.next 原因=原厂已接管(20009)`，原插件遇到 20009 直接跳过动作，导致不切歌；另有 `/androidcontrol/mflKeyEvents` 用 13 位毫秒时间戳触发 `500 Out of range`。
- 语音扩展包此前只走手动上传安装，没上架到商店 `index.json`；且原 `0.2.8` 包 tar 根目录直接摊开，不是商店要求的单一 `<插件id>/` 顶层目录。

**解决了什么**
- 修复 `media.*` 在 20009 接管时被跳过的问题；`timeStamp` 改为 3001 要求的 10 位秒级。
- 按商店标准结构（顶层 `voice-expand/`，内含 `manifest.json`、`run.sh`）重新打包并首次上架 `index.json`，车机商店可直接在线安装并自动重启生效；不抢麦克风、不改原厂语音文件、不重启车机。

**本次更新了什么**
- 新增 `plugins/voice-expand/`（`manifest.json` 0.2.9，README 补三段式）、`packages/IDBOSS-ID4-语音扩展包-0.2.9.tar.gz`（2,547,594 B，sha256 `6829050c5622a22783ff91842b0d31caa9401597c2b5d2c8714ca3d27c122128`，包内二进制与 0.2.8 完全相同，故 `/health` 自检版本字段仍为 0.2.8）。
- 同步 `index.json`（含 `whats_new`/`file_url`/`sha256`/`size`/`meta.updated`=2026-12-31T17:26:16+08:00）、`packages/CHECKSUMS.txt`、三张 README 表与本条 CHANGELOG；新发标签 `v1.6.6` 供标签通道绕缓存读取最新清单。

**没做什么 / 还差什么**：未改底座 `1.6.5.zip`（车机底座核心文件哈希已与 1.6.5 一致）；媒体 4 条与真实开口语音仍待车主实车口述确认切歌效果。

## 2026-12-31 底座 1.6.5：商店同步不再随机卡 16~40 秒，发版后点同步立刻见到新版

**问题**
- 点「同步目录」耗时随机：实测 2.2 秒 / 40.6 秒 / 0.7 秒 / 16.5 秒来回跳，网页像卡死。
- 逐层量下来不是车机负载、也不是 CDN 内容：车机到 `fastly.jsdelivr.net` 的 TLS 握手忽快忽慢（实测 0.4 秒 / 5.7 秒 / 32.5 秒），旧 `market.py` 每次请求都新建连接，等于每次赌一次握手；取清单还在关键路径上问 `api.github.com` 要 sha（5.8 秒）。
- 新发现两处「发版后拿不到新版」：①手动同步没绕过 15 分钟引用缓存，刚推的 commit 被挡住，最多白等 15 分钟；②下载走 `@main`，jsDelivr 对 `@main` 约缓存 12 小时，容易下到旧包（或哈希对不上被判「缓存里是旧包」，一卡就是几分钟）。

**解决了什么**
- `market.py` 改连接池：同主机只握手一次，之后复用（实测复用后每次 0.14~0.41 秒），连接坏了才重连一次。
- 开机预热：`store.py` 启动时后台握好 CDN 与 GitHub 连接，点同步不用现握手。
- 取清单改后台线程 + 截止时间：有缓存最多等 3 秒，超时先返回缓存再后台续取，界面不再被慢连接拖几十秒。
- 强制同步绕过引用缓存：手动点同步就清掉内存缓存并给足截止时间，刚发的版本立刻可见。
- 下载地址钉 commit sha：`/main/` 自动换成具体 sha，取到的必是新包。
- 车机实测（2026-12-31，只杀商店自有进程让守护拉起，未重启车机、未重启 `vw-hmi`）：同步 2.34 秒取到新 commit、市场立刻显示 0.1.6；歌词插件点「在线安装」5.25 秒装完并自动重启。

**本次更新了什么**
- `base/market.py`（22,368 B，sha256 `2e3a2a39…`：连接池 + 预热 + 后台取清单 + `_pin_ref` 钉 sha + force 绕过缓存）、`base/store.py`（33,309 B，sha256 `5cac691d…`：同步计时日志、开机预热、把 force 透传给取清单）、`base/catalog/plugins.tsv`（7 个插件，补上打转向自动360）。
- 新底座包 `packages/IDBOSS-ID4-1.6.5.zip`（73,121 B，sha256 `f62b3fa4…`，21 文件），旧 1.6.3 / 1.6.4 包已删，全库包名引用统一 1.6.5。
- `index.json`、`packages/CHECKSUMS.txt`、`packages/README.md`、`docs/*`、包内 `说明.md` / `车友安装说明.txt` 同步 1.6.5。
- 顺带修包装硬要求：插件 tar 顶层必须有 `manifest.json` + `run.sh`（放 `idboss/` 子目录会被商店判「包里没有 manifest.json」），已写进 `docs/发布流程与写法.md`。
- tag `v1.6.5`。

**没做什么**：没让车友在网页上点一次「商店提示更新 → 安装」走完整个界面流程（接口链路已实测通）；极端弱网（握手 30 秒级）下第一次同步仍会先显示缓存、几秒后才刷新成最新。

## 2026-12-31 插件 0.1.6（HUD 蓝牙歌词 v7.1）：根治「开播后歌词慢半拍才上来」

**问题**
- 连上蓝牙、点播放，HUD 要等 2~8 秒才出第一句，日志里 09:21 那次等了 59 秒才上屏。
- 两处白等：①蓝牙播放状态必须连续稳定 `PLAY_DEBOUNCE=2.5` 秒才认播放；②认了还要进「确认闸门」，必须看到歌词时间戳连续前进 2 次才放行——第一句永远被吞掉，等于第二句才上屏。

**解决了什么**
- 真空闲升沿秒认：坐实空闲（`IDLE_CLEAR` 清过屏）时，一升沿直接认播放，不再白等 2.5 秒；抖动回落的 `fast_back` 分支保留，不会退回一闪一灭。
- 首句直显：认播放后立刻全区扫最新一句并上屏，1 秒级出词。
- 残留不外漏：上次真正显示过的 `{ts,sid,title}` 落盘 `/data/local/hud/bt_hud_lyric.state`；新会话扫到的句与之相同即判为隔夜缓存补发的旧句 → 清屏进闸门不上屏；兜底：首句直显后 4 秒内时间戳没前进也撤屏。
- `AUDIO_EVERY 0.50→0.35`。
- 车机实测（2026-12-31，未重启整机、未重启 `vw-hmi`）：插件停后 1~2 秒自动就位；放歌时启动同一秒打出「空闲升沿秒认 + live-first」；扫到的是上次残留句（当次纯音乐无歌词），4 秒后自动撤屏。

**本次更新了什么**
- `plugins/hud-bt-lyric/bt_hud_lyric.py`（v7.1，20,213 B，sha256 `7896d3f9…`）、`idboss/manifest.json` 升 0.1.6、两份插件 README 加 0.1.6 段。
- 新包 `packages/IDBOSS-ID4-HUD蓝牙歌词-0.1.6.tar.gz`（4,813,279 B，sha256 `078e7403…`），旧 0.1.5 包已删。
- `index.json`、`packages/CHECKSUMS.txt`、`base/catalog/plugins.tsv`、发版文档同步；tag `v0.1.6`。

**没做什么**：还没用一首有歌词的歌从开播那一下掐秒表复验（要人放着歌读日志）；前奏超过 4 秒的歌可能被兜底撤一次、下一句再补。

## 2026-12-31 底座 1.6.3：插件发新版，商店立刻显示最新（不再被旧标签压住、也不提示降级）

**问题**
- 蓝牙歌词 0.1.5 已上架，商店仍显示「已装 0.1.5 / 最新 0.1.4」。
- 原因两层：①商店的“最新版本”只读车机本地 `catalog/plugins.tsv`（随底座包走），插件单独发版它不跟；②清单地址按“版本号最大的标签”取，底座 tag 是 `v1.6.2`、插件 tag 是 `v0.1.5`，永远选中 `v1.6.2`，里面的插件版本是旧的；`@main` 又被 jsDelivr 缓存约 12 小时。
- 附带风险：比较只看“不相等”，远程旧版本时也会提示“可更新”，等于把人往旧版带。

**解决了什么**
- 清单地址改用 **main 最新提交 sha**（`api.github.com/.../commits/main`，0.85 秒；`fastly.jsdelivr.net/gh/…@<sha>/index.json` 立刻可取最新、永久缓存），取不到再退回最大版本标签，最后才 `@main`。
- “最新版本”以远程 index.json 为准，本地 catalog 只做离线兜底；并新增 `_ver_gt` 版本比较，**只有远程真的更新才提示可更新，绝不提示降级**。
- 补上 json 清单 404 立刻换线（新 tag 未预热时不再死等 40 秒）。
- 车机实测：`hud-bt-lyric 已装 0.1.5 / 最新 0.1.5 / 可更新 False`，同步 2.8 秒；商店进程被 kill 后 9 秒内自动就位、8091 正常。

**本次更新了什么**
- `base/market.py` 与车机现役文件逐字节一致（15,229 B，sha256 `fc01fe1553684d407b04b563b3e97f51f46c361683c7e26ecf0eec8d46ead73a`）。
- `base/catalog/plugins.tsv` 头升 `hmi-plugin-catalog 2026-12-31`，蓝牙歌词行 0.1.5。
- 新底座包 `packages/IDBOSS-ID4-1.6.5.zip`（71,640 B，sha256 `9cd6e1c945ab9c239db891cc6f3e2a5540fb0e26c48437ef32cf4c6041f07614`，21 个文件），旧 `1.6.2` 包已删除，全库包名引用已统一。
- `packages/CHECKSUMS.txt`、`packages/README.md`、`docs/*`、包内 `说明.md` / `车友安装说明.txt` 同步升 1.6.3。
- tag `v1.6.3`。

**没做什么**：没在车上把“点更新 → 装新版”整链路点一遍（只验证显示与清单来源）；插件包下载安装仍沿用原逻辑。

## 2026-12-31 新增插件「打转向自动360」1.0.0（turn360-blink）

**问题**
- 低速打转向灯想自动弹 360 只能跑临时测试脚本，旧测试逻辑有 3 处体验缺陷：轻拨转向灯只闪约 3 下就停，固定 5 秒延时把刚弹出的画面过早关掉；外部手动关闭后 0.5 秒抢开；在 14～17 km/h 速度锁边界反复撞锁。测试期间车机 `/tmp`、`/dev/shm` 还留下过抓屏/录屏临时文件（已清理，不进正式包）。

**解决了什么**
- 正式封装为 IDBOSS `daemon` 插件：纯 Python3.11 标准库，左转向请求 `sideViewLeft`、右转向请求 `sideViewRight`（`viewSwitches` + `systemStates activeNormal`），15 分钟实车窗口 4 次开流全部 `activeNormal`（左转向用户肉眼确认出画面），车速一路到 81 km/h 零误弹。
- 默认停灯延时改为 10 秒；手动关闭后退避 15 秒且等本轮灯灭 ≥1.5s 再武装；被 17.02 km/h `SPEED` 锁打掉后进入速度锁存，车速回落 ≤10 km/h 才恢复，不在 14～17 反复顶锁。
- 安全红线：只读 `carifservice` 内存转向位（`O_RDONLY`+`pread`），只引用现有泊车客户端，单实例 `flock`，`reload_on_hmi: false`，`max_retries: 2` 有限重试 + 内部异常熔断，`cleanup.sh` 按 `argv[0]=python3` 与末参精确匹配不误杀 shell；所有落盘严格在 `/data/idboss/state/`，零 `/tmp`、零 Java attach、零改 HMI 布局、零 `systemctl`/重启。离线状态机与 AST 自检 23/23 通过，清理脚本进程隔离测试通过。
- 未夸大的边界：原厂约 16～17 km/h `SPEED` 速度锁仍由原厂强制关画面（不破解固件）；右转向 `sideViewRight` 接口链路同码成功，右向具体出图角度待实车肉眼复核。

**本次更新了什么**
- 新增插件目录 `plugins/turn360-blink/`（`manifest.json`、`run.sh`、`cleanup.sh`、`daemon.py`、`config.json`、`README.md`）。
- 新安装包（独立新包名）：`packages/IDBOSS-ID4-打转向自动360-1.0.0.tar.gz`（19,103 B，sha256 `6444ca137c24cdb88408c7c7510c6a7393fca2d9e007ff70c4427c3ad8c98670`）。
- `index.json` 新增 `turn360-blink`（含 `whats_new`、`sha256`、`size`），`meta.updated` 更新、`meta.note` 改为 7 个插件；`packages/CHECKSUMS.txt` 补记新包哈希；`README.md`、`packages/README.md` 同步插件数量与清单。

## 2026-12-31 蓝牙歌词 0.1.5：根治「一闪一灭、定住不动」

**问题**
- HUD 歌词一会儿有一会儿没有，恢复后又定住不动。`bt_hud_lyric.log` 最近 200 行里，车机报的蓝牙播放状态 False **16 次**、True 17 次、`idle-clear` 17 次——状态在播放/暂停之间反复跳。
- 旧逻辑一变 False 就 1 秒清屏、变 True 就清屏并重进确认闸门（要连续 2 次推进才放行），每抖一次空白 5~15 秒；切歌时探测 1 秒才动一次，看着像定住。
- 取词进程 CPU 33%，扫描窗口 16MB × 每秒 5 次。

**解决了什么**
- 播放/暂停去抖 2.5 秒才认；抖回播放且 3 秒内刚有推进就直接认播放、保留当前词不清屏。
- 探测 1.0→0.25 秒（切歌约 1 秒接上）；暂停清屏 1→3 秒（空档不再闪）；`STALL_RESYNC` 2.5→4.0。
- 扫描窗口 16MB→6MB、全区扫描 5→1.25 次/秒：CPU 33.2%→9.4%；取帧节流 0.125 秒不变，延迟仍约 130 毫秒。
- 车上实测（不重启整机、不重启 vw-hmi、不重装注入本体）：连续 45 秒 11 句无中断，短抖动不再清屏。

**本次更新了什么**
- 插件 `hud-bt-lyric` 0.1.4 → 0.1.5：`bt_hud_lyric.py` v6.9（16,155 B，sha256 `604bf5fe…`，与车机逐字节一致）、`manifest.json`、`index.json`（含 whats_new/desc/function/risk/guide）、`packages/CHECKSUMS.txt`、`base/catalog/plugins.tsv`、docs、两个 README。
- 新包 `packages/IDBOSS-ID4-HUD蓝牙歌词-0.1.6.tar.gz`（4,817,789 B，sha256 `47e7eb29af8cdcba3b9494f83b20ab9cc15d5622699964322fce18026be62f26`），旧 0.1.4 包已删，全库包名引用 10 处已统一。
- tag `v0.1.5`。

**没做什么**：整首全程听感、锁车 10 分钟再上车复验仍未做。
## 2026-12-31 底座 1.6.2：商店同步不再白等 12 秒，发版后 2 分钟就能看到

**问题**
- 点「同步市场」每次都要等十几秒。查下来第二路版本探测（jsDelivr 数据接口）车机实测要 **20.4 秒**，而代码给的超时是 12 秒——等于每次都必定超时白等 12 秒；更糟的是它返回的版本列表还更旧（最高只到 1.5）。
- 版本结果缓存 10 分钟。刚打完 v1.6.1，商店同步拿到的还是 `@v1.5` 的清单，要等十分钟才自动换过来（实测日志连三行都是 `@v1.5`）。

**解决了什么**
- 主路（GitHub 标签接口，车机实测 0.70 秒）拿到结果就直接用，不再去问那条 20 秒的慢路；慢路只当主路失败时的备份，超时也从 12 秒收到 4 秒。
- 缓存 600 秒改 120 秒。刚发的版本最多 2 分钟就能被商店看到。
- 车机实测：同步一次 **1.5 秒**，日志 `清单走版本标签：…@v1.6.1`，11 个插件、可更新 0（全部已是最新）。

**本次更新了什么**
- `base/market.py`（12,716 B，sha256 `7576b7616b66002a399925dd5ac19cc8b033d7f94fea6bc9fb15e58c3589613d`，与车机现役逐字节一致）。
- 新底座包（另发新包名，旧 `1.6.1` 已删除）：`packages/IDBOSS-ID4-1.6.2.zip`（69,526 B，sha256 `6673871a3eda5435c15a43182b11930e5cf5ff944c3518c0376088f39598473c`，21 个文件）。
- `packages/CHECKSUMS.txt` 重算；全库 25 处底座包名引用统一 `1.6.2.zip`；包内 `说明.md` / `车友安装说明.txt` 升 1.6.2。

## 2026-12-31 底座 1.6.1：修 1.6 里 HUD 守护自身的单实例缺陷（被杀后起不来）

**问题**
- 1.6 的 `hud_guard.sh` 用 `flock` 做单实例，但它拉起 `hud_watcher.sh` 时子进程继承了锁 fd 9。守护一被杀，锁就被看守进程继续持有；watchdog 再去拉新守护时 `flock -n` 直接失败退出，日志里连一行 start 都没有——看着有守护，实际是死的。
- 这个缺陷是车机实测抓到的：换完 1.6 的文件、重启守护后，`hud_guard.sh` 进程列表为空，`hud_guard.log` 停在上一代。

**解决了什么**
- 单实例改成 pidfile + cmdline 校验：读 `state/hud_guard.pid`，只有「该 pid 活着且 cmdline 就是 `/bin/sh /data/idboss/hud_guard.sh`」才退出，否则写自己的 pid 接管。子进程继承什么 fd 都不影响。
- 车机实测：杀掉守护后重新拉起能正常接管（日志有 `hud_guard v3 start`）；杀掉看守 6.1 秒自动恢复；杀掉取词进程 1.0 秒被看守拉回；全程无重复进程、没重启车机。
- 清掉不再需要的 `state/hud_guard.lock`。

**本次更新了什么**
- `base/hud_guard.sh` v3（1,617 B，sha256 `636df2cc550ba1225212b0b8afd2626c3a98f19e13bdb0dc21e09c12e79ec0eb`，不再用 flock，与车机逐字节一致）。
- 新底座包（另发新包名，旧 `1.6` 已删除）：`packages/IDBOSS-ID4-1.6.1.zip`（69,302 B，sha256 `fa6a1993a7d3d54bd9b9714060f3c8fd751c5b7f311311ab6d7d40e47a30a0d5`，21 个文件）。
- `packages/CHECKSUMS.txt` 重算；全库 25 处底座包名引用统一 `1.6.1.zip`；包内 `说明.md` / `车友安装说明.txt` 升 1.6.1。

## 2026-12-31 底座 1.6：HUD 看守补上运行期守护（原来崩了没人管）

**问题**
- 清旧插件时暴露一个真缺口：`hud_watcher.sh` 只在开机由 `boot-root.sh` 的 `boot_hud.sh` 拉起一次，运行期间崩了没有任何东西管它。实测把看守杀掉后取词进程还在，但再崩一次歌词就彻底不显示，只能重启车机。
- 旧插件 `hud-lyric-sync` 的 `match` 写的是 `hud_watcher.sh`，与本插件同一个进程；商店卸载按 `match` 杀进程，于是「卸载旧插件」这个动作本身会把新插件的看守一起带走。

**解决了什么**
- 新增 `hud_guard.sh`：5 秒一轮探活，直接读 `/proc/*/cmdline` 判断 `/bin/sh /data/local/hud/hud_watcher.sh`（不用 `ps | grep`，避开车机上 `busybox ps` 无参数看不到别的进程的坑，也不会把外层 `sh -c` 命令行当成命中）；`flock` 单实例；发现重复看守只保留最早一个并清掉其余；拉起子进程时 `9>&-` 关掉锁 fd，避免锁被继承导致下一个守护起不来。
- `watchdog.sh` 加 4.6 段兜底：60 秒一轮探 `hud_guard.sh`，不在就拉起。完整链路：`boot-root.sh` → `start-idboss.sh` → `watchdog.sh` → `hud_guard.sh` → `hud_watcher.sh` → `bt_hud_lyric.py`。
- 车机实测：杀掉看守 5.1 秒自动回来；杀掉取词进程 1.0 秒被看守拉回；期间没有重复进程，没重启车机、没重启原厂服务。

**本次更新了什么**
- `base/hud_guard.sh`（新增，1,315 B，sha256 `ae27337a7c3120641d58b6b89b8bd24cfcd8c187fea43472f99b03463628ae11`，与车机逐字节一致）。
- `base/watchdog.sh`（3,754 B，sha256 `19b870b35ee1cc4d23a1e7d61563a2d3a552b5aa41e89f3ee71cabdbe19bf65f`，新增 4.6 段；车机版同步换成这份，逐字节一致）。
- 新底座包（另发新包名，旧 `1.5` 已删除）：`packages/IDBOSS-ID4-1.6.zip`（69,060 B，sha256 `2fbc92213c42453bc80cbd1c24e8babc3436b270e34b945ee588f41cada7b82a`，21 个文件），包内 `watchdog.sh` / `hud_guard.sh` 与仓库逐字节一致，`说明.md` / `车友安装说明.txt` 升 1.6 并写明这件事。
- `packages/CHECKSUMS.txt` 按实际 7 个包重算；全库 21 处底座包名引用统一到 `1.6.zip`；`packages/README.md` 底座行重写（含新增文件与实测数据）。

## 2026-12-31 底座 1.5：版本号探测加第二路（GitHub 标签）+ 8091 守护重写（不再堆实例）

**问题**
- 刚推完 tag，商店还看不到新版本：jsDelivr 数据接口收录新 tag 会滞后十几分钟（实测 `versions` 里只有 `0.1.4`，而 `@v1.4.1` 已经能拉到），只靠它探测就会出现「发版了商店不知道」。
- 8091 守护在乱拉：老 `store_guard.sh` 用 `netstat -ltn | grep ':8091 '` 判端口，车机上它一直判「不在」，于是每 5 秒拉一次 `store.py`；`store.log` 里的 `OSError: [Errno 98] Address already in use` 就是后起实例 bind 失败，进程还留着，实例越堆越多。

**解决了什么**
- 版本探测改双路：`_gh_tag_names()` 问 `api.github.com/.../tags`（车机实测 0.7 秒、没有 CDN 缓存延迟）当主路，`_jsd_ver_names()` 问 jsDelivr 数据接口当副路，两路合并按版本号取较新者，都失败才沿用上次结果。车机实测 `LATEST=1.4.1`，`index_bases()` 首选 `@v1.4.1`；重启 8091 后 `store.log` 记「清单走版本标签：…@v1.4.1」。
- 守护重写：端口判断改成直接读 `/proc/net/tcp`（8091=0x1F9B），不依赖 netstat；加 `flock` 单实例锁（watchdog 与手动启动撞上也只进一个）；端口在但有多余 `store.py` 时自动清掉只留最早一个；端口不在且留有残余时先清理再重拉。车机实测杀掉商店后 8~10 秒端口回来，`store.py` 与 `store_guard.sh` 都只剩 1 个。
- 车机插件登记修正：`/data/idboss/plugins/hud-bt-lyric/manifest.json` 里前置包名统一到当前底座包，商店 `/api/sync` 稳定显示 `ver=0.1.4`、`remote_ver=0.1.4`、`updatable=false`，不会再点出「可更新」去重装 HUD。

**本次更新了什么**
- `base/market.py`（12,616 B，sha256 `622f914b0b2d0d0a9f89f7103bfeba1a932d269b7d6d68a42344a9c0d77f04aa`，和车机逐字节一致）。
- `base/store_guard.sh`（1,968 B，sha256 `5d8671e88aed510e371a43bcdd4ec32b0f894b1f287f20a6b4e72e0b234f83d6`，新增 flock 与残留清理）。
- 新底座包（另发新包名，旧 `1.4` 删除）：`packages/IDBOSS-ID4-1.5.zip`（67,975 B，sha256 `4202ad4653c56bc4ce61116a86f69cb1b9d120276f896b94953528f98a6ece0f`），包内 `market.py` / `store_guard.sh` 与仓库逐字节一致，`说明.md` / `车友安装说明.txt` 升 1.5 并写明这两件事。
- `packages/CHECKSUMS.txt` 按实际 7 个包重算；全库底座包名统一 `1.5.zip`；`packages/README.md` 底座行重写，底座更新 1.0.4 的说明去掉误导（它不带 1.5 的商店修复）。

## 2026-12-31 底座 1.4：版本号探测不再被“带参数请求”拖死 + 文档不再留死链

**问题**
- 商店把已装的最新版判成「可更新」：`/api/sync` 返回 `ver=0.1.4`、`remote_ver=0.1.3`、`updatable=true`，点一下就会跑 install.sh 重启 arcreator、HUD 闪一下。
- 根因在 1.3 的 `repo_latest_version()`：为了绕 CDN 缓存给 `data.jsdelivr.com` 加了 `?t=时间戳`。实测这个域名带 query 要 12.6 秒才回（不带参数 1.9 秒），python 侧 `timeout=8` 直接超时 → 版本号拿空 → `index_bases()` 退回 `@main` 的旧清单，商店就认为远端还是 0.1.3。
- 文档里还留着指向已删包的下载链接（底座 `1.1`、天气 1.0.0/1.0.2/1.0.3、底座更新 1.0.0/1.0.2/1.0.3、0.1.1「完整源码包」），车友点下去全是 404；`packages/README.md` 里蓝牙歌词 0.1.4 的 sha 写成 `e6f5cb57…`（真值 `685ce36c…`），照着校验必失败。

**解决了什么**
- 版本探测：去掉 `?t=` 参数、带上浏览器 `User-Agent`、超时 8→12 秒，异常时沿用上一次成功拿到的版本号（不再退回旧清单）。车机实测 `LATEST=0.1.4`；重启 8091 后 `/api/sync` 返回 `ver=0.1.4`、`remote_ver=0.1.4`、`updatable=false`，`store.log` 记「清单走版本标签：…@v0.1.4」。只重启商店进程，未重启车机、未动 arcreator。
- 死链清零：全库（除 CHANGELOG 历史条目）把底座包名统一到 `1.4.zip`；`packages/README.md` 删掉指向已删包的 1.1 行与天气/底座更新旧版行，补一句「要回退用底座自带的 `rollback`」；`docs/插件清单.md` 的 0.1.1「完整源码包」段改成指向仓库 `plugins/` 源码目录；蓝牙歌词 0.1.4 的 sha 更正为 `685ce36c…`；`plugins/carlife-fullscreen-v14/manifest.json` 的前置从 1.1 改 1.4。
- 新增 `scripts/check_packages.sh`：发布前一条命令自查——下载引用是否都存在、`CHECKSUMS.txt` 是否覆盖每个包且哈希一致、底座包是否只剩最新一个。当前跑出来 `OK`。

**本次更新了什么**
- `base/market.py`（11,406 B，sha256 `8890128cd3794844c31e7bac05062d2bfffa23c4ed9422def7c8a51d373d3732`）。
- 新底座包（另发新包名，旧 `1.3` 删除）：`packages/IDBOSS-ID4-1.4.zip`（66,685 B，sha256 `fd2aaf089591fdaea01213268d0b30be378d1e73a08b9cee290a9cff01959d67`），包内 `market.py` 为新版，`说明.md` / `车友安装说明.txt` 升 1.4 并写明修了什么。
- `packages/CHECKSUMS.txt` 按 `packages/` 里实际 7 个包重算，旧包条目清掉。
- 同步文档：`README.md`、`packages/README.md`、`docs/车友安装指南.md`、`docs/已上架插件操作流程.md`、`docs/插件清单.md`、`plugins/README.md`、`scripts/README.md`、各插件 `README.md` 与 `idboss/manifest.json` 的底座包名统一 1.4。

## 2026-12-31 底座 1.3：商店清单不再被 CDN 缓存骗 + 8091 崩了自己回来

**问题**
- 0.1.4 已推仓库、tag `v0.1.4` 也打了，但车机上点「同步目录」拿到的还是 0.1.3：jsDelivr 对 `@main` 有约 12 小时缓存，`fastly .../@main/index.json` 一直是旧的（20,698 B，updated 2026-12-30T17:58），而 `@v0.1.4` 已能拉到新版（21,612 B，updated 2026-12-31T07:50）。
- 8091 商店进程挂了没人拉起：实测 `kill` 掉 store.py，24 秒后端口仍不在。`watchdog.sh` 只巡 22/8090/4445，`idboss.sh` 的插件保活周期更长。

**解决了什么**
- `market.py` 新增 `index_bases()`：`MARKET_URL` 写着 `@main` 时，先问 `https://data.jsdelivr.com/v1/packages/gh/<user>/<repo>` 要最新版本号，按 `@v<版本>` / `@<版本>` 拉清单（结果缓存 10 分钟），拉不到再回 `@main`；`fetch_index()` 改成按 base 依次试、命中即返回，请求数不增加。
- 新增 `store_guard.sh`：每 5 秒看 8091，不在就拉起 store.py，单实例、日志 64KB 滚动；`watchdog.sh` 每轮保证它活着。
- 车机实测（2026-12-31，只动商店进程与这两个脚本，未重启车机、未动 arcreator）：`store.conf` 保持标准 `@main`，`/api/sync` 拿到 `hud-bt-lyric 0.1.4`，`store.log` 记「清单走版本标签：…@v0.1.4」；`kill` 掉 store.py 后 1 秒内 8091 重新监听、`http 200`。

**本次更新了什么**
- `base/market.py`（11,358 B，sha256 `cf38d5af178acfe520764787cfb56649914ac36823c954aef9519cfb0fffb915`）、新增 `base/store_guard.sh`（811 B）、`base/catalog/plugins.tsv` 中 `hud-bt-lyric` 版本改 0.1.4。
- 新底座包（不覆盖同名，旧 1.1/1.2 删除）：`packages/IDBOSS-ID4-1.3.zip`（67,396 B，sha256 `f9b0d15bca68fc4a34c8cb6ec474f74c85d321d42a8e56e02d897264387bd256`），包内 `market.py` 为新版、新增 `store_guard.sh`、`watchdog.sh` 加守护引导、`catalog/plugins.tsv` 与线上对齐、`说明.md` / `车友安装说明.txt` 升 1.3。
- 清理旧包：天气 1.0.0~1.0.3、底座更新 1.0.0/1.0.2/1.0.3、底座 1.1/1.2 全部删除，`packages/CHECKSUMS.txt` 重算。
- 同步文档：`README.md`、`packages/README.md`、`docs/车友安装指南.md`、`docs/已上架插件操作流程.md` 底座版本统一 1.3。

**验证**
- 车机 8091 页面 `http 200`；`/api/sync` 返回 `hud-bt-lyric` 0.1.4；HUD 三个进程（守护 3250、看守 5511、取词 1409）未受影响，`/state` 正常。

## 2026-12-31 HUD 蓝牙歌词 0.1.4：根治「歌词一下有一 下没有」（上车门槛 5→20 秒、清屏线 12→45 秒）

**问题**
- 用户反馈上车放歌，HUD 歌词一下有一 下没有，有时十几分钟一直空白。
- 车机日志 `bt_hud_lyric.log` 给出确切原因：取词脚本 v6.8 上车后要先过「确认闸门」——必须看到歌词时间戳连续前进 2 次、且两次间隔不超过 `CONFIRM_WINDOW=5 秒` 才放行显示。实际慢歌/有声书一句常 5~15 秒才推进一次，于是永远到不了第 2 次，`gate-reset no-progress` 反复触发；历史累计 `gate-advance` 84 次、`live-on` 只有 24 次，2026-12-30 23:20:38 开播到 23:35:52 才第一次放行。
- 第二段：`STALL_CLEAR=12 秒` 的假播放清屏线太短，间奏/长句一超 12 秒就清屏退回闸门，来回闪。
- 另用 `POST /lyric` 实测确认：闸门里每次 `gate-advance` 都会 `push_lyric('')` 清一次屏，被清掉的时刻与日志时间戳完全对齐。

**解决了什么**
- `CONFIRM_WINDOW 5.0→20.0`、`STALL_CLEAR 12.0→45.0`；「连续 2 次推进才放行」的防残留逻辑保留，隔夜蓝牙补发的单条旧词仍过不了门。
- 车机实测（2026-12-30 23:41，只重启取词进程，未重启整机、未重启 arcreator）：重启后 23:41:47 开播 → 23:41:58 `live-on`（6 秒出词）→ 连续 57 秒 `new-line` 逐句同步 → 23:43:15 暂停后 1 秒内 `idle-clear` 清屏干净。
- 现场 `curl /state` 复核：歌词文本随播放逐句变化，`enabled=true`。

**本次更新了什么**
- `plugins/hud-bt-lyric/bt_hud_lyric.py`：两个常数（v6.9）。
- `plugins/hud-bt-lyric/idboss/manifest.json`：版本 0.1.4，描述/风险/指南补 0.1.4 段。
- 新包（不覆盖同名，旧 0.1.3 蓝牙包删除）：`packages/IDBOSS-ID4-HUD蓝牙歌词-0.1.4.tar.gz`（4,810,631 B，sha256 `685ce36c491ac17c3d267464076e217a64c85d51d73ecfc428dfb52b8b272b2e`）。CarLife 歌词仍为 0.1.3，未动。
- 同步：`index.json`（file_url/sha256/size/desc/function/guide/risk/whats_new）、`packages/CHECKSUMS.txt`、`base/catalog/plugins.tsv`、`README.md`、`packages/README.md`、`plugins/README.md`、`docs/*`、`docs/store-preview.html`、插件自身 README。

**验证**
- 只在 WIN 侧 SSH 进车机改文件与重启取词进程，车机未重启、原厂服务未动；改前已备份 `/data/local/hud/bt_hud_lyric.py.bak_v69_20261231`。

## 2026-12-30 商店市场镜像顺序修正：raw 与 cdn.jsdelivr 在车机上都不通，fastly 才能拿到最新

**问题**：车机（3001 / euto-v9）实测三个源：`raw.githubusercontent.com` 超时不通（http 000）、`cdn.jsdelivr.net` 也是 000、`gh-proxy.com` 通但**会缓存旧文件**（同步拿到的还是上一版 0.1.2，实际仓库已 0.1.3）。而 `market.py` 的 `url_candidates()` 顺序是 gh-proxy → 原链 → cdn.jsdelivr，既没有实测唯一可用的 `fastly.jsdelivr.net`，又把带缓存的 gh-proxy 排第一。结果就是车友在商店点「同步目录」永远拿不到新版。

**解决了什么**：`url_candidates()` 改成 fastly.jsdelivr → cdn.jsdelivr → gh-proxy → 原链；注释里写明 2026-12-30 实测结论，免得下次又改回去。

**本次更新了什么**：`base/market.py` 一个函数；车机侧另把 `store.conf` 的 `MARKET_URL` 指到 `https://fastly.jsdelivr.net/gh/jasonchen520520/IDBOSS-ID4@main` 先顶住。

**验证**：车机上 `curl fastly.jsdelivr.net/.../index.json` 返回 200、20698 B、版本 0.1.3；另两条源分别 000 和旧版。

## 2026-12-30 两个歌词插件 0.1.3：根治「下一句慢一拍」（取词 0.2 秒 + 取帧 0.125 秒，实测上屏 127ms）

**问题**
- 用户反馈 HUD 下一句比音乐慢约 1 秒。查下来是两段各 0.5 秒叠加：①歌词脚本 `bt_hud_lyric.py` 靠每 0.5 秒一次全扫（`FULL_EVERY=0.50`）才看见堆里的新句（`fast_scan` 实测恒返回 `None`，新记录落在 `last_addr±1MB` 窗口外），最多等 0.5 秒；②车机里的注入库 `libar_probe.so` 主 hook 开头有 0.5 秒节流闸（`0x1c30 ldr d1,[x19,#0xe8]` → `0x1c34 fmov d4,#0.5` → `0x1c4c fcmpe` → `0x1c50 b.mi`，不足 0.5 秒直接返回），又等 0.5 秒。
- 另外 `install.sh` 第 4 步用 `cat "$SRC/libar_hud.so" > "$SO"` 原地改写注入库，而这个文件正被 AR 进程 mmap 着，改字节有 SIGBUS 风险。

**解决了什么**
- 取词提速：`LOOP 0.10→0.05`、`FULL_EVERY 0.50→0.20`（`SCAN_WIN` 仍 16MB；扫窗实测 16/12/8MB 都能命中同一条最新记录，不必加大）。
- 取帧提速：capstone 反汇编定位总闸，keystone 汇编出 `fmov d4,#0.125`（`04 10 68 1e`，即把 `0x1c34` 的 `6c` 改成 `68`，全文件仅 1 字节差异）；只改总闸，另三处 0.5 阈值（`0x1d30` / `0x1e8c` / `0x25b4`）保持不动，避免副作用。
- 实测（2026-12-30，车上，未重启整机，只重启一次 `arcreator.service`）：推一条歌词 `seq` 立即 +1（HTTP 3–7 ms），随后 `HUD_RECT_LOAD` 分别在 **127 / 129 / 127 毫秒**后出现（改前 104–295 毫秒）。最坏总延迟从约 1 秒压到约 0.33 秒。
- 安装脚本改成 `.new + mv` 换 inode：老进程继续用老页、重启 AR 后加载新文件；属主与权限一并补齐；失败有 `SO_COPY_FAIL` 兜底。

**本次更新了什么**
- `plugins/hud-bt-lyric`：`bt_hud_lyric.py`（14,599 B，sha256 `65629b11d3e27bb00bfdeaea398361d81ec57c6653d6fce262c4bf51b4cc718a`）、`hud_watcher.sh` v5.9（8,653 B，sha256 `405a3636069f4010ee8f4c4336af537a448a9790a8885086143ae617b3def5e6`）、`libar_hud.so` 0.125 秒版（35,184 B，sha256 `85465df682fbc4ebf53943e921a58d3431e473a0630dc8413d794a9c16c37d34`）三件替换；`install.sh` 改 so 覆盖方式；`idboss/manifest.json` 升 0.1.3。
- `plugins/hud-carlife-lyric`：`hud_watcher.sh` v5.9、`libar_hud.so` 0.125 秒版、`install.sh` 同步改法、`manifest.json` 升 0.1.3。
- 新包（不覆盖同名，旧包删除）：`IDBOSS-ID4-HUD蓝牙歌词-0.1.3.tar.gz`（4,813,075 B，sha256 `e6f5cb57748b2c5fa9fc85be90a4eff0170e043bc6f6e67a1f3e69f00e4a7169`）、`IDBOSS-ID4-HUD-CarLife歌词-0.1.3.tar.gz`（4,808,764 B，sha256 `039e2eacebdd005db87e06d34819b3ed7e2f3ce52a481347c2f0df681ac38088`）。
- 同步 `index.json`、`packages/CHECKSUMS.txt`、`base/catalog/plugins.tsv`、根 `README.md`、两份插件 README、`docs/` 各表。

**验证状态（不写成已验证）**
- 已测：注入链路「推词 → 玻璃」127~129 毫秒，重复 3 次稳定；AR 重启后新 so 正常加载并持续打 `HUD_RECT_LOAD`；歌词进程单实例、`/state` 歌词随播放变化。
- 未测：一首歌从头到尾的听感是否一直同步（要人听）；锁车 10 分钟再上车的残留复验。

## 2026-12-30 两个歌词插件 0.1.2：把实车修好的本体回流仓库（根治每次上车残留）

**问题**
- 0.1.1 包里装的本体还是老的：`bt_hud_lyric.py` v6.2 + 拆开的 `bt_watcher.sh` / `carlife_watcher.sh`；车里真正修好「每次上车挂着上一首」的那套是 `bt_hud_lyric.py` v6.8 + 统一看守 `hud_watcher.sh` v5.8，当时只在车机上改着，仓库里没有。
- 后果是同一版号两种表现：自己车上不残留，车友装 0.1.1 照样残留。另有 `hud_common.sh` 是死文件（车上那版不 source 它），`stop_hud.sh` 会删 `/dev/shm/hud_rect.bin` 导致探针挂住最后一句。

**解决了什么**
- 仓库里的本体改成车上那一套，逐字节一致（sha256 已核）：`bt_hud_lyric.py` v6.8（14,599 B）、`hud_watcher.sh` v5.8（8,350 B）、`start_hud.sh` / `stop_hud.sh` / `cleanup_cache.sh` / `boot_hud.sh` / `hud_doctor.sh`、`hud_rect_empty.bin`（12 B 空帧）、`hud_daemon`（7,864,472 B）、`glyph36.gly`（2,673,604 B）。
- 残留根治点落在看守：开机先盖一次空帧（不依赖后台进程）、没连手机时开机头 120 秒每轮盖、之后每 30 秒盖；断开/暂停两轮确认后清屏再停后台；空帧带递增序号、帧文件永不删只覆盖；必须真的 playing 才投放。
- 两个插件共用这一个看守，装任一个即可同时管蓝牙与 CarLife；0.1.2 自动清掉 0.1.1 遗留的两个小看守与其进程，避免两套看守打架。

**本次更新了什么**
- 两个插件目录换成本体全套（含 daemon 与字形表），删除 `bt_watcher.sh` / `carlife_watcher.sh`；`hud-carlife-lyric` 刻意不带 `bt_hud_lyric.py`（蓝牙歌词只在蓝牙包）。
- `install.sh` 统一装 `hud_watcher.sh` 并落 `hud_rect_empty.bin`、`glyph36.gly`；`idboss/run.sh` 改为同步整套并只起统一看守；`idboss/manifest.json` 升 0.1.2、`match` 改 `hud_watcher.sh`、`guide` 改口径。
- 新增 `packages/IDBOSS-ID4-HUD蓝牙歌词-0.1.2.tar.gz`（4,811,973 B，sha256 `fe836c6cc3c89d713f3a9144a02a7029dc3fba237682d21d7c6445ce958bfca5`）与 `packages/IDBOSS-ID4-HUD-CarLife歌词-0.1.2.tar.gz`（4,807,466 B，sha256 `879e91b20c61b1dc6ae6f6048fd33c8e6587f59a106c3d790d3fb818d62b8b0f`），不覆盖 0.1.1。
- `index.json` 两条改 0.1.2 / file_url / sha256 / size / desc / function / risk / whats_new / guide；`packages/README.md`、`packages/CHECKSUMS.txt`、`base/catalog/plugins.tsv`、根 `README.md`、两份插件 README、`docs/插件清单.md`、`docs/插件能不能用总表.md`、`docs/车友安装指南.md`、`docs/已上架插件操作流程.md`、`docs/store-preview.html` 同步。
- 没做：本轮没有重启车机，没有做「锁车 10 分钟再上车」的整车复验；这条仍要实车走一遍才算完整验收。

**随车实测（2026-12-30，只读核对，未重启车机）：未通过**
- 车机 uptime 1783 秒时只读查：`hud_watcher.sh`(pid 5172)、`bt_hud_lyric.py`(pid 11722 父 5172)、`hud_daemon`(pid 3234) 在跑，`/state` 返回 `lyric:null`，文件哈希与仓库一致。
- 但日志每约 3 分钟出现一次 `watcher v5.8 start`，且 `播放中但 AR=failed → 受控重启 arcreator.service` 累计 32 次（每轮都写 `#1`，说明每轮都是新实例）。
- 机理：`install.sh` 往 `/vw/hmiroot.sh` 插了 `start_hud.sh` 与 `boot_hud.sh` 两行；AR 一重启，hmiroot 就重跑这两行，`start_hud.sh` 重置 daemon、`boot_hud.sh` 在 watcher 不在时再起一个 —— 于是「清屏 → 投放 → AR 又 failed → 再重启」循环，daemon pid 每轮都换，歌词实际没投上去，玻璃上留的是旧帧。这是「每次上车残留」的主因，空帧序号只是次要一层。
- 结论：0.1.2 只是「把车上现有本体回流」，不等于修好；`index.json` 的 `verify` 保持 `tested_not_verified`，文档里所有「已实车验证」已改回「随车实测未通过」。
- 未覆盖同名包：包内 README 是发布那一刻的版本（写着「实车跑通」）；实测状态以仓库 README 与 `index.json` 为准，下一版会把 `hmiroot` 插入逻辑改成幂等并修 AR failed 再来一次真实验收。

## 2026-12-30 天气插件 1.0.4（v10）：修「重启后还要十几秒」残留 + 修 boot 死后起不来

**问题**
- 1.0.3（v9）装车后「重启后还要十几秒才出天气」仍有残留，而且日志算不出准确耗时：开机早期车机 RTC 没校准，日志时间戳直接跳 `2025-12-02 02:34:39`，`date +%s` 也不单调，脚本里“前 120 秒快速窗口”和 cost 都算不准。
- 开机头 90 秒脚本每轮先查卡片状态、再查前景 App（各 5 秒超时）；安卓没起来时一轮白花约 10 秒才轮到“探入口”，实车从脚本启动到第一次真正补数隔了近 50 秒。
- 卡片有数据的保鲜分支固定死等 5 秒，`weatherTileInfos` 确实没有更新时间字段，但可以比内容。
- **boot 把锁遗传给 watch**：`exec 7>boot.lock` 加锁后直接 spawn watch，watch 继承 fd，锁跟着 watch 走；boot 一被杀锁不释放，新 boot 永远 `flock -n` 失败 —— “崩了自动就位”实际等于没有。看护还要 30 秒才查一次。

**解决了什么**
- 计时全换 `/proc/uptime` 单调秒，日志每行带 `[up=Xs]`，下次冷启动可直接量「Linux 起来 → 出数」几秒。
- 开机头 90 秒只探安卓入口：入口没起来 1 秒重试、curl 超时收到 2 秒，入口一露面立刻补数。
- 保鲜改为每秒比卡片内容、一变就回桌面，最多等 `WAIT_OPEN` 秒。
- boot spawn watch 时 `7>&-` 关掉继承的锁；看护 30 秒 → 5 秒。
- 实车验证（3001 / HCN1.1.153，未重启车机）：`kill` watch 后 boot 5 秒内拉起新实例，`boot.lock` 不再被 watch 持有；`check` 显示 `tile: status=available`；手动 `kick` 返回 `rc=0 cost=6s wait=max st0=available`（保鲜分支数据没变，等满 5 秒属预期）。

**本次更新了什么**
- `plugins/weather-card-keepalive/weather_kick.sh` 升 v10（上述五处），`manifest.json` / `build.json` 升 1.0.4 并同步 behavior 与哈希。
- 新增 `packages/IDBOSS-ID4-天气常驻卡片-1.0.4.tar.gz`（14,839 B，sha256 `0a4ebdb7fa7acf6841a0e469e201cad43e4f169b3210c8f5ecf3eb779863d1a3`），不覆盖 1.0.3。
- `index.json` 天气条目改 1.0.4 / file_url / sha256 / size / function / guide 验收 / note / whats_new；`packages/README.md`、`CHECKSUMS.txt`、`base/catalog/plugins.tsv`、插件 README 同步。
- 待办：v10 开机提速的确切秒数要等下一次真实冷启动看 `[up=Xs]`（本轮按用户要求没有重启车机）。

## 2026-12-30 底包 1.2（修「底包内容过期」）+ 全站文档口径统一

**问题**
- `packages/IDBOSS-ID4-1.1.zip` 是 12-29 07:46 打的，里面 `store.py` 31,761 B、`web/index.html` 60,725 B、`market.py` 8,315 B，全是旧版；线上 2.2.0 实际是 `store.py` 32,870 B / `index.html` 61,680 B / `market.py` 8,855 B。
- zip 里 `catalog/plugins.tsv` 停在 `hmi-plugin-catalog 2026-12-28`：只有 5 个插件，CarLife 写 14.0、天气 1.0.0、两个歌词 0.1.0，而且没有「底座更新」这条。车友拿它全新装车，商店是旧界面、清单是旧版本，还得再点一次底座更新。
- 文档口径三套：正文写 5 个插件、线上 `index.json` 是 6 个、下载区只列天气 1.0.1 与底座更新 1.0.2（实际已到 1.0.3 / 1.0.4）；准备清单没有 USB 扩展器，而安装过程必须 U 盘和键盘同时插。

**解决了什么**
- 重打底包 1.2：`store.py` / `web/index.html` / `market.py` 直接取 1.0.4 payload，与 `base/` 逐字节一致（sha `6161c6d5…` / `b200d55a…` / `92cf8027…`）；`catalog` 与线上 6 条对齐。
- 新增 `base/catalog/plugins.tsv` 作为清单源（以前只有 zip 里有，改不了也没人改）。
- README、packages/README、车友安装指南、已上架插件操作流程、插件清单、插件能不能用总表、实跑记录全部改口径：6 个插件、底包 1.2、天气 1.0.3、底座更新 1.0.4；1.1.zip 标旧版只留回退。
- 准备清单补 **USB 扩展器（Type-C 一转多 Hub，带 USB-A 母口）**，写清「先插 U 盘再插键盘，顺序反了偶发认不到盘」。
- 两个歌词 README 顶部加已知问题：0.1.1 包里歌词本体还是 `v6.2`，实车在跑的 `v6.8` + `hud_watcher v5.8` 未回流，0.1.2 待发。
- 删掉未跟踪的一次性包 `IDBOSS-ID4-底座更新重跑-1.0.3.tar.gz`。

**本次更新了什么**
- 新增 `packages/IDBOSS-ID4-1.2.zip`（64,566 B，sha256 `c916143bb94d70e54beaba3ba19917546cafb9d912a15378482937be95171f87`），不覆盖 1.1。
- 新增 `base/catalog/plugins.tsv`（`hmi-plugin-catalog 2026-12-30`，6 条，含底座更新 1.0.4）。
- `packages/CHECKSUMS.txt` 补记 1.2；`packages/README.md` 补天气 1.0.3/1.0.2、底座更新 1.0.4 三行与回退说明。
- 7 份文档改口径、2 份歌词 README 加已知问题；`index.json` 的 note（原写「只保留 4 个插件」）与 3 处 guide 里的底包名改到 1.2，插件版本无变化。
- 待办：各插件 `manifest.json` 内的「先装 1.1.zip」文字与 0.1.1 包内旧 `manifest` 需下次重打包时一并更新（本轮不动包，`CHECKSUMS.txt` 仍与实际包一致）。

## 2026-12-30 底座更新 1.0.4（修复补拉商店误用 python2）

**问题**
- 1.0.3 在车机上执行完杀掉旧商店后，如果加载器 2 秒内没来得及拉起，脚本会自己用 `/usr/bin/python` 补拉；车上这个是 python2 且没有 json 模块，启动直接报错退出，8091 会短暂打不开，直到加载器稍后重拉才恢复。

**解决了什么**
- 自启动补拉优先用车上自带的 `/data/idboss/py311/bin/python3`，不存在才回退系统 python。
- 商店页面/脚本仍沿用已经验证过的 2026-12-29.3 三件套，不改界面功能，只修自启动这一处。

**本次更新了什么**
- 新包 `IDBOSS-ID4-底座更新-1.0.4.tar.gz`（34,346 B，sha256 `20005d084bdde68088fa6d396be2995145e87c1584af119e5c3dfc987a54cda4`），不覆盖 1.0.3。
- `index.json` 中 selfupdate 升到 1.0.4 并更新 `whats_new`、包地址、sha256、大小与清单更新时间；`packages/CHECKSUMS.txt` 补记 1.0.3 / 1.0.4。

## 2026-12-29 底座更新 1.0.3（修复旧框架不执行）

**问题**
- 1.0.2 在旧版 IDBOSS 1.1.0 上安装后日志报 `sh: run.sh: No such file or directory`，底座更新一直「已启用 · 未运行」，8091 商店仍是旧页面，没有「↓ 更新」按钮。

**解决了什么**
- manifest 的 run 改为绝对路径 `sh /data/idboss/plugins/selfupdate/run.sh`，不再依赖启动器当前工作目录。
- 名称保持不变，仍为 `IDBOSS-ID4-底座更新-1.0.3.tar.gz` 新包，不覆盖 1.0.2。

**本次更新了什么**
- 装完点一次「启用」即可真正替换 `/data/idboss/web/index.html`、`store.py`、`market.py` 并重启商店。

# 更新日志

## 2026-12-29 — 商店本体升 2.2.0（底座更新 1.0.2）：车机上能看见「更新了什么」并一键更新

**问题**
- 商店界面只显示每个插件一句简介，车友在车机上点「更新」前不知道这版改了什么，升完也不知道自己升到了什么。
- 更新中心只写「当前界面 xxx · 右边从 GitHub 拉新版」，不显示远端有没有新版、是哪个版本，按钮也不提示该不该点。
- 结果：车友只能靠帖子追更新，商店做不到自助更新。

**修复（解决了什么）**
- `index.json` 每个插件新增 `whats_new`（一句人话的「本次更新了什么」）；`market.py` 合并远端时把它挂到已装插件上；界面插件行直接显示「本次更新 …」标签行，详情面板新增「本次更新了什么」章节。
- `store.py` 新增 `ui_check()`（只比版本、不下载不写盘）；`/api/uiinfo` 返回 `check.local / check.remote / check.updatable`；更新中心写清「当前界面 / 最新」并显示「有新版可更新 / 已是最新」，有新版的按钮改成「更新到 <版本>」并高亮。
- 商店 `VERSION` 2.1.0 → 2.2.0；界面版本标记 `2026-12-29.2` → `2026-12-29.3`。
- `market.py` 拉清单改「多线比对取最新」：gh-proxy / GitHub / jsDelivr 三条线都拉一遍，取 `meta.updated` 最新的那份——代理缓存旧清单时车友照样能看到新版（实测 raw 还是旧缓存、镜像已是新版，商店取到了新版）。
- 底座更新包加 `run_once`：车机上点「更新」装完 3 秒后自动跑一次新版（以前一次性脚本装完不跑，界面不会变），跑完自动重启商店；版本守卫仍是本机不旧就跳过。

**本次更新了什么（车友在车机上看得到）**
- 插件卡片多一行「本次更新 …」；点开详情有「本次更新了什么」。
- 更新中心一行看清「当前界面 / 最新」；有新版的按钮高亮成「更新到 xxxx」；「全部更新」可一次更新所有插件。
- 依旧不用 SSH / U 盘 / 文件管理，8091 页面上点按钮就能更新界面和插件。

**同步**
- `IDBOSS-ID4-底座更新-1.0.2.tar.gz`（34,295 B，sha256 `c2b188a41bbc414e6fd7d978e241fef9dc9a2574a10325233f404ea45933c95e`），内含新 `base/` 三件套（index.html / store.py / market.py），装完自动重启商店。
- `index.json`：selfupdate 升 1.0.1 并带 `whats_new`；6 个插件条目全部补 `whats_new`；`packages/CHECKSUMS.txt` 追加新包。

## 2026-12-29 — 天气常驻卡片升 1.0.1（v5）：修「出卡慢、数据越用越旧」

**问题**
- 卡片能自动出来但出得慢；出来之后温度/天气停在开机那次补到的值，越放越旧。
- 代码上的原因（v4）：①`boot()` 最多 30 轮、每轮 `nslookup`+`curl` 各带超时，最坏近 10 分钟才补第一次；②`watch()` 20 秒一轮、每轮都跑网络探测；③有数据后 `status=available` 一律跳过，永不刷新——原厂 15 分钟自动刷新被 `isGPSUAuthorized:false` 挡掉，数据只能冻在开机那一刻。

**修复**
- `boot` 最多 3 轮修网（约 10~40 秒）就去补数，媒体流量场景不再白等；`watch` 10 秒一轮、首轮立即查、网络体检 60 秒限频；`WAIT_OPEN` 6→5 秒。
- 新增「保鲜刷新」每 30 分钟一次（仅卡片可见且无前台 App 时做，`REFRESH=0` 可关）；补数与刷新耗时写日志（`cost=Ns`）。

**同步**
- `IDBOSS-ID4-天气常驻卡片-1.0.1.tar.gz`（11,362 B，sha256 `65d023ba265843b5fa5befca714bbce3986d5ef0ba83bf892798a93b9a6a4bf6`）；1.0.0 回退包保留。
- `index.json`（1.0.1 / status listed，待实车复验）、`CHECKSUMS.txt`、根 README、`plugins/README.md`、`packages/README.md`、插件 README 顶部三段式已同步。
- 新增 `docs/发布流程与写法.md` 并在根 README 索引登记：以后每次更新按「问题 / 解决了什么 / 本次更新了什么」写，并在同一次提交同步商店清单与包。

## 2026-12-29 — CarLife 全屏 V14 升 14.1：修复左上角原厂左栏时间/温度字印残留

- 根因：V14 的 `ovTick()` 一开头遇到 `/vw/carplay-fs/ovbar-v14.off` 就 return，而这台车上该文件存在；HMI 又不会把隐藏级联到左栏子节点、时钟每次刷新会把 `TextTime/Temperature` 等文字层重新显示，于是进入时藏一次之后没人再藏，左上角留下原厂左侧竖栏的半透明时间/温度字印。
- 修复：新增 `SnapLayoutAgentV14f`（`snap-layout-v3.5f.jar`，39,871 B，md5 `26d82df3815154b439f4c0c10d023904`）：在 HMI 线程每 120ms 重藏已记录的字层、每秒整树复查并重绘；`ovbar-v14.off` 只影响浮层逻辑，不再挡字印重藏。`run.sh`/`cleanup.sh` 改指向新 jar。
- 同步：`IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz`（56,240 B，sha256 `4515665f559b79aaf2170d29505d57969a3d3c719d74455d542557034a16c6b2`），删除 14.0 包；`index.json`、`packages/CHECKSUMS.txt`、根 README、插件/包/文档清单同步改 14.1。
- 未做：图标偏小与点进约 0.5 秒拉扯仍未修，根因是未改原厂 `viewhandler.jar`、纯运行时把 1354×666 画布拉到 1558×696；根治需静态补丁 jar（同行做法），等车机在线拉原厂 jar 再做。

## 2026-12-29 — HUD 蓝牙/CarLife歌词 0.1.1：修复没连手机前的旧歌词残留

- 根因：停 daemon 后复制旧空帧，帧序号未递增，探针按 seq 忽略空帧，最后一首歌词留在 AR-HUD；daemon 不在时也没人写新帧。
- 修复：`hud_common.sh` 增加递增序号空帧写入；看守启动/暂停/断开/停 daemon 都清屏；`start_hud.sh` 启动前清屏；蓝牙脚本在停止或 btapp 退出时主动推空歌词；蓝牙连着未播放、CarLife 连着未播放各清一次，不抢另一个正在播放的来源。
- 两个 HUD 歌词插件升到 0.1.1，重打商店包与完整源码包，更新 `index.json`、`CHECKSUMS.txt` 和文档；删除旧 0.1.0 包。

## 2026-12-28 — 补充到 29 篇：全车部位覆盖清单 + 低压供电与电源管理

- 新增《全车部位与配件覆盖清单》：按整车 18 层逐项标出已写、只读到状态、完全未读和下一轮只读采集顺序，明确“不是全车所有零件都写全”。
- 新增《低压供电与电源管理全解析》：写清 `PWR`、`CLAMP`、`NOTIF`、`VSTAT` 实际字段，说明只能看 15 号电/75 号电/S 端通断和电源状态，读不到 12 伏电池电压电流。
- 帖子总数从 27 篇增加到 29 篇；总目录和根 README 同步更新。

## 2026-12-28 — 扩充整车深度分析帖子到 27 篇（补齐整车采集、360/HUD 实拍、蓝牙 CarLife、接口传输）

- 新增 13 篇中文帖子，帖子总数从 14 篇增加到 27 篇：
  - 采集数据全景与字段索引、语音助手与语音控制、卫星定位与导航数据、车速行程保养与温度、座舱安卓系统与应用生态、显示窗口/UI 树/输入传感器、网络/WiFi/电话连接管理、音频系统与媒体播放、数据接口传输与探测结果、采集工具链/事件/日志、HUD 与 360 画面采集实测、CarLife 与手机互联、蓝牙连接与蓝牙歌词。
- 数据依据：本轮全车采集的 71 路实时流、234,414 条字段变化、37 份主机静态探测、14 份安卓转储、167 次接口探测、3,105 份触发快照、679 张全屏抓图、360 截图、HUD 抓屏、语音专采。
- 明确写出采集结果和边界：360 截图可用但含车牌不能外发；HUD 抓屏 RGB 全黑只有透明通道；红绿灯试验已删除；蓝牙播放项本次属于 CarLife 会话，蓝牙专属播放/歌词字段待补采。
- 《数据接口传输与探测结果全解析》追加两个全表：62 个原始接口段、167 次接口探测结果（只列端口/路径/状态码/字节，不贴返回正文）。
- 全部帖子标题继续以 `IDBOSS ID4` 开头、正文中文；总目录和根 README 同步更新；不写账号、密码、车架号、车牌、里程、年份、位置、曲目、联系人等隐私。

## 2026-12-28 — 新增整车深度分析帖子（14 篇，中文，标题统一带 IDBOSS ID4）

- 新增 `posts/` 目录与总目录 `posts/README.md`：整车接口总览、抬头显示、中控屏与座舱、组合仪表、全景影像与泊车、盲区与变道辅助、制动与刹车、灯光与灯带、转向灯与方向盘、空调与车身舒适、电池充电与续航、驾驶辅助与导航、蓝牙互联与多媒体、诊断接口与避坑指南。
- 每篇按“一句话结论、硬件与层级、原厂功能、已读数据、可开发能力、可行性、避坑、还缺什么”组织；全部中文，标题统一以 `IDBOSS ID4` 开头。
- 数据依据：本轮实车只读采集的字段/服务/端口、原厂界面包反编译资料、现有插件实车记录；严格区分已实车验证、已只读采到、仅确认服务存在、待验证、不可行。
- 隐私脱敏：不写账号、密码、车架号、车牌、里程、车辆年份、手机号、无线网物理地址、精确位置、播放曲目和个人路线。
- 根 README 增加帖子入口。

## 2026-12-28 — 全仓统一加车型 ID4：仓库/插件显示名/安装包文件名全部改为 IDBOSS ID4

- GitHub 仓库改名：`IDBOSS` → `IDBOSS-ID4`，`IDBOSS-dev` → `IDBOSS-ID4-dev`，`id4-carlife-fullscreen` → `IDBOSS-ID4-carlife-fullscreen`。
- 4 个插件显示名统一为：`IDBOSS ID4 CarLife 全屏 V14`、`IDBOSS ID4 天气常驻卡片`、`IDBOSS ID4 HUD 蓝牙歌词`、`IDBOSS ID4 HUD CarLife歌词`。
- 安装包/底座文件名同步改为中文帖子名：`IDBOSS-ID4-1.1.zip`、`IDBOSS-ID4-CarLife全屏V14-14.0.tar.gz`、`IDBOSS-ID4-天气常驻卡片-1.0.0.tar.gz`、`IDBOSS-ID4-HUD蓝牙歌词-0.1.0.tar.gz`、`IDBOSS-ID4-HUD-CarLife歌词-0.1.0.tar.gz`，完整源码包为 `...-完整源码.tar.gz`。
- `index.json` 仓库地址/下载地址/homepage、底座 `market.py` 默认清单地址、`catalog/plugins.tsv`、各 README/文档/包内 manifest 全部同步；包重打、哈希与 `CHECKSUMS.txt` 更新。

## 2026-12-28 — 底座补回关键脚本备份（hook.sh / addkey.sh）

- `packages/IDBOSS-ID4-1.1.zip` 增加 `scripts/hook.sh`（车机 `/data/lge/wlan/hook.sh` 备份，管 SSH `--serve` 与 ADB `--adb`）、`scripts/addkey.sh`、`scripts/README.md`；根目录原有 `addkey.sh`/`install`/`rollback` 不动。
- 仓库同步补 `scripts/addkey.sh`，`scripts/README.md` 写明这些关键文件不能删。
- 底座包重打：51,498 B，sha256 `51e0336fc644708b0f9efae3eb48e54d7fc8ec39b6bd50aa162a79c9c247d942`；`packages/README.md`、`packages/CHECKSUMS.txt`、`docs/车友安装指南.md`、包内说明同步更新。

## 2026-12-28 — CarLife 全屏只留 V14：旧全屏版本全部下架，V14 上架商店

- **删**：`carplay-carlife-fullscreen-v6`（V2.2/V2.8）和 `carlife-fullscreen`（上游 0.1.2）两条商店条目、对应 `packages/*.tar.gz` 与 `plugins/` 目录全部删除；底座 `IDBOSS-ID4-1.1.zip` 内 `catalog/plugins.tsv` 同步去掉这两条。
- **留 + 上架**：`carlife-fullscreen-v14` 14.0 —— 实车跑过、问题最少的一版（`snap-layout-v3.5.jar` 38,853 B md5 `92ce985a4e99604202a86dc5d589f1d5` + `watch.sh` v3.5 + `attach-loader.jar`，attach 进 HMI 改运行时布局）。两个已知小瑕疵按用户意思保留不修：进 CarLife 时左上角原厂半透明时间/温度字印、CarLife 图标偏小（点进到铺满约 0.5 秒并有一次拉扯）。
- **包与清单**：新包 `packages/IDBOSS-ID4-CarLife全屏V14-14.0.tar.gz`（54,937 B，sha256 `c5ebe43fa017fa60368a463b57958fcf960f0e7b22a1d6f6642f81ef1ff64924`，含补全的 V14 README：root/SSH/ADB、清旧版、在线与 SSH 手动安装、验收、停用卸载、避坑红线）；`index.json` 只留 4 条；`packages/CHECKSUMS.txt` 重算；`IDBOSS-ID4-1.1.zip` 重打（46,909 B，sha256 `ef5f661e927c4c5c49d1762f1f906718368681c29cd1d75002c2d01f9767e0c1`）；根 README、`plugins/README.md`、`packages/README.md`、`docs/` 同步改成 4 个插件。
- **验证状态照实**：V14 只 3001/HCN1.1.153/1560×700 实车跑过，未重复走完整验收测试；其它固件不要装。

## 2026-12-28 — 仓库大清理：只保留 5 个成功插件 + 全量文档/包更新

- **清理旧插件与旧包**：删除旧合并 `hud-lyric-sync`、其他 12 个未实车验证/未逐项验证的上架插件、8 个未上架验证档案、旧版包、`packages/unverified/`、`packages/hypercar/`、`scratch/`、旧拆解/方案文档。只保留：
  1. `carplay-carlife-fullscreen-v6`（统一收口到 V2.8，删 V2.2 jar/旧包/旧补丁文档）
  2. `carlife-fullscreen` 0.1.2（从包中补回完整插件源码目录）
  3. `weather-card-keepalive` 1.0.0
  4. `hud-bt-lyric` 0.1.0（补入 `install-py311.sh`）
  5. `hud-carlife-lyric` 0.1.0
- **每个插件文档写透**：5 个插件 README 与 manifest `guide` 统一写清适用车型/固件、验证状态、root/SSH/ADB 要求、其他前置依赖、包内每个文件/脚本用途、清旧版、商店与 SSH 手动安装步骤、验收命令、停用/卸载/回滚、避坑红线。
- **包与清单**：重新打包 5 个商店包（V2.8 全屏、CarLife 全屏 0.1.2、天气常驻 1.0.0、HUD 蓝牙歌词 0.1.0、HUD CarLife歌词 0.1.0）与 2 个 HUD 完整源码包；`IDBOSS-ID4-1.1.zip` 底座同步清理：`catalog/plugins.tsv` 只留 5 个，`install` 移除旧插件预登记，`store.py`/说明/车友安装说明移除旧插件内容；`index.json` 只留 5 条并更新 V2.8 文件名/哈希/大小；`packages/CHECKSUMS.txt` 重算；根 README、`plugins/README.md`、`packages/README.md`、`docs/` 总览同步更新。
- **验证状态照实**：全屏 V2.2、CarLife 全屏 0.1.2、天气卡片 1.0.0 已实车验证；V2.8 全屏按实车部署记录收起，包未单独复测；HUD 两个 0.1.0 拆分包的底层功能（蓝牙 v6.2 / CarLife 0.2.9）已实车验证，拆分包装/并存/锁车恢复链路待单独实车复验。

## 2026-12-28 — HUD 歌词拆成两个独立插件 0.1.0（IDBOSS ID4 HUD 蓝牙歌词 / IDBOSS ID4 HUD CarLife歌词）

- 按用户要求把原合并版拆成两个互相独立的商店插件，显示名均以 `IDBOSS` 开头，可单独装、也可同时启用：
  - `hud-bt-lyric` —「IDBOSS ID4 HUD 蓝牙歌词」：只管手机蓝牙连接/蓝牙媒体播放，`bt_watcher.sh` 看守；运行 daemon 时 `HUD_DISABLE_PLAYBACK=1` 关闭 CarLife 轮询。
  - `hud-carlife-lyric` —「IDBOSS ID4 HUD CarLife歌词」：只管 CarLife 连接车机播放，`carlife_watcher.sh` 看守；`HUD_DISABLE_PLAYBACK=0` 开启 CarLife 轮询。
- 两个看守各自独立锁/日志，一边断开时另一边活跃则保留 daemon；两边都空闲才清屏停后台清缓存；`run.sh` 只同步/重启本插件看守，清掉旧合并 `hud_watcher.sh`。
- 红绿灯倒计时保持移除：`HUD_CAPTURE=0`，不抓屏、不落截图、日志不写歌词正文。
- 蓝牙逐句同步（v6.2）与 CarLife 直读当前行（0.2.9）已实车验证；拆分包安装/共存/锁车后再上车整链路未单独实车验收。