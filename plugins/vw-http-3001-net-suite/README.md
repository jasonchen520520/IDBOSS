# IDBOSS 3001 联网补丁 + 应用白名单管理器

> 车友收紧出来的「网关补丁 + 应用联网白名单管理」单文件夹精简版，本仓只做镜像与说明。
> **没有在我们这台车上完整验证过，风险自担。** 它直接改联网栈，改错会把自己锁在外面。

下载：[`../../packages/vw-http-3001-net-suite.tar.gz`](../../packages/vw-http-3001-net-suite.tar.gz)（2.79 MB，sha256 `bf626cd97b3d742714afa9beeed23aa3b0195aa4c91a62777f9124acbbd0a789`）

---

## ⚠ 先说最重要的一件事：包里最值钱的是 `boot-hook/hook.sh`，不是补丁

**没有它，这台车就是一次性的。** 四件事说清楚为什么：

**1. 它是全车唯一的后路。** ICAS3 根文件系统受 **dm-verity** 保护、只读（见 [持久化-自研说明](../../docs/持久化-自研说明.md)），重启后临时改动全部清空。只有 `hook.sh` 挂在可写分区、由厂商开机脚本拉起，**重启还在**。插件改坏了、断网了、22 端口连不上了——只剩它能把你放回车机里。

**2. 联网补丁的自启全靠它。** `deploy.sh` 装完会去找 `hook.sh` 往里插一行 `run_hook`。找不到只 warn 不 fail：补丁当次能用，**一熄火全白装**。

**3. 装安卓 APP 也靠它。** 它同时打通 AGL ↔ Android 的 `5555` ADB 通道。包里那个 `ivi-whitelist-manager-1.1.0.apk`（中控屏勾名单的 App）就是靠这条通道 `adb install` 进去的。没这条通道，App 都装不上。

**4. 它正是"出错会把自己锁在外面"的那个东西。** 写错一行可能开机卡住、22 端口抢不到、ADB 起不来。所以**改之前必须有 U 盘 + OTG 键盘 + 转接头这条现场后路**（见 [实跑记录](../../docs/实跑记录-U盘键盘笔记本SSH.md)），别在车上赌。

一句话：**补丁坏了顶多没网，hook.sh 坏了你连进去修的机会都没有。**

## 这东西解决什么

车机对 App 联网有白名单约束，很多 APP 装上也没网。这套补丁做两件事：

1. **网关补丁**：对车机原厂网关二进制做**差量写入**（不改版本、不改大小），让流量转发走通；
2. **白名单拦截层**：`ivi-package-overlay-linux-arm64` 守在那里，按你勾选的名单放行；
3. **管理端 APK**：`ivi-whitelist-manager-1.1.0.apk`，中控屏上勾哪个 App 能联网，选 B2C 保存即刻生效。

## 包内结构

| 文件 | 作用 |
|---|---|
| `deploy.sh` | 一键管理：安装 / 查状态 / 换 DNS / 挂自启 / 回滚 / 彻底清理 |
| `ivi-package-overlay-linux-arm64` | 白名单响应拦截与合并层守护程序 |
| `ivi-whitelist-manager-1.1.0.apk` | 中控屏端联网管理 App |
| `libgateway_tls.so` | HTTPS 动态包装/透传辅助库 |
| `patch_binary.sh` | 差量写入工具，基于原厂文件打补丁 |
| `metadata.sh` | 权限与扩展属性恢复 |
| `targets.tsv` | 3001 原厂基线（锁 input_sha）与差量映射 |
| `resolv.conf` | 网关专用 DNS 配置 |
| `payload/` | 57 字节级差量碎片 |
| `boot-hook/hook.sh` | **前置：开机自启钩子**（SSH + ADB 持久化），联网补丁靠它挂自启 |

## 前置：先把 hook.sh 放好——**它才是打开 ADB 的那把钥匙**

`deploy.sh` 安装完会自动去找 hook 文件往里插一行自启，查找顺序：

```
/data/lge/wlan/hook.sh
/home/lge/wlan/hook.sh
/lge/app_rw/wlan/hook.sh
/lge/app_rw/ssh/boot-hook.sh
```

**四个都找不到它只 warn 不 fail**——补丁照样装上、当次能用，但**重启后自启就没了**。所以先放 hook.sh：

```sh
# 包内自带 boot-hook/hook.sh，传到车机
scp vw-http-3001/boot-hook/hook.sh root@<车机IP>:/data/lge/wlan/hook.sh
chmod +x /data/lge/wlan/hook.sh
```

### ADB 不是车机自带的，是这个 hook 现打通的

车机 Android 那一侧默认被**隔离链**关死，AGL 这边根本连不进去。`hook.sh --adb` 做四件事把路打通：

| 步骤 | 动作 | 少了会怎样 |
|---|---|---|
| 1 | 等 `ANDROID_ISOLATION_OUT_FILTER` / `IN_FILTER` 两条隔离链就绪（最多 120 秒） | 链不存在直接返回失败：`隔离链不存在，网络服务可能没起来` |
| 2 | `-I ANDROID_ISOLATION_OUT_FILTER` 放行 → Android `:5555` 出站 | AGL 发不出去，连不上安卓 |
| 3 | `-I ANDROID_ISOLATION_IN_FILTER` 放行 `192.168.0.99` 回程 | 安卓回不来，握手卡死 |
| 4 | `-I INPUT` 放行电脑 → 车机 `:5555`，再起 `socat` 守护 | 电脑连不上，`adb` 一直 offline |

那个 `socat` 守护是**自愈**的：`keepidle=5,keepintvl=2,keepcnt=2`，**5 秒**感知断线，断了立刻重连，不用人管。

**所以在电脑上装白名单 App，靠的就是这条通道：**

```sh
adb connect 10.173.189.1:5555
adb install -r vw-http-3001/ivi-whitelist-manager-1.1.0.apk
```

### 三步依赖链，顺序不能反

```
hook.sh 放好  →  ADB 5555 通  →  adb install 管理 APK  →  中控屏勾名单
     ↑ 没有这一步，后面全断
```

**hook.sh 没放好 = 没有 ADB = 管理 App 装不进去 = 白名单勾不了 = 补丁装了也管不了谁。**

### hook.sh 里面到底有什么

> 已经有能用的 hook.sh 就别覆盖，直接 `sh deploy.sh` 让它往你现有的钩子里插。找不到钩子路径时手动指定：`sh deploy.sh hook-add /你的/hook路径`。

- **开机钩子**：插 iptables 放行、起 `4445` 裸 shell、拉起 `sshd-persistent.service`；
- **`--serve`**：起 SSH，复用固件 sshd 密钥，端口 22，且**顺手把 ADB 通道拉起来**（`run_adb &` 异步跑，不拖慢 SSH 就绪）；
- **`--adb`**：就是上面那四步，打通 AGL ↔ Android `5555`。

## 装法

```sh
# 1) 整包传到车机（解压后顶层是 vw-http-3001/）
scp -r vw-http-3001 root@<车机IP>:/lge/app_rw/3001

# 2) 车机 root shell 里一键部署
cd /lge/app_rw/3001/vw-net-suite
chmod +x *.sh
sh deploy.sh              # 打补丁、下发路由、拉起白名单后端、挂 hook.sh 自启

# 3) 电脑上装管理端
adb install -r vw-http-3001/ivi-whitelist-manager-1.1.0.apk
# 中控屏打开 App → 勾选要联网的 App → 选 B2C → 保存
```

## 常用指令

```sh
sh deploy.sh status                          # 查服务与路由状态（装完第一件事）
sh deploy.sh set-dns 223.5.5.5 119.29.29.29  # 换 DNS
sh deploy.sh rollback                        # 无痕还原，去 4S 前先跑这个
sh deploy.sh purge                           # 深度清理，抹掉生成目录与备份残留
```

## 风险（看仔细再装）

1. **只认 3001**。`targets.tsv` 里写死了原厂网关的 input_sha（`77be573a…`/`20cd59cf…`），别的固件基线对不上，**别装**；
2. **动的是联网栈**。失败的表现是：没网、连不上服务器、SSH 也进不去。装之前确保你有 U 盘+键盘+转接头这条后路（见 [实跑记录](../../docs/实跑记录-U盘键盘笔记本SSH.md)）；
3. 装完**先 `status` 再干别的**，确认能上网再往下走；
4. 我们**没跑完整流程验证**，状态标「未验证」，不兜底。

## 出处

车友收紧并修复后的精简版，原作者信息包内 `README.md` 未署名具体作者。版权归原作者，本仓只做镜像；禁止商用。