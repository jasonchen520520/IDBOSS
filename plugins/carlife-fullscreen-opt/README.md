# IDBOSS CarLife 全屏 v0.1.3-opt（性能修正版）

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。


进入 CarLife 后隐藏侧栏、画面铺满整块屏幕，退出自动还原。不改原厂文件。

## 谁的版本、改了什么

| 项 | 内容 |
| --- | --- |
| 原始插件与作者 | 元宝（GitHub: `YuanBao-806`），上游仓库 `vw-id-headunit-lab/AGL-Apps-Public` |
| 基准版本 | carlife-fullscreen **0.1.2**（tag `carlife-fullscreen-v0.1.2`） |
| 本版改动人 | **jasonchen520520（IDBOSS）** |
| 本版号 | 0.1.3-opt |
| 许可 | 跟随上游 GPL-3.0 |

只改了轮询节奏这一处，其余代码与 0.1.2 完全一致（固件 SHA 校验、注入方式、还原逻辑、启动脚本、attach-loader 全部原样）。`attach-loader.jar` 直接用官方原包，不重编。

## 为什么要改

0.1.2 的 `monitorLoop` 在字节码里是固定 300 毫秒巡检一次：

```
20: ldc2_w  #400   // long 300l
23: invokestatic   // Thread.sleep:(J)V
```

巡检跑在界面主线程（`de.vw.mib` 的 eventDispatcher）上，反射遍历整棵控件树。300 毫秒一次等于每秒 3.3 次全树遍历，界面线程被占满，实车表现就是**开启全屏后整车机卡顿**。

作者 0.1.0 原本是自适应的：

```
14: ldc2_w  #175   // long 300l    等待 CarLife 出现时
20: ldc2_w  #177   // long 1500l   平时
```

0.1.1 加固件校验、0.1.2 修启动类路径，功能变强了，但巡检间隔被固定成 300。**这是新版引入的性能回归，不是老问题。**

## 本版怎么改

```java
long pause = (pendingSince != 0 && !applied) ? 300L : 1500L;
Thread.sleep(pause);
```

- 平时：1.5 秒巡检一次
- 已发现 CarLife、在等 500 毫秒稳定窗口：降到 0.3 秒，保证点开 CarLife 1 秒内铺满
- 额外把 `pendingSince` 加 `volatile`，让主线程能可靠看到界面线程写入的等待状态

## 实测对比（本地假 HMI 环境，同一台机器）

| 版本 | 12 秒内界面线程巡检次数 | 平均间隔 |
| --- | --- | --- |
| 官方 0.1.2 | **41 次** | 0.29 秒 |
| 本版 0.1.3-opt | **9 次** | 1.33 秒 |

界面线程负载降到约 **1/4.5**。

功能未退化：作者自带 `tests/java/AgentHarness` 全过（三种分辨率全屏几何、精确还原、注入失败回滚、monitor 重复启动幂等、未知固件拒绝），且 monitor 启动后 **1 秒内**完成全屏，证明等待期的 300ms 快扫仍然生效。

## 怎么构建

```sh
JDK8=/path/to/jdk8 sh build.sh
```

脚本会自己取上游 0.1.2 源码、改包名为 v013、换成自适应节奏、用 JDK8 编译（class major 52，与车机一致）、从官方包取固件清单资源、校字节码常量、再跑作者测试。全程无需手动准备素材。

## 怎么装

```sh
cp /data/plugins/carlife-fullscreen/payload/carlife-agent.jar \
   /data/plugins/carlife-fullscreen/payload/carlife-agent.jar.bak-0.1.2
cp <本包>/payload/carlife-agent.jar /data/plugins/carlife-fullscreen/payload/carlife-agent.jar
sh /data/idboss/compat.sh --force
/data/idboss/idboss restart carlife-fullscreen
```

**必须重启 HMI 或整机**：旧 agent 已在 HMI 的 JVM 里加载过，不重启 JVM 就还在跑旧类。

回滚：把 `.bak-0.1.2` 拷回去，重启 HMI 即回到官方 0.1.2。

## 校验和与核对方法

```
attach-loader.jar  f7faac16fd4556be4588e2eb7a7cb45c573ce82c91125cd6b3b8348e0c89f23a
carlife-agent.jar  b6095af5a82b3aa556980833327cddee2093b7e4f8b78d041904f2a0e319b305
carlife-fullscreen-0.1.3-opt.tar.gz  fb80f50ca36d1900c335f9004f7e7ce7c1341d8aa309d468677237b2f0e2f8f2
```

前两项是随附成品包里的 jar。自己跑 build.sh 重建时 **jar 的 SHA 会不同**（jar 里 zip 记录带打包时间戳），但类内容一致。核对以两项为准：

1. `javap -p -c` 看 `monitorLoop` 里同时存在 `long 300l` 与 `long 1500l`
2. 作者自带 `AgentHarness` 测试输出 `Agent geometry, rollback, lifecycle and pinned firmware checks OK`

## 验证状态（如实说）

- 已做：JDK8 编译、字节码核对、作者自带测试全过、巡检频率量化对比、build.sh 端到端跑通
- **未做：实车验证**。本版没动注入、几何计算和还原逻辑，但“开全屏不卡”的最终结论要在车上跑一遍才算数

## 固件范围

沿用 0.1.2：2961 / 2978 / 2995 / 3001 的指定 HMI 版本，按原厂 HMI 包 SHA-256 核验，不匹配直接拒绝注入。
