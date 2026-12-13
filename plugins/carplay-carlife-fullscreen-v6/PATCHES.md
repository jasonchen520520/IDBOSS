# PATCHES — v2.1 → v6 精确改动

对 Cc 的原包 `vw-id3-2995-carplay-fullscreen-v2.1` 做以下 7 处改动，即可得到本车（ID.4 CROZZ / 3001 / HCN1.1.153 / 1560×700）实车版本。
文件路径以原包为准。

## 1. `src/daemon/src/carplay/plugin/snap/SnapLayoutAgentV4.java` — `healOnce()` 开头

本车未投屏时不再扫描全树（退出后卡 2–3 秒的直接原因）。

```java
private static void healOnce(String logPath) {
    if (!projFull) { hFails = 0; return; }   // 新增
    indexAll();
```

## 2. 同文件 `healOnce()` — 自愈判据

原判据要求 `ScreenArea_AppConnectDesktopMain` 也是 `x=0 / w=1560`；本车被 HMI 固定回
`140/1225`，导致永远判定未修好、每 0.4 s 整屏重排。

```java
// 删：
&& (pa == null || (num(call(pa, "get_x")) == 0 && num(call(pa, "get_width")) == w))
```

保留：

```java
boolean ok = (st == null || num(call(st, "get_width")) == w)
    && num(call(lf, "get_width")) == w
    && (cv == null || num(call(cv, "get_width")) == w)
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

## 编译与上车

```sh
# JDK8，源码只 import java.*（全省反射），无需 HMI jar
javac -encoding UTF-8 -d out $(find src -name '*.java')
# MANIFEST 必须有：Agent-Class: carplay.plugin.snap.SnapLayoutAgentV4
jar cfm snap-layout-v6.jar manifest.txt -C out .
# 产物 sha256
# ba44621e311db159def65306f8d1ab8102e0f31ac6d930b4e64a86ff37466b39
```

换 jar 后**必须重启车机**（新 JVM）才会加载；同 JVM 内不能热替换已加载的 agent 类。
