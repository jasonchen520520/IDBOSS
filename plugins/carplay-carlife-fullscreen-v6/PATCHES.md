# PATCHES — v2.1 → V2.2 精确改动

对 Cc 的原包 `vw-id3-2995-carplay-fullscreen-v2.1` 做以下改动，即可得到本车
（ID.4 CROZZ / 3001 / HCN1.1.153 / 1560×700）实车 V2.2 版本。
文件路径以原包为准。第 1–7 处为 v6 适配，第 8 处为 V2.2 实车微调。

## 1. `src/daemon/src/carplay/plugin/snap/SnapLayoutAgentV4.java` — `healOnce()` 开头

本车未投屏时不再扫描全树（退出后卡 2–3 秒的直接原因）。

```java
private static void healOnce(String logPath) {
    if (!projFull) { hFails = 0; return; }   // 新增：空闲直接返回
    indexAll();
```

## 2. 同文件 `healOnce()` — 自愈判据（v6 删父容器硬判，V2.2 再改自适应+容差）

原判据要求 `ScreenArea_AppConnectDesktopMain` 也是 `x=0 / w=1560`；本车被 HMI 固定回
`140/1225`，导致永远判定未修好。v6 先删掉这一项；V2.2 再把「精确等于 1560」
改成「按实测宽度自适应 + ±4px 容差」，因为本车 stage 稳定在 1558，差 2px 仍会误判。

```java
Object st = node("ScreenAreaStage");
Object pa = node("ScreenArea_AppConnectDesktopMain");   // 仍取出，只写日志不判定
Object cv = node("Canvas");
Object sb = node("ScreenAreaMainBar");
int sw = st == null ? 1560 : num(call(st, "get_width"));
int w = (sw >= 1500) ? sw : 1560;
boolean ok = (st == null || Math.abs(num(call(st, "get_width")) - w) <= 4)
    && Math.abs(num(call(lf, "get_width")) - w) <= 4
    && (cv == null || Math.abs(num(call(cv, "get_width")) - w) <= 4)
    && (sb == null || !Boolean.TRUE.equals(call(sb, "is_visible")));
```

`pa` 仍取出并写入自愈日志（`parent=`），只不再参与判定。

## 3. 同文件 `factory()` 末尾

```java
// 旧：refresh(log); refreshLater(350);
// 新：
refresh(log);
```

退出时整屏重绘由 2 次降为 1 次。

## 4. 同文件 `hubx()` — 选择页遮挡

原实现：节点只认 `..._MYTAB_MAIN`，x = `area.width - view.width`。本车节点叫
`SMARTPHONEINTEGRATION_MYTAB_INIT`，且 area 与 view 同宽 → x=0 → 左边 55 px 压在侧栏下。

```java
Object v = node("ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_MAIN");
String vpath = "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_MAIN";
if (v == null) {
    v = node("ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_INIT");
    vpath = "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_INIT";
}
if (v == null) {
    v = node("SMARTPHONEINTEGRATION_MYTAB_INIT");
    vpath = "SMARTPHONEINTEGRATION_MYTAB_INIT";
}
...
int dock = 195;                       // 侧栏宽度，实测取 ScreenAreaMainBar
Object sb = node("ScreenAreaMainBar");
if (sb != null) { int dw = num(call(sb, "get_width")); if (dw > 0) dock = dw; }
int x = forcedX >= 0 ? forcedX : dock - num(call(area, "get_x"));
if (x < 0) x = 0;
set(vpath, x, 0, vw, vh, log);
```

效果：`195 - 140 = 55`，内容左缘落到侧栏右缘，标题完整可见，右端留 140 px。

## 5. `files/watch.sh` — surface 名

```sh
# 旧：SURFACES=${SURFACES:-appconnect,carlife,baiducarlife}
# 新：
SURFACES=${SURFACES:-19,17,appconnect,carlife,baiducarlife}
```

本车投屏面是纯数字 `19`（CarLife/CarPlay）、`17`；不加这两个，巡检永远不触发。

## 6. 同文件 — 退出后补刷次数

```sh
HUBFIX_BURST=${HUBFIX_BURST:-1}   # 旧值 3
```

## 7. 同文件 — 周期性强制重排间隔

```sh
ENFORCE_EVERY=${ENFORCE_EVERY:-1500}   # 旧值 560（约 56 s 一次，投屏中会周期闪）
```

## 8. V2.2 — `full()` 几何自适应，不再写死 1560×700

旧版把所有控件硬设成 `1560,700`。本车 HMI 自己在右侧留 2px（stage=1558）、
顶部下拉菜单要留 1–2px；硬取满就是和 HMI 抢像素，画面抖动/拉伸的来源。
改为取实测宽度、上下各让 gap：

```java
int sw0 = num(call(stage, "get_width"));
int w = (sw0 >= 1500) ? sw0 : 1558;
int ph = 700 - 2 * gap;
set("ScreenAreaStage", 0, 0, w, 700 - gap, log);
set("APPCONNECTDESKTOP_MAIN", 0, 0, w, 700 - gap, log);
set("ScreenArea_AppConnectDesktopMain", 0, 0, w, 700 - gap, log);
set("ScreenArea_AppConnectDesktopAnimatedBackground", 0, 0, w, 700 - gap, log);
set("Canvas", 0, gap, w, ph, log);
set("Canvas_Container", 0, gap, w, ph, log);
set("CanvasMask", 0, gap, w, ph, log);
set("CARPLAY_MAIN", 0, gap, w, ph, log);
set("CARPLAY_MAIN/Background", 0, 0, w, ph, log);
set("CARPLAY_MAIN/Canvas", 0, 0, w, ph, log);
set("Carplay_Blackscreen", 0, gap, w, ph, log);
set("CARLIFE_MAIN", 0, gap, w, ph, log);
set("Carlife_Blackscreen", 0, gap, w, ph, log);
```

## 编译与上车

```sh
# JDK8，源码只 import java.*（全省反射），无需 HMI jar
javac -encoding UTF-8 -source 8 -target 8 -d out $(find src -name 'SnapLayoutAgentV4.java')
# MANIFEST 必须有：Agent-Class: carplay.plugin.snap.SnapLayoutAgentV4
jar cfm snap-layout-v2.2.jar manifest.txt -C out .
# 产物 sha256
# 1d2e31284b122d4dc9ba2fc2576a0b328af5387c669af0a6ccf2d7d9a5f4adf9
```

换 jar 后**必须重启车机**（新 JVM）才会加载；同 JVM 内不能热替换已加载的 agent 类。
