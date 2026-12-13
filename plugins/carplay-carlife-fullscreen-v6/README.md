# CarPlay / CarLife 全屏 V2.2（ID.4 CROZZ · 3001 · HCN1.1.153）

## 状态：✅ 实车验证通过 · CarLife 投屏流畅、无拉伸变形 · 更新完毕

车机：ID.4 CROZZ，MEB Gen1 / ICAS3，固件 3001，HMI skin `HCN1.1.153`，屏 1560×700。
CarLife 与 CarPlay（原厂无入口）共用这一套 App-Connect 全屏注入。

**V2.2 为本车实车定稿：CarLife 投屏铺满、排版不再拉伸错位，拖动/切页流畅，退出正常还原。**

## 出处与致谢（共同优化）

- 结构、Java Agent、外部巡检、factory 还原全部来自车友 **Cc** 的
  `vw-id3-2995-carplay-fullscreen-v2.1`（ID.3 / 2995 / HCN1.1.134）。
- **感谢 Cc 无私放出整套实现，这是整套方案的底子。** 本版是在 Cc 原包基础上
  适配 ID.4 / 3001、修掉实车暴露的卡顿、遮挡与 CarLife 变形，属双方共同优化；
  核心思路与原始代码版权仍归 Cc。
- 本插件适配与改动人：jasonchen520520（IDBOSS）。禁止商用，刷机风险自负（见根目录 `DISCLAIMER.md`）。

## V2.2 本次在 v6 基础上的实车微调

v6 已修掉卡顿与选择页遮挡；V2.2 把 CarLife 投屏的**变形/抖动**最后收尾：

1. **几何自适应，不再写死 1560**：`full()` 按 `ScreenAreaStage` 实测宽度取目标宽
   （本车 HMI 收敛在 1558，差 2 px），宽度随实测走，不再跟 HMI 争这 2 px——
   之前硬比 1560，每 0.4 s 判定「没修好」整屏重排，就是抖动和拉扯的来源。
2. **顶部让出手势条**：高度取 `700 - 2×gap`、Stage 高 `700 - gap`，给 HMI 下拉
   手势条留 1–2 px，不再顶满 700 打架。
3. **自愈判据加 ±4 px 容差**：`healOnce()` 按容差比对宽度，1558 不再误判为未修好；
   黑屏/无视频态（`NoVideo_Container` 可见）直接跳过，不做无效重排。
4. 父容器 `ScreenArea_AppConnectDesktopMain` 宽度只记日志、不参与修好判定
   （本车被 HMI 固定在 140/1225，不参与判定才不会反复触发）。

逐行改动见同目录 `PATCHES.md`（v2.1→v6 七处），V2.2 微调条目附在末尾。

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

## v6 已修的 4 个实测问题（V2.2 沿用）

1. **投屏中持续卡顿**：`healOnce()` 原先要求 `ScreenArea_AppConnectDesktopMain` 也是 0/1560，
   本车被 HMI 固定回 140/1225 → 判定永远「没修好」，每 0.4 s 整屏重排一次。
   改为只判 `ScreenAreaStage / CARLIFE_MAIN / Canvas` 与侧栏可见性，父容器宽度只记日志。
2. **退出后点其他界面卡 2–3 秒**：`factory()` 末尾多一次 `refreshLater(350)` 整屏重绘已删；
   `healOnce()` 空闲（未投屏）直接返回，不再做全树反射扫描；`HUBFIX_BURST` 3 → 1。
3. **App-Connect 选择页左边被侧栏压掉 55 px**（“App-Connect”只剩“-Connect”）：
   `hubx()` 原按「容器宽 − 视图宽」右对齐，本车两者同宽算出 x=0；且节点名对不上（本车 `_INIT`）。
   现兼容 `_INIT`，并把内容左缘对齐到侧栏右缘（`dock(195) - area.x(140) = 55`）。
4. **投屏中每 56 s 强制重排一次**：`ENFORCE_EVERY` 560 → 1500（约 150 s），减少周期性闪一下。

## 文件构成（装到车机 `/vw/carplay-fs/`）

| 文件 | 说明 |
| --- | --- |
| `attach-loader.jar` | 官方原包，负责 attach 进 HMI JVM |
| `snap-layout-agent.jar` | V2.2 agent（本仓库不发布二进制，以实车 `/vw/carplay-fs/` 实装为准，编译见 PATCHES） |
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
