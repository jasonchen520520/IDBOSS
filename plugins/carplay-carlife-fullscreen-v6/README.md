# CarPlay / CarLife 全屏 V2.2（ID.4 CROZZ · 3001 · HCN1.1.153）

## 状态：✅ 已实车验证 —— 投屏流畅、排版正常，更新完毕

- **IDBoss 商店在线安装（推荐）**：商店「仓库」→「同步目录」→ 找到本插件 →「在线安装」→ 回插件页点「启用」。安装包为 [`../../packages/carplay-carlife-fullscreen-v6-2.2.tar.gz`](../../packages/carplay-carlife-fullscreen-v6-2.2.tar.gz)（sha256 `690433eccc584018fa5962dbf6c3bd47d17463abf57ff8ed01105775486e6bb6`）。
- 手动部署旧包仍保留：[`../../packages/carplay-carlife-fullscreen-2.2.tar.gz`](../../packages/carplay-carlife-fullscreen-2.2.tar.gz)，包内 `carplay-fs/` 对应 `/vw/carplay-fs/`。

车机：ID.4 CROZZ，MEB Gen1 / ICAS3，固件 3001，HMI skin `HCN1.1.153`，屏 1560×700。
CarLife 与 CarPlay（原厂无入口）共用这一套 App-Connect 全屏注入。

> **V2.2 公告**：本次在 v6 基础上做了实车二次微调，CarLife 投屏铺满后不再抖动、
> 不再拉伸错位，进出流畅。结构与核心代码仍出自车友 **Cc** 的 v2.1 原包，
> 本版只是共同打磨到 ID.4 实车可用，致谢 Cc 无私放出整套实现。

## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/carplay-carlife-fullscreen-v6-2.2.tar.gz`](../../packages/carplay-carlife-fullscreen-v6-2.2.tar.gz)（2.2，54 KB，SHA-256：`690433eccc584018fa5962dbf6c3bd47d17463abf57ff8ed01105775486e6bb6`；手动旧包 `carplay-carlife-fullscreen-2.2.tar.gz` 仅保留给 `/vw/carplay-fs` 手动部署对照）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；车机 ID.4 CROZZ / 3001 / HCN1.1.153 / 屏 1560×700；**不要和 `carlife-fullscreen` 或旧 `carplay-fullscreen` 同时启用**；状态 ✅ 已实车验证。
- **能不能用 / 坑**：✅ 能用；不要和 `carlife-fullscreen`/旧 `carplay-fullscreen` 同时开；原厂无 CarPlay 入口，安卓机走不了 CarPlay；只适配 3001/HCN1.1.153 屏 1560×700。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「CarPlay / CarLife 全屏 V2.2」→「在线安装」→ 回插件页点「启用」。
- **离线安装**：下载 `carplay-carlife-fullscreen-v6-2.2.tar.gz` 到手机 → 商店「上传插件包」安装；手动旧包部署按下方说明放 `/vw/carplay-fs/`。
- **验收**：连接 CarPlay 或 CarLife，投屏内容铺满 1560×700、无侧栏和拉伸变形；连续进出投屏 3 次不抖动、不卡 2～3 秒；断开后正常回原车界面。
- **回滚**：商店插件页点「卸载」或先「停用」；手动旧包按本页下方还原说明删除注入并恢复备份。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

## 出处与致谢

- 结构、Java Agent、外部巡检、factory 还原全部来自车友 **Cc** 的
  `vw-id3-2995-carplay-fullscreen-v2.1`（ID.3 / 2995 / HCN1.1.134）。
- 感谢 Cc 无私放出整套实现，本版与 Cc 共同优化到 ID.4 / 3001 实车可用；
  核心思路与代码版权仍归 Cc。
- 本插件改动人：jasonchen520520（IDBOSS）。禁止商用，刷机风险自负（见根目录 `DISCLAIMER.md`）。

## 版本沿革

| 版本 | 来源 | 做了什么 |
| --- | --- | --- |
| v2.1 | Cc（ID.3/2995） | 原始全屏注入实现 |
| v6 | IDBOSS 适配 ID.4/3001 | 修 4 个实车问题：持续卡顿、退出卡 2–3s、选择页左压 55px、56s 周期闪 |
| **V2.2** | IDBOSS 实车微调 | 宽度自适应（不再写死 1560）、自愈 ±4px 容差、顶部/右侧各让 2px，消除抖动与拉伸变形 |

## 与本仓库旧条目的关系

`plugins/carplay-fullscreen`（0.1.0，元宝结构壳，旧版归档）已由本条目接替，不再维护；`plugins/carlife-fullscreen` 现在有独立实车验证包（元宝上游 0.1.2），**与本插件二选一启用，不要同时开**。

## 本车与 Cc 那台的差异（不照抄参数的原因）

| 项 | Cc 的 ID.3(2995) | 本车 ID.4(3001) |
| --- | --- | --- |
| 投屏 surface 名 | `carlife` / `baiducarlife` | **纯数字** `19`（CarLife/CarPlay）、`17` |
| App-Connect 容器 | `ScreenArea_AppConnectDesktopMain 0,0,1365,700` | **140,0,1225,700** |
| 选择页分页节点 | `SMARTPHONEINTEGRATION_MYTAB_MAIN` | **`SMARTPHONEINTEGRATION_MYTAB_INIT`** |
| stage 稳定宽度 | 1560 | **1558**（HMI 自己留 2px） |

照抄上述任何一条都会「装了但没反应」或「越修越歪」，所以 watch.sh 的 `SURFACES` 必须带 `19,17`。

## V2.2 修掉的问题（在 v6 基础上）

1. **投屏抖动 / 反复重排**：v6 仍按写死 1560 判宽度，本车 stage 稳定在 1558，
   差 2px 永远判「没修好」，每 0.4s 整屏重排一次。改为按实测宽度自适应、
   自愈判据留 ±4px 容差，不再和 HMI 死磕这 2px。
2. **右侧/顶部被抢像素导致的拉伸变形**：不再硬取满 1560×700，顶部给下拉菜单留 1–2px、
   右侧随 HMI 留 2px（`ph=700-2*gap`、宽度取实测 `sw0`，兜底 1558），
   停止与 HMI 抢像素，画面不再被拉歪。
3. 沿用 v6 的：空闲不扫全树、退出只刷一次、选择页 `_INIT` 左对齐 55px、周期重排 1500 间隔。

精确改动见同目录 `PATCHES.md`（可直接对 Cc 原包复现）。

## 文件构成（装到车机 `/vw/carplay-fs/`）

| 文件 | 说明 |
| --- | --- |
| `attach-loader.jar` | 官方原包，负责 attach 进 HMI JVM |
| `snap-layout-v2.2.jar` | 本版 agent（sha256 `1d2e31284b122d4dc9ba2fc2576a0b328af5387c669af0a6ccf2d7d9a5f4adf9`） |
| `watch.sh` | 外部巡检（`SURFACES=19,17,…`、`HUBFIX_BURST=1`、`ENFORCE_EVERY=1500`） |
| `install_hook.sh` | 往 `hmiroot.sh` 插开机钩子，幂等 |
| `rollback.sh` | 一键回退 |
| `tree-dump.jar` | 只读抓节点树（排障用） |

## 安装

```sh
# 1) 文件放进 /vw/carplay-fs/ 并 chmod +x *.sh
# 2) 插钩子（幂等）
sh /vw/carplay-fs/install_hook.sh
# 3) 启动巡检（重启 HMI 时钩子会自动拉起）
nohup setsid /vw/carplay-fs/watch.sh </dev/null >/dev/null 2>&1 &
```

**必须重启一次车机（HMI）才会加载新 agent。** 本车 `vw-hmi.service` 是
`FailureAction=reboot-immediate`，`systemctl stop/restart` 会直接触发整车重启；
请熄火重上电或长按车机电源键，不要用 stop 命令。

## 回滚

```sh
sh /vw/carplay-fs/rollback.sh   # 停巡检、删钩子
```

回退后重启车机即恢复原厂行为。原厂 JAR 未被修改。

## 仍未做

- CarPlay 入口：原厂 App-Connect 只有 Baidu CarLife，安卓机走不了 CarPlay（与全屏无关）。
- 选择页若 HMI 再次把它拉回 140，只会回到「左 55 px 被压」旧态，不会弄坏别的。
