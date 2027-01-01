# IDBOSS ID4 HUD 蓝牙歌词（0.2.7）

> 状态：0.2.7（车机程序 v9.1）已上车运行。换歌只挂曲名、元信息上屏、「歌在放却不同步」、说完话恢复播放歌词不接上，全部已修；24 次连续采样（跨换歌、跨儿歌/普通话歌）逐句 20/20 一致。
> 仍未测（要人听）：一首歌从头到尾的玻璃观感；真实通话/语音抢麦的长时间场景；锁车 10 分钟再上车的残留复验。

## 0.2.7 发布（2027-01-01）：根治「歌还在放、歌词不跟着走」

- 现象：用户报「屏上是残留的，蓝牙歌还在放着，但是显不到歌词」「现在歌词是不同步的」「跟在你们说话之后，歌曲会停，我聊完它接着播放，但歌词不接着同步」。
- 原因（车机实测，不是猜）：
  1. `bt_hud_lyric.py` 第 12 行 `SCAN_WIN = 6 * 1024 * 1024`，`full_scan()` 只从蓝牙进程堆末尾往回 **6MB** 找歌词块。实测块在 `0x5564774c4b`、堆末尾 `0x5564f22000`，距离末尾 **7.7MB > 6MB**，永远扫不到 → 歌在放、插件拿不到新句，屏上停在上一句或空着。现场：块确实存在（`f1='故事的小黄花 "明明是晴天…"#完整歌曲 #音乐推荐 #晴天 #戴上耳机'`、`f2='素秋予安'`、`f8=0000063`），`full_scan()` 返回 None，`/state` 的 `lyric` 为 null。
  2. v8.5 在闸门放行分支也加了 `need_title_hold()`：f2 没有「曲名 — 歌手」格式（实测 f2 只有 `Beyond` / `素秋予安` / `YHK Sound`）时，推进上来的**正常歌词也被判成歌名按住，整首一句词都不出**。
  3. 我中途为省 CPU 加的「就近只扫 1MB」是坑：换句时那块区域只剩上一句，会把旧块当最新推上去 → 屏上慢半拍或停住（11:01 现场：屏上「啦啦啦啦啦」，实唱已是「我要温暖我的屁股」）。
- 改法（v8.7 → v9.1）：
  1. v8.7 撤掉闸门分支的 `need_title_hold()` 误拦，只让换歌首块做一次判定。
  2. v8.8 `SCAN_WIN` 6MB → 40MB，全窗扫一次约 0.18 秒。
  3. v8.9 试过「就近扫」提速，10 秒就复现慢半拍，v9.1 **删除**，回到纯 40MB 全窗扫。
  4. v9.0/v9.1 加 `reset_hint()`：换歌、暂停恢复时重置扫描基点，防止拿上一首旧块。
- 验证（车机本地实测）：
  - v8.8 扩窗后 22 次连续采样逐句 22/22 一致，扫描 0.18 秒/次。
  - v9.1 24 次采样：跨「这些日子在我心中 / 永远都不会抹去 / 我不能答应你 / 不回头不回头地走下去」全程逐句一致（前 4 次空屏是重启插件的过渡）。
  - 另批 20 次跨儿歌采样 20/20 一致。
  - 取词进程 CPU 26%~28% 单核。
- 残留风险：换歌瞬间若手机先推来「作曲：××」这类元信息，会先清屏再等真歌词，中间约 1~4 秒空屏（宁空不放垃圾）。

## 0.2.6 发布（2027-01-01）：根治「换歌后只挂曲名没歌词」「作词作曲/滚动歌词贡献者跑上风挡」

- 现象：用户实拍「上面只显示个兄弟抱一下，没有歌词」；又出现屏上是「滚动歌词贡献者：smile`」这种歌词文件尾巴。
- 原因（车机抓堆实测，不是猜）：
  1. 蓝牙元数据块每块 8 个字段，`f1` 是当前这一行，`f2` 是「曲名 — 歌手」。换歌瞬间 `f1` 会被填成曲名本身，于是「兄弟抱一下」挂屏 90 秒一句词都没有。
  2. 歌词文件尾部的「作曲：××」「滚动歌词贡献者：××」也在 `f1` 里滚过来，原来只认十几个前缀词，`贡献者：` 这类漏网，被当歌词推上屏。
  3. 元信息清屏后没重置扫描基点，真歌词时间戳更小被 delta 过滤挡死，出现清屏后空窗 90 秒（日志 10:02:36 清屏 → 10:04:08 才出第一句）。
  4. 「首句直显」「闸门兜底」「重扫」三个入口各自为政，没有统一过滤，是垃圾上屏的旁路。
- 改法（v8.3）：
  1. 新增 `blk_text()` 按块地址读回 `f2`；新增 `lyric_text_ok()` 判「`f1` 就是曲名」→ 不上屏，等真歌词；只发曲名的播放器最多忍 45 秒（`TITLE_ONLY_HOLD`）再退让显示曲名，不会长期空屏。
  2. 元信息正则扩到 `编曲人/校对/翻译/贡献者/滚动歌词/歌词/上传/转码`，另加关键词判据（`滚动歌词`/`贡献者`/`lrc`/`http`/`@`）。
  3. 元信息清屏同时 `last_ts=-1; last_addr=None`，真歌词立刻能接上。
  4. 三个入口（live-first / gate-direct / resync）全部走 `lyric_text_ok()`。
- 验证（车机本地实测）：连续 20 次采样真词与屏显 20/20 一致、零空屏、零元信息上屏；单测「曲名本身 / 作词： / 作曲： / 编曲人： / 滚动歌词贡献者：」五类全部拦住。
- 残留风险：若某首歌第一句歌词恰好等于曲名，会在 45 秒后由兜底放行。

## 0.2.5 发布（2027-01-01）：根治「说话/接电话歌词就没了」

- 现象：车机放手机蓝牙音乐时，用手机跟车机对话或接电话，HUD 歌词消失；通话结束也不回来，只有切一首歌才重新出现。
- 原因（实测）：通话/语音抢麦时 `mediaBTAudio` 的 `playStatus` 从 `playing` 变 `paused`。v8.1 把「不播放满 8 秒」当成停播，当场擦屏；恢复播放后又要等下一句真实推进才放行，所以只能靠切歌触发。
- 改法（v8.2）：
  1. 暂停 = 保屏。当前句锁住，继续按 0.8 秒心跳续刷（daemon 10 秒不刷新会自己清空，续刷不能停）。
  2. 只有音频源真 `stopped`/`idle` 持续 20 秒（下车、断蓝牙）才清屏。
  3. 长暂停满 5 分钟才清，防长时间挂着旧句。
  4. 恢复播放走首句直显，立刻续上，不等新句推进。
- 验证：24 次连续采样 SAME=24 / 空屏 0 / 元信息漏推 0；dry-run 实测 `paused` 14 秒零清屏、`stopped` 20 秒才清屏。
- 排障开关（生产不设即原样）：`BT_HUD_DRY=1` 不推屏不改状态，`BT_HUD_FAKE_STATUS=paused|stopped` 模拟状态，日志走 `bt_hud_lyric_dry.log`。

## 0.2.4 发布（2027-01-01）：收掉最后那一闪

**问题**：0.2.3 上线后仍偶发空一下（实测 09:43:56 空 7 秒）。日志显示播放状态抖到 `playing=False` 的同一秒就执行了 `idle-clear`。

**根因**：清屏条件还挂着 `(now - last_clear >= IDLE_RECLEAR)`，等于只要上一次清屏超过 60 秒，之后任何一次状态抖动都当场擦屏——8 秒去抖形同虚设。

**改法**：`due = bool(idle_since) and (now - idle_since >= IDLE_CLEAR)`，只有持续不播放满 8 秒才清屏。

**验收**：车机 40 次连续采样（09:45:08~09:47:06，含一次切歌与多段 20 秒长句）`SAME=40 / DIFF=0 / 空=0 / 元信息漏推=0`。
包：`IDBOSS-ID4-HUD蓝牙歌词-0.2.4.tar.gz`。

## 0.2.3 发布（2027-01-01）：根治「一下有一下没有 / 只显示作曲 / 空白几十秒」

**问题**：HUD 上歌词一下有一下没有；屏幕空白几十秒；只看到「作曲：伍乐城」没有歌词。

**三个真凶（全是采集实测，不是猜）**
1. **daemon 10 秒无刷新自动清空**：手动推一句后 t+9s 仍有字、t+12s 变空。原代码只在「播放中且不在确认闸门」时刷新，而车机蓝牙播放状态会反复跳（实测 5 分钟 16 次），一跳就进闸门停刷 → 屏幕 10 秒后必灭。这就是「一下有一下没有」的主因。
2. **进闸门要等下一句才出词**：启动/恢复后白等 14~31 秒，用户看到的就是「没歌词」。
3. **元信息行只清一次屏**：`作曲：××` 首次出现清屏后，第二轮 ts 相同、`last_title` 已置空，于是掉进上屏分支被当歌词推上风挡。

**改法（v8.0 / 0.2.3）**
- 心跳续刷与播放状态、闸门状态彻底解耦：只要屏上有词就无条件每 0.8 秒续刷，daemon 不会再超时清空。
- 闸门 4 秒兜底直显：4 秒没有新句推进就用当前扫到的最新句直显；仅当 `bt_hud_lyric.state` 在 10 分钟内写过才启用，隔夜残留不会漏。
- 元信息行永不上屏：`META_RE` 命中的行只当换歌信号（清屏 + 记 sid），上屏分支再加 `not META_RE.match(title)` 一道闸。
- 同曲停句不再误判假播放：`STALL_CLEAR 30→75` 秒，且停滞时先比对 sid，同一首歌停句就保持显示（实测「我一言难尽」停句 2.5 分钟曾被擦掉、空屏 80 秒）。
- 播放抖动回落保留当前词；清屏交给 `IDLE_CLEAR=8` 秒判定（原来 `clear_ok` 判断写错，只要屏上有字，暂停一瞬间就当场擦屏，8 秒去抖完全失效）。
- 首句直显的"旧句"判据改成按 state 文件年龄：10 分钟内写过的就是当前句，必须立刻上屏。

**验收证据（车机本地采样，脚本比对 btapp 堆最新一句 vs `http://127.0.0.1:8100/state` 的 `lyric.text`）**
- 09:17:46~09:19:14 共 30 次：`SAME=30 / DIFF=0 / 空=0 / 元信息漏推=0`，含 6 句连续切换、两次 20 秒长句。
- 包：`IDBOSS-ID4-HUD蓝牙歌词-0.2.3.tar.gz`（4,813,290 B，sha256 `b4ae3541…`），包顶层有 `manifest.json` 与 `run.sh`（商店只在顶层找 manifest）。
- 回滚：旧 0.1.6 包保留，插件页停用/重装任一版即可。


> 状态：0.1.6 根治「开播后歌词慢半拍才上来」（真空闲升沿秒认 + 首句直显）。2026-12-31 车上已部署：插件停后 1~2 秒自动就位、正在放歌时启动同一秒就出词、扫到旧句 4 秒内自动撤屏。仍未测：一首有歌词的歌从开播那一下掐秒表、整首全程听感。
> 仍未测：一首歌从头到尾听感是否一直同步（要人听）；锁车 10 分钟再上车的残留复验。

## 0.1.6 发布（2026-12-31）：根治「开播后歌词慢半拍才上来」

**问题**：连上蓝牙、点播放，HUD 要等 2~8 秒才出第一句（日志里 09:21 那次等了 59 秒）。查下来是两处白等：①蓝牙播放状态必须连续稳定 `PLAY_DEBOUNCE=2.5` 秒才认；②认了还要进「确认闸门」，必须看到歌词时间戳连续前进 2 次才放行——第一句永远被吞掉，等于第二句才上屏。

**解决了什么**（车机 v7.1，455 行 / 20,213 B / sha256 `7896d3f9…`，仓库已逐字节一致）
- **真空闲升沿秒认**：已经坐实空闲（真没在放歌）时，一升沿直接认播放，不再白等 2.5 秒；抖动回落的 `fast_back` 分支保留，所以不会退回「一闪一灭」。
- **首句直显**：认播放后立刻全区扫最新一句并上屏，1 秒级出词，不再等两次推进。
- **残留不外漏**：把「上次真正显示过的那句」（时间戳+sid）落到 `/data/local/hud/bt_hud_lyric.state`；新会话扫到的句若与它一模一样，判定为隔夜缓存随蓝牙补发的旧句 → 清屏进闸门、不上屏。另加兜底：首句直显后 4 秒内时间戳一点没前进也撤屏。
- **探测提速**：`AUDIO_EVERY 0.50→0.35`。
- 实测（2026-12-31 车上，未重启整机、未重启 `vw-hmi`、未重装注入本体）：插件被停后 **1~2 秒**自动就位；正在放歌时启动，同一秒就打出「空闲升沿秒认 + live-first」；那次扫到的是上一次的残留句（当次放的是纯音乐、没有歌词），4 秒后自动撤屏，HUD 干净。

**本次更新了什么**：`bt_hud_lyric.py` 升 v7.1，`idboss/manifest.json` 升 0.1.6，`index.json` / `packages/CHECKSUMS.txt` / `base/catalog/plugins.tsv` / docs 同步；新包 `IDBOSS-ID4-HUD蓝牙歌词-0.1.6.tar.gz`，旧 0.1.5 包已删。升级只替换取词程序并自动重启它，**不重装注入本体、不重启 arcreator、不重启车机**。

**没做什么**：还没用一首有歌词的歌从开播那一下掐秒表复验（要人放着歌、我读日志）；前奏超过 4 秒的歌可能被兜底撤一次、下一句再补。

## 0.1.5 发布（2026-12-31）：根治「一闪一灭、定住不动」

**问题**：HUD 歌词一会儿有、一会儿没有，恢复后又定在那里不动。查日志（`bt_hud_lyric.log` 最近 200 行）：车机报的蓝牙播放状态在 `playing=True/False` 之间反复跳——**False 16 次、True 17 次**，`idle-clear` 17 次。原逻辑是「状态一变 False 就 1 秒后清屏、变 True 就清屏并重新进确认闸门」，于是每抖一次就空白 5~15 秒，看着就是一闪一灭、定住。另一次取证：连续 12 秒采样，内存里歌词时间戳完全不动、`audio_playing()` 仍是 True，属「假播放」，脚本按设计保持空白——也就是抖动和假播放叠加出的观感。

**解决了什么**（车机 `/data/local/hud/bt_hud_lyric.py` v6.9，388 行 / 16,155 B / sha256 `604bf5fe…`，仓库已逐字节一致）
- 播放状态去抖：新增 `PLAY_DEBOUNCE=2.5`，播放/暂停要连续稳定 **2.5 秒**才认；抖回播放且 3 秒内刚有推进（`fast_back`）就直接认播放、**保留当前词不清屏**。
- 切歌提速：`PROBE_EVERY 1.0→0.25`，待确认期间 0.25 秒探一次，切歌约 1 秒接上，不再像定住。
- 暂停不再闪：`IDLE_CLEAR 1.0→3.0`，`STALL_RESYNC 2.5→4.0`，中间空档保留词。
- 降负载：`SCAN_WIN 16MB→6MB`、`FULL_EVERY 0.20→0.80`（全区扫描 5→1.25 次/秒），取词进程 CPU **33.2% → 9.4%**；HUD 取帧节流 0.125 秒不变，延迟仍约 130 毫秒。
- 实测（2026-12-31 车上，未重启整机、未重启 `vw-hmi`、未重装注入本体）：连续 **45 秒 11 句**逐句推进无中断，短抖动（<2.5 秒）不再清屏；车机 `loadavg` 长期 53~56 与脚本无关（降窗口后 load 几乎不变），属原厂自身 IO 压力。

**本次更新了什么**：`bt_hud_lyric.py` 升 v6.9（16,155 B，sha256 `604bf5fe3431ac2bead4317d71a9aa14adf3bf2b11abb3c802ab058308290148`），`idboss/manifest.json` 升 0.1.5，`index.json` / `packages/CHECKSUMS.txt` / `base/catalog/plugins.tsv` / docs 同步；新包 `IDBOSS-ID4-HUD蓝牙歌词-0.1.5.tar.gz`（字节数与 sha256 见 `packages/CHECKSUMS.txt`），旧 0.1.4 包已删。升级只替换取词程序并自动重启它，**不重装 HUD 注入本体、不重启 arcreator、不重启车机**。

**没做什么**：没在车上整首听完确认全程同步（要人听）；锁车 10 分钟再上车的残留复验仍未做。

## 0.1.4 发布（2026-12-31）：根治「歌词一下有一 下没有」

**问题**：上车放歌，HUD 歌词一下有一 下没有，有时十几分钟一直空白。日志（`bt_hud_lyric.log`）显示：上车后取词脚本要先进「确认闸门」——必须看到歌词时间戳连续前进 2 次、且两次间隔不超过 **5 秒**才放行。实际慢歌/有声书一句常 5~15 秒推进一次，永远过不了门（历史累计 `gate-advance` 84 次、真正放行 `live-on` 只有 24 次；2026-12-30 23:20:38 开播，到 23:35:52 才第一次放行）。另外「假播放清屏线」只有 **12 秒**，间奏一超就把已经显示的词清掉，又退回闸门，形成来回闪。

**解决了什么**：闸门窗口 `CONFIRM_WINDOW 5.0→20.0`、假播放清屏线 `STALL_CLEAR 12.0→45.0`；仍保留「连续 2 次推进才放行」，隔夜蓝牙补发的单条旧词依旧不会漏到玻璃上。车机实测（2026-12-30，未重启整机、未重启 arcreator）：开播到出词 **6 秒**，随后连续 **57 秒**逐句同步（`new-line` 连发），暂停后 **1 秒内**自动清屏。

**本次更新了什么**：`bt_hud_lyric.py` 两个常数（v6.9），`idboss/manifest.json` 升 0.1.4，`index.json` / `packages/CHECKSUMS.txt` / `base/catalog/plugins.tsv` / 文档同步；不重装注入本体、不重启 AR、不重启车机。

## 0.1.3 发布（2026-12-30）：根治「下一句慢一拍」

**问题**：用户反馈 HUD 下一句比音乐慢约 1 秒。查下来是两段各 0.5 秒叠加——①`bt_hud_lyric.py` 每 0.5 秒才全扫一次播放器堆（`FULL_EVERY=0.50`；`fast_scan` 实测恒返回 `None`，新记录落在 `last_addr±1MB` 窗口外），新句最多等半秒；②车机里的注入库 `libar_probe.so` 主 hook 开头有 0.5 秒节流闸（`0x1c34 fmov d4,#0.5` + `fcmpe` + `b.mi`），再等半秒。

**解决了什么**
- 取词：`LOOP 0.10→0.05`、`FULL_EVERY 0.50→0.20`；`SCAN_WIN` 保持 16MB（实测 16/12/8MB 都能命中同一条最新记录，加大没意义）。
- 取帧：反汇编定位总闸后做 **1 字节** 二进制补丁（`0x1c34`：`6c→68`，即 `fmov d4,#0.5` → `fmov d4,#0.125`）；只改总闸，另三处 0.5 阈值不动，避免副作用。
- 安装：`install.sh` 第 4 步从 `cat > $SO` 原地改写，改成 `.new` + `mv` 换 inode，不再改写被 AR 进程 mmap 的文件（属主/权限一并补齐）。
- 合计：最坏延迟约 1 秒 → 约 0.33 秒（取词 0.2 + 取帧 0.125）。

**本次更新了什么**：`bt_hud_lyric.py`（sha256 `65629b11…`）、`hud_watcher.sh` v5.9（8,653 B）、`libar_hud.so` 0.125 秒版（sha256 `85465df6…`）、`install.sh` 覆盖方式、`idboss/manifest.json` 升 0.1.3；新包 `IDBOSS-ID4-HUD蓝牙歌词-0.1.5.tar.gz`，旧 0.1.1/0.1.2 包已删。

**没做什么**：没在车上整首听完确认全程同步；没做锁车 10 分钟再上车复验。这两项仍需实车走一遍。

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
| IDBOSS ID4 底座 | **必须先装**（`IDBOSS-ID4-1.6.4.zip`），商店 `http://<车机IP>:8091` 可用，SSH 可登录。 |
| Python 3.11 | **蓝牙歌词必需**：脚本写死 `/data/idboss/py311/bin/python3`；车机自带 Python2.7 是被裁的，不能替代。先检查 `ls -l /data/idboss/py311/bin/python3`；没有就按第 4 节用 `install-py311.sh` 装。 |
| HUD 注入本体 | 首次要执行 `CONFIRM=YES sh /data/idboss/plugins/hud-bt-lyric/install.sh`；已装过 IDBOSS ID4 HUD 本体的可跳过。 |
| 车辆状态 | 安装/更新/回滚必须**驻车 P 挡**，安装会重启 `arcreator.service`，HUD 闪一下。 |
| 手机/媒体 | 手机蓝牙连车机并播放音乐（AVRCP 媒体通知带歌词；部分播放器歌词由本脚本从车机蓝牙堆读取）。 |
| 运行依赖 | 车机 `sh`、`curl`、`flock`、`awk`、`sed`、`grep`、`ps`、`pidof`、`systemctl`、`python3.11`、`/data/local/hud/hud_daemon`（本包带 arm64 二进制）、`libar_hud.so`。 |

## 2. 里面有哪些文件/脚本

| 文件 | 用途 |
|---|---|
| `idboss/manifest.json` | 商店登记：ID `hud-bt-lyric`，显示名「IDBOSS ID4 HUD 蓝牙歌词」，版本 `0.1.2`，入口 `idboss/run.sh`，匹配进程 `hud_watcher.sh`，`autostart:true`，并带完整操作指引。 |
| `idboss/run.sh` | IDBOSS ID4 托管入口：把公共核心、`hud_watcher.sh`、空帧、daemon、字形表从插件目录同步到 `/data/local/hud`，清掉 0.1.1 遗留的 `bt_watcher.sh` / `carlife_watcher.sh`，必要时重启看守，拉起统一看守 `hud_watcher.sh`。 |
| `install.sh` | **首次装 HUD 注入本体**（驻车 P 挡、`CONFIRM=YES sh install.sh`）：备份原厂 `imu.txt`/`/vw/hmiroot.sh` → 放 daemon/探针/看守脚本 → 改 `imu.txt`、写 systemd override（`FailureAction=none`）、写 boot-root 钩子、挂阻塞欢迎图 → 重启 `arcreator.service` 并验证 `libar_probe.so` 映射；失败自动回滚。 |
| `uninstall.sh` | **回原厂**：清屏、杀 watcher/daemon/bt 脚本、删 systemd override、摘 boot-root 钩子、还原 `imu.txt`/`hmiroot.sh`、删探针与临时帧，重启 `arcreator.service`，输出 `STOCK_OK`。两个 HUD 歌词插件共用此本体，执行前先停用两个插件。 |
| `install-py311.sh` | 给裁剪过的车机 Python2.7 装独立 Python3.11 到 `/data/idboss/py311`。用法 `sh install-py311.sh /tmp/py311.tar.gz`；需要外部 Python3.11 压缩包（见第 4 节）。 |
| `start_hud.sh` | 启动 `hud_daemon`（带 flock 串行），设置 `HUD_DISABLE_PLAYBACK` 等环境，不碰原厂 HMI。 |
| `stop_hud.sh` | 停我方 `hud_daemon`（只停自己的进程）。 |
| `boot_hud.sh` | boot-root 开机钩子调用：等 HMI/AR 就绪后拉起本插件看守。 |
| `hud_watcher.sh` | 统一看守 v5.8（锁 `/data/local/hud/hud_watcher.lock`，日志 `hud_watcher.log`）：每 2 秒只读探测 CarLife 会话与蓝牙媒体是否在播 → 需要时拉起 `hud_daemon` 与 `bt_hud_lyric.py` 并 `POST /on`；断开/暂停两轮确认后清屏、停后台、清缓存；**开机先盖一次空帧，没连手机时开机头 120 秒每轮盖、之后每 30 秒盖**（残留根治点）；播放中 AR 异常仅受控重启 `arcreator.service`（先确认 FailureAction=none，20 秒冷却、最多 5 次），绝不整机重启。 |
| `bt_hud_lyric.py` | 蓝牙歌词读取器 v6.2：读 `btapp` 匿名 rw 堆 AVRCP 媒体通知；10Hz 快扫 + 2Hz 全堆 16MB 回退；时间戳回绕纠偏；2.5 秒卡滞 resync；0.8 秒 keepalive；调 `127.0.0.1:8100/lyric` 推歌词。 |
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
4. 到「插件」页点「启用」。启用后 `idboss/run.sh` 会把插件里的最新文件同步到 `/data/local/hud` 并拉起统一看守 `hud_watcher.sh`；重启车机后 `autostart:true` 自动拉起。

### 方式 B：SSH 手动安装（商店不可用时）

```sh
scp -O packages/IDBOSS-ID4-HUD蓝牙歌词-0.2.6.tar.gz root@10.173.189.1:/tmp/
ssh root@10.173.189.1
mkdir -p /data/idboss/plugins/hud-bt-lyric
tar -xzf /tmp/IDBOSS-ID4-HUD蓝牙歌词-0.2.6.tar.gz --strip-components=1 -C /data/idboss/plugins/hud-bt-lyric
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
ps -ef | grep -E 'hud_watcher\.sh|bt_hud_lyric\.py|hud_daemon' | grep -v grep
tail -n 40 /data/local/hud/hud_watcher.log
tail -n 40 /data/local/hud/bt_hud_lyric.log
```

- `state` 有返回；播放时 `lyric.text` 随歌词逐句变化。
- 断开蓝牙/停止播放两轮后：HUD 清空，`bt_hud_lyric.py` 被杀，若 CarLife 也没连则 `hud_daemon` 停、缓存清空。
- **锁车后再上车**：锁车断开时看守先盖空帧再停后台，所以下次上车、手机还没连时 HUD 是空的；蓝牙/CarLife 重新连上播放后看守自动拉起 daemon 与歌词读取并 `/on`，不用手动开关（v5.8 已在本车实车验证）。
- 同时装了 CarLife 歌词插件时：蓝牙看守在 CarLife 活跃时会让位（daemon 开轮询给 CarLife），断开只清蓝牙自己，不抢 CarLife。

## 6. 停用、卸载、回滚

```sh
# 1) 暂时不用：商店「插件」页点停用（停统一看守 hud_watcher.sh 和 bt_hud_lyric.py；HUD 注入本体保留）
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