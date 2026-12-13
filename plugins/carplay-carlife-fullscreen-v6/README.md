# CarPlay / CarLife 全屏 v6（ID.4 CROZZ · 3001 · HCN1.1.153）

## 状态：✅ 已装车运行，修复项待本次重启后复验

车机：ID.4 CROZZ，MEB Gen1 / ICAS3，固件 3001，HMI skin `HCN1.1.153`，屏 1560×700。
CarLife 与 CarPlay（原厂无入口）共用这一套 App-Connect 全屏注入。

## 出处与致谢

- 结构、Java Agent、外部巡检、factory 还原全部来自车友 **Cc** 的
  `vw-id3-2995-carplay-fullscreen-v2.1`（ID.3 / 2995 / HCN1.1.134）。
- 感谢 Cc 无私放出整套实现，本版只是把它适配到 ID.4 / 3001 并修掉实车暴露的卡顿与遮挡，
  核心思路与代码版权仍归 Cc。
- 本插件改动人：jasonchen520520（IDBOSS）。禁止商用，刷机风险自负（见根目录 `DISCLAIMER.md`）。

## 与本仓库旧条目的关系

`plugins/carplay-fullscreen`（0.1.0，元宝结构壳）与 `plugins/carlife-fullscreen`（只有说明、无包）
**都由本条目接替**。那两个目录只保留跳转说明，不再维护。

## 本车与 Cc 那台的差异（不照抄参数的原因）

| 项 | Cc 的 ID.3(2995) | 本车 ID.4(3001) |
| --- | --- | --- |
| 投屏 surface 名 | `carlife` / `baiducarlife` | **纯数字** `19`（CarLife/CarPlay）、`17` |
| App-Connect 容器 | `ScreenArea_AppConnectDesktopMain 0,0,1365,700` | **140,0,1225,700** |
| 选择页分页节点 | `SMARTPHONEINTEGRATION_MYTAB_MAIN` | **`SMARTPHONEINTEGRATION_MYTAB_INIT`** |

照抄上述任何一条都会「装了但没反应」或「越修越歪」，所以 watch.sh 的 `SURFACES` 必须带 `19,17`。

## 本版修复的 4 个实测问题

1. **投屏中持续卡顿**：`healOnce()` 原先要求 `ScreenArea_AppConnectDesktopMain` 也是 0/1560，
   本车被 HMI 固定回 140/1225 → 判定永远「没修好」，每 0.4 s 整屏重排一次。
   改为只判 `ScreenAreaStage / CARLIFE_MAIN / Canvas` 与侧栏可见性，父容器宽度只记日志。
2. **退出后点其他界面卡 2–3 秒**：`factory()` 末尾多一次 `refreshLater(350)` 整屏重绘已删；
   `healOnce()` 空闲（未投屏）直接返回，不再做全树反射扫描；`HUBFIX_BURST` 3 → 1。
3. **App-Connect 选择页左边被侧栏压掉 55 px**（“App-Connect”只剩“-Connect”）：
   `hubx()` 原按「容器宽 − 视图宽」右对齐，本车两者同宽算出 x=0；且节点名对不上（本车 `_INIT`）。
   现兼容 `_INIT`，并把内容左缘对齐到侧栏右缘（`dock(195) - area.x(140) = 55`）。
4. **投屏中每 56 s 强制重排一次**：`ENFORCE_EVERY` 560 → 1500（约 150 s），减少周期性闪一下。

精确改动见同目录 `PATCHES.md`（可直接对 Cc 原包复现）。

## 文件构成（装到车机 `/vw/carplay-fs/`）

| 文件 | 说明 |
| --- | --- |
| `attach-loader.jar` | 官方原包，负责 attach 进 HMI JVM |
| `snap-layout-v6.jar` | 本版 agent（sha256 `ba44621e311db159def65306f8d1ab8102e0f31ac6d930b4e64a86ff37466b39`） |
| `watch.sh` | 外部巡检（`SURFACES=19,17,…`、`HUBFIX_BURST=1`、`ENFORCE_EVERY=1500`） |
| `install_hook.sh` | 往 `hmiroot.sh` 插开机钩子，幂等 |
| `rollback.sh` | 一键回退 |
| `tree-dump.jar` | 只读抓节点树（排障用） |

## 安装

```sh
# 1) 六个文件放进 /vw/carplay-fs/ 并 chmod +x *.sh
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
