# HMI BootGuard RC4 与三个增强模块：接法、注入点、校验、防护逻辑

来源：`github.com/jackyyc/HMI-BootGuard-S2995-RC4`（公开源码快照，无 LICENSE 文件）。
本文只做**结构与机制记录**，不含其代码，供我们自己评估是否移植到一汽 3001（HCN1.1.153）时参考。
读的版本：`src/*.go`、`bridge/GridBridge.java`、`assets.py`、`pack.py`、`release/SHA256SUMS`。

---

## 一、BootGuard 是什么东西

名字是作者自己起的（"开机守卫"），跟英特尔的 Intel Boot Guard 没有任何关系，纯同名。

一句话：**它是给"改过原厂车机界面"的车装的一副保险**。因为这类改动一旦写坏，车机开不了机，人进不去系统删文件，只能拖去修。

它做的事只有两件：
1. **每次开机决定要不要把增强模块挂上去**，挂了就记账，等着被确认；
2. **如果这次挂上去没确认成功（重启了、JVM 崩了、看门狗停了），下次开机就不挂了**，让车机按原厂样子起。

它本身不修车机，也不改回你弄坏的东西——只保证"坏一次，下次绕开"。

---

## 二、三个模块分别是什么

| 模块 | 文件 | 用户在屏幕上看到什么 |
| --- | --- | --- |
| **A2** | `A2.jar` | CarLife 全屏：投屏画面铺满 1558×696 左右满屏，不是原来的窗口 |
| **Grid 0.1.1** | `id6x-grid-s2995.jar` + `grid-bridge.jar` + `bundles.grid.properties` + `runHMI.grid.sh` | 中控"应用"菜单换成网格/磁贴式卡片布局 |
| **Seat 0.2.0** | `seat-mode-agent.jar` | 座椅五区快捷：主副驾前后、靠背、腰托这些做成屏上能点的按钮（原厂屏上只能调加热） |

**Seat 不能单独开**，它是跟着 Grid 一起加载的（同一套 javaagent 参数里带上），配置走 `-Dseatmode.conf`，日志写 `/tmp/seat-mode-agent.log`。

### 版本与哈希指纹（作者发布版，用于比对）

```
A2.jar                    dd2dfa025cfd59e0a3a4ffb994a847aefaba06ffde3072abc65e6cdd9fe9950e
id6x-grid-s2995.jar       b2d4ee7ccd41cf6d385498d7b2fd3bd5efe3ebe6126bb7a6ce91f5eaed05bc00
grid-bridge.jar           fad1f31351714feae14f90ac06447a1faf4c3b27a0626eee903a0e8764082637
seat-mode-agent.jar       831bfa4726294f90f0f711efa41152a534e32304f1f1d5809c65ac89f7e29640
runHMI.grid.sh            30986f130d7ed36b2ce2439b35f0011bfd7e14be7714ad3310a28f11bcb39205
bundles.grid.properties   ef7f275003a1a557194afcbe620aeef51562eb9ae6adcf32d2c6ebc266c6b3f5
bundles.properties(原厂)  810994aecdbf736df4df18913bbdec2a2d77f544f1990b99429afa823a6812f9
runHMI.sh(原厂)           d9c466c9824625ac9620064a52b27a36726d1f7a401a67b6e94f29ab88a8e111
viewhandler.jar(原厂)     9bd5764fabe2cf79e5193f2dd39c38954f6170a8f016c229c133e2b8165a1ce1
hmiroot.sh(原厂)          6b65a6e45d7eb079775f9db81c800d1796e5afd553e5c4b27bd2053b7a0addff
改写后入口                fbc8e488757f572dcb9ba07ffa32425f6de35226be56e892aa68db8ee7bac5f3
```

**注意**：只给了发布版 jar 的哈希，**三个 jar 本体一个都没放出来**。所以这套东西我们拿不到成品，只能看机制。

---

## 三、注入点全图

### 3.1 关键路径

```
/vw/hmiroot.sh                              入口脚本（inode 358, uid/gid 0, 0755, SMACK hmi::sub）
/vw/hmi/runHMI.sh                           原厂 JVM 启动脚本（只读分区，用 bind 挂）
/vw/hmi/config/bundles.properties           OSGi bundle 清单
/vw/hmi/Resources/skin1/viewhandler.jar     CarLife 窗口/皮肤处理（uid/gid 8100, 0664）
/data/hmi-bg-rc3/                           它自己的数据区（0700, root）
  ├─ guard                                  守卫主程序
  ├─ A2.jar                                 全屏用 jar
  ├─ state                                  状态文件，内容 "STATE <A2hash> <boot_id>"
  ├─ modules                                当前模式：grid / a2 / both / off（0600）
  ├─ entry.orig / entry.next                原厂 / 改写后入口备份
  └─ grid/
       ├─ runHMI.sh                         改写过的启动脚本（bind 到 /vw/hmi/runHMI.sh）
       ├─ grid-bridge.jar                   JVM agent（Premain-Class: id6x.bridge.GridBridge）
       ├─ id6x-grid-s2995.jar               菜单本体（BundleActivator: id6x.grid.GridBundle）
       ├─ seat-mode-agent.jar               座椅
       └─ bundles.properties                改写后的清单（多一条 80 号 bundle）
```

### 3.2 注入点一：入口脚本 `/vw/hmiroot.sh`（in-place 改写，同 inode）

原文件里有一行 `\t/vw/hmi/runHMI.sh 2>&1`，在它**前面**插入两段：

```sh
( /data/hmi-bg-rc3/guard prime </dev/null 2>/dev/null & ) | ( IFS= read -r -t 8 _ || : )
( /data/hmi-bg-rc3/guard vote  </dev/null 2>/dev/null & ) | ( IFS= read -r -t 3 v && [ "$v" = "<A2的sha256>" ] ) && \
    /bin/mount -o bind /data/hmi-bg-rc3/A2.jar /vw/hmi/Resources/skin1/viewhandler.jar || :
```

两段的作用：
- `prime`：预热，最多等 8 秒，超时也继续（`|| :` 兜底）；
- `vote`：**只有 3 秒内回复的内容正好等于 A2 的 sha256，才执行 bind**。不回复、回复错、超时，一律走 `|| :`，什么都不挂。

**这就是防黑屏的总闸**：挂载动作由一个"投票"决定，票不通过就保持原厂。

### 3.3 注入点二：A2 靠 bind mount 生效，不替换文件

```
mount -o bind /data/hmi-bg-rc3/A2.jar  →  /vw/hmi/Resources/skin1/viewhandler.jar
```

所以它判断"生效了没"的方式是 `os.SameFile(A2.jar, viewhandler.jar)`——**同一个 inode 就算挂上了**。卸载/重启后自动恢复原厂，原文件一个字节没动。

### 3.4 注入点三：JVM 启动参数（Grid 的核心）

`runHMI.grid.sh` = 原厂 `runHMI.sh` 做两处手术：

**① 在锚点前插参数**

锚点：`-Xbootclasspath/a:$BOOTCLASSPATH de.vw.mib.MIBMain`
插入：

```
-Xshare:off
-javaagent:/data/hmi-bg-rc3/grid/grid-bridge.jar=<grid.jar>,<grid.jar哈希>,<bundles.grid.properties>,<其哈希>,<seat.jar>,<seat.jar哈希>
-cp /data/hmi-bg-rc3/grid/id6x-grid-s2995.jar
-javaagent:/data/hmi-bg-rc3/grid/seat-mode-agent.jar
-Dseatmode.conf=/data/hmi-bg-rc3/grid/seat.conf
-Dseatmode.log=/tmp/seat-mode-agent.log
```

**② 必须删掉 5 个共享归档参数**（加了 javaagent 就不能用 CDS，不删会起不来）：
`-XX:+CompressedSharedSpaces`、`-XX:CompressedSharedArchiveFile=$SHARED_ARCHIVE`、`-Xpreload:on`、`-XX:+EnableSharedLookupCache`、`-XX:+PrecompilePreloadedClasses`。
它写死检查这 5 个各出现 1 次，少一个就报错退出——**说明原厂脚本版本一变，这套就得重做**。

### 3.5 注入点四：OSGi 清单加第 80 号 bundle

`bundles.grid.properties` = 原厂 `bundles.properties`：
1. 把 `Bundle.Startup.Managed.TARGET = ...` 那一行末尾加 `,80`
2. 末尾追加：
```
Bundle.Name.80 = Id6xGrid
Bundle.Activator.80 = id6x.grid.GridBundle
```

### 3.6 GridBridge 干的活（Java agent）

`premain` 里做四件事，**任何一步失败就 fail-open 直接返回**（不拦启动）：
1. 校验两个 jar 加清单的 sha256（参数里带的期望值），对不上就抛异常退出；
2. `appendToBootstrapClassLoaderSearch(grid.jar)` 把网格 jar 塞进引导类加载器；
3. 反射加载 `id6x.grid.GridBundle`，确认它真的实现了 `org.osgi.framework.BundleActivator`；
4. 最后才 `System.setProperty("bundles.properties", <grid清单>)` 把清单指针切过去。

顺序上"先验证、后提交"，注释写得很直白：`Commit only after both artifacts and the bootstrap class are usable.`

---

## 四、防黑屏 / 防死机 / 防无限重启，四层

### 第 1 层：挂载前——投票闸（防黑屏）

见 3.2。守卫在 3 秒内没给出正确票，就不挂 A2。**挂不上的结果是回到原厂，不是黑屏。**

### 第 2 层：安装前——写前探测（防把入口写坏一半）

- `probeEntryWrite()`：用 `O_WRONLY|O_NOFOLLOW` 试着打开入口，打不开直接 `STOP` 退出（SMACK 或权限不让写就别硬来）；
- `notMounted()`：翻 `/proc/self/mountinfo`，如果目标已经被别人挂着，拒绝动手，避免叠加；
- 改写前把原厂入口存成 `entry.orig`（0600），并用原厂 sha256 校验；
- **in-place 写**（`O_WRONLY`, 不加 O_TRUNC），保住 inode 358 和 SMACK 标签 `hmi::sub`；标签不对就不认这个文件；
- 所有状态文件原子写：先写 `.new` → `rename` → `fsync` 目录 → **读回比对**；
- `flock` 排他锁，两个进程不会同时改。

### 第 3 层：开机后——健康判定（防死机、防无限重启）

`waitHealth()`，最长 **210 秒**，每 **3 秒**看一次 `systemctl show vw-hmi.service`。以下任何一条不满足就判失败：

| 判据 | 含义 |
| --- | --- |
| `ActiveState = active` 且 `SubState = running` | 服务真在跑，没退 |
| `MainPID > 1` | 有真进程 |
| **`NRestarts == 0`** | **服务一次都没重启过**——这是防无限重启最狠的一条：崩了自动拉起来也算失败 |
| `ActiveEnterTimestampMonotonic` 全程不变 | 没有重新进入 active（没被重拉） |
| `WatchdogTimestampMonotonic` 单调不倒退 | systemd 看门狗还在跳，进程没卡死 |
| 从 cgroup 找到 `/lge/hmi/jvm/bin/java` | JVM 真起来了 |
| 该 JVM 的某个 fd 指向 `viewhandler.jar` 且内容哈希相同 | **JVM 真的把那块 jar 读进去了**，不是壳在跑 |

全部满足并**连续稳定 15 秒**，才写 `CONFIRMED`。
`heartbeat.go` 还有更严的一版：要求看门狗时间戳两次跳动、间隔在 1～60 秒之间，且两次都指向同一个 JVM 和同一个 jar fd。

### 第 4 层：下次开机——状态机隔离（最终兜底）

状态存在 `/data/hmi-bg-rc3/state`，格式 `STATE <A2hash> <boot_id>`。开机时比对 `boot_id`，变了说明重启过。

```
ARMED ──加载模块──> PENDING ──15秒确认──> CONFIRMED（下次继续加载）
                      │
                      └─下次开机还没确认─> ISOLATED（不加载，回原厂）

CONFIRMED ──加载──> PENDING1 ──未确认──> PENDING2 ──未确认──> PENDING3 ──未确认──> ISOLATED
```

- **首次试用**：`PENDING` 没确认，下次开机直接 `ISOLATED`；
- **已确认过的版本**：允许连续 **2 次**没确认（`PENDING1/2/3`），第 3 次才隔离——这是给"开门拿东西、短时间上下电"留的余量，那种情况来不及跑完 15 秒；
- `ISOLATED` 只是"这次不挂模块"，入口本身不动，车机照常按原厂起。

### 汇总：这套防护的边界（作者自己写明的）

- 隔离只影响**后续**加载，**修不好已经损坏的入口**；
- 15 秒是观察窗口，不是从通电到出主界面的总时长；
- 确认通过**不代表所有界面功能正常**，也发现不了之后才发生的崩溃；
- 别把"构建成功"当"实车验证"。

---

## 五、对我们 3001 的可用性评估

| 项 | 结论 |
| --- | --- |
| 三个模块 jar 能不能拿来用 | **不能**。一个都没发布，只有哈希 |
| BootGuard 能不能直接装 | **不能**。源码快照，缺 `src/stock`（原厂入口模板）、`oem/runHMI.sh`、`oem/bundles.properties`、三个 deps jar；构建还要 Windows + PS7 + Python 3.13 + Go 1.23.4 + JDK 17 |
| 基线 | S2995 / Zulu 8.48.51.251。**一汽 3001 未实车验证**（作者原话） |
| 许可 | 无 LICENSE 文件。只能借机制，不能复制代码 |
| 端口到我们车上的成本 | 高。它的校验处处绑死 S2995 的 sha256（入口、runHMI.sh、bundles.properties、viewhandler.jar 四份），我们 3001 这几份全不一样，得逐份重算重写 |

### 真正值得我们借的四条

1. **`NRestarts == 0` 当健康判据**——我们现在只看"进程活着"，它把"崩过又被拉起来"也算失败，这个判据更硬，可以直接加到我们看守脚本里（现在我们是"最多拉 5 次"，可以再叠一层"拉起来也不算成功"）。
2. **投票闸 + `|| :` 兜底**——所有挂载动作前先问一句，不回答就当拒绝，绝不留半挂状态。我们给 HUD 挂 `libar_hud.so`、给 CarLife 打补丁都可以用这个模式。
3. **`os.SameFile` + jar fd 双校验**——判断"改的东西真生效了没"，别只看文件在不在，要看**跑着的那个 JVM 是不是真把它读进去了**。这对我们判断 `libar_hud.so` 到底有没有被 arcreator 加载，是现成的办法。
4. **bind mount 代替替换文件**——改原厂资源优先 bind，重启即恢复，原文件不动。我们 V14 那套如果能改成 bind 一份改过的 `viewhandler.jar`（而不是运行时抢窗口），延迟和字印问题可能直接消失，而且回滚就是 `umount`。

### 明确的红线：不要碰

- 不要尝试在 3001 上照着改 `/vw/hmiroot.sh`——那是入口，写错就是救砖级别事故，而我们**没有独立恢复手段**（没拆机、没烧录、没法把 eMMC 拿出来）。
- 不要在没有台架验证的情况下改 `runHMI.sh` / `bundles.properties`。

---

## 六、一句话总结

它这一整套的价值不在代码，在**一套"改原厂界面还敢开机"的安全做法**：投票才挂、挂了记账、看门狗+重启计数判健康、没确认下次就绕开、绕开也不动入口。
我们真到要动 `viewhandler.jar` 那天，照这四条自己写一层轻的，比照搬它整套靠谱。
