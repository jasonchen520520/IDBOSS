# IDBOSS HUD 歌词·CarLife

> **🚫 未上架 IDBOSS 商店：还没通过实车验证，商店「同步目录」搜不到，不要给车友装；本页只留档，等实车逐项验证通过后才上架。**

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。


## 未上架验证档案（仅内部复验，不提供车友安装）

- **安装包**：[`../../packages/unverified/hud-lyric-cl-0.2.0.tar.gz`](../../packages/unverified/hud-lyric-cl-0.2.0.tar.gz)（0.2.0，14 KB，SHA-256：`06aaa8d8e74a33f85debb05f49f62bebf492e8e90616fa43e156ba403e7aecb2`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；**必须先装 HUD 注入底座 [`hud-inject-1.0.tar.gz`](../../packages/hud-inject-1.0.tar.gz)**；自动识别 CarLife/蓝牙/CarPlay 音源，歌词依赖本地 LRC 时间轴；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；CarLife 歌词无公开资料，上车第一步必须 `python3 lyric_core.py --src cl --discover 30` 找音源字段；没对应 LRC 不会逐句同步；红绿灯倒计时数据源未确认。
- **上架状态**：🚫 未上架 IDBOSS 商店（`index.json` 和底座目录都不收录）；本页只留验证记录，不给车友装。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/hud-lyric-cl/` 后 `idboss start hud-lyric-cl`。
- **验收**：先确认 HUD 注入库已挂上；CarLife 连接后必须先跑 `python3 lyric_core.py --src cl --discover 30` 找音源字段；播放时 HUD 两行歌词同步，收到红绿灯数据时右上角显示倒计时；25 秒内容不变应自动清屏。
- **回滚**：商店插件页点「卸载」；或 `idboss stop hud-lyric-cl && idboss off hud-lyric-cl`，再删 `/data/idboss/plugins/hud-lyric-cl`；要恢复原厂 HUD 再执行 `sh /tmp/hud-base/restore.sh`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

百度 CarLife 连接时把歌词画到 AR-HUD，两行显示。

## 这个插件的差别

CarLife 这条路**完全没有公开资料**，车友没做、网上也没有现成字段。
插件内置 4 个候选端点（`49252` 音频管理、`49533` 手机集成、`43600`/`43610` CarLife 常见端口），全都不中就靠 `--discover` 找。
**这个插件上车第一件事必须是 `--discover 30`**，边放歌边看哪个字段在变。


## 我们优化了什么（对照车友 id4-carplay-hud-lyrics 原版）

| # | 优化项 | 原版情况 |
|---|---|---|
| 1 | 两行显示：主行当前句（亮白），副行上一句（淡 150） | 原版只有一行，逐句覆盖 |
| 2 | 坐标系按 GL 左下原点自动翻转（y = 780-(y+h)） | 原版靠手调 region_y 试位置 |
| 3 | 数据源自适应：候选端点逐个试，谁返回歌词用谁 | 原版写死 49533 一个接口 |
| 4 | `--discover` 一键扫描，列出正在变化的字段 | 原版没有排查工具 |
| 5 | 纯字块 + 四向描边，不铺黑底，原厂车速/导航不被盖 | 原版同样不铺底（一致） |
| 6 | 25 秒内容不变自动清屏（静态歌名/纯音乐不留在 HUD 上） | 原版也是 25 秒 |
| 7 | Python 实现，改一行就生效，不用交叉编译 | 原版要 ARM64 编译 |

## 没有实车测试

- 没有在车上跑过，`/dev/shm/hud_rect.bin` 是否被实车注入库读取，未验证。
- 本机只验证了：渲染、帧格式（HUDR 20 字节/条、y 翻转）、1088 个矩形、21.7KB 一帧。
- 上车第一步必须先跑 `--discover`，确认这台车该连接方式下歌词字段在哪。


## 用法

```sh
sh run.sh                                   # 后台起服务
python3 lyric_core.py --src cl --discover 30 # 上车先扫一遍，找歌词字段
python3 lyric_core.py --src cl               # 前台跑，看日志
```

帧写到 `/dev/shm/hud_rect.bin`，停掉服务即恢复原厂 HUD。
