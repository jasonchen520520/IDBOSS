# IDBOSS 红绿灯倒计时投射 traffic-countdown

> 手机高德读灯 → 车机仪表出倒计时卡片。三件套手装，不是插件商店里那种一键包。

## 是什么

在仪表屏（QNX 侧）上叠一张小卡片，显示前方路口红绿灯还剩多少秒。数据来源是手机上的高德：高德算出秒数后会发一条系统广播，手机上一个小 App 抓这条广播，通过车机热点发到车机，车机再交给 QNX 画到仪表上。

链路：

```
手机高德车机版（发广播 AUTONAVI_STANDARD_BROADCAST_SEND）
  → 手机桥 App AMapLightBridge（抓广播）
  → 车机热点内网 UDP 47800
  → 车机接收器 id6x-traffic-v1（Android 侧）
  → QNX 仪表渲染（画卡片）
```

## 作者与出处

- 车机端 + 手机桥：作者 **jackyyc**，仓库 `jackyyc/id-traffic-external-phone`，本档对应版本 **2.2.7**（安装包约 23 MB）
- 手机高德：高德官方车机版 **V9.5.0.600013**

## 支持固件

实测起点：**3001 / 2995 基线**。其他固件没验过，卡片可能不出或位置偏，属于没见过的情况，不是已确认可用。

---

## 一、要准备什么（先对着清一遍，缺一样都白装）

### 车机侧

1. **root shell**：能用 `ssh root@10.173.189.1` 进去，或者 adb 有 root。没有 root 这套装不进去（所有文件都在 `/data`）。
2. **车机热点能开**：SSID 是 `My VW 2019` 或 `My VW 2019 5G`，开起来后车机自己是 `10.173.189.1`。
3. **`/data` 至少剩 100 MB**：安装包解压要空间。**先查抓包残留** `/data/local/hud/pcap`，这个目录能吃掉几百 MB，之前就是它把 `/data` 占满导致安装直接失败。
4. **QNX 仪表侧凭据**：从车机 `/usr/bin/swdlusb.sh` 里取（里面有 host / user / password 三个值），写到 `/data/id6x-traffic-qnx/` 下。
5. 安装包：`id-traffic-external-phone` **2.2.7** 的 Release zip，传到车机 `/data/tmp/id6x/`。

### 手机侧

1. **桥 App**：`AMapLightBridge-2.0.apk`（约 78 KB，跟车机端 2.2.7 一起给）。
2. **高德地图车机版**：V9.5.0.600013，直链
   `https://mapdownload.autonavi.com/apps/auto/manual/V950/Auto_9.5.0.600013_release_signed.apk`
   （官网 <https://auto.amap.com/download>）
   **必须是「车机版」，手机版高德一点用都没有**，原因见下面「坑 2」。
3. 手机要能开热点给别人用——不是给车机用，是**反过来连车机的热点**（见下条）。

---

## 二、网络方向：手机连车机，不是车机连手机

这条最容易搞反，做错就永远配对不上：

- **对**：手机连车机的热点（`My VW 2019`），手机拿到 `10.173.189.x`。桥只会绑在 `10.173.189.1/24` 这块网卡上。
- **错**：车机连手机的热点（车机变成 `192.168.x.x`）。这个方向桥根本不开配对窗口，车机也听不到。

桥界面底部显示「网关未连接 · 本机 10.63.72.251」不用管——那是手机默认路由走移动数据的显示，不影响链路。

---

## 三、车机端安装

```sh
# 1. 电脑连车机热点后登录
ssh root@10.173.189.1

# 2. 安装包放好
ls -l /data/tmp/id6x/            # 确认 zip 完整（约 23 MB）

# 3. 清抓包残留、看空间
du -sh /data/local/hud/pcap 2>/dev/null
df -h /data

# 4. 写 QNX 凭据（值从 /usr/bin/swdlusb.sh 里取）
mkdir -p /data/id6x-traffic-qnx && chmod 700 /data/id6x-traffic-qnx
# host / user / password 各写一个文件，chmod 600

# 5. 校验 QNX 通道
sh /data/tmp/id6x/work/authorized-qnx.sh --check

# 6. 安装（第一次没配对过就加 --unpaired）
sh /data/tmp/id6x/work/install.sh --unpaired
```

装成功的标志：输出里有 `41 files OK`、`START_READY`、`Renderer=true`、`UI_READY`、`MENU_REGISTERED`，且服务是 active。

装完检查：

```sh
sh /data/id6x-traffic-v1/control.sh check
sh /data/id6x-traffic-v1/control.sh status
```

---

## 四、手机端安装

1. 装桥 `AMapLightBridge-2.0.apk`，给定位和后台权限。
2. 装高德车机版 `Auto_9.5.0.600013_release_signed.apk`，给定位、存储权限。
3. 手机连车机热点 `My VW 2019`。
4. 打开桥 App，端口保持默认 **47800**。

---

## 五、配对（每台车一次）

1. 车机上生成共享码：

```sh
sh /data/id6x-traffic-v1/control.sh pair start
# 失败就回退：control.sh pair begin
```

会打印 `PAIR_CODE` 加六位数字，**3 分钟内有效，输错 5 次窗口自动关**。

2. 手机桥 App 里填这六位，点「配对车机」。
3. 车机回查：

```sh
sh /data/id6x-traffic-v1/control.sh pair status
# 期望：PAIRING paired 1，peer 10.173.189.11（手机 IP）
```

配对结果存在 `/data` 下，**只要不重装、不格 /data 就一直有效**。但车机重启后这六位码会失效，要什么码现开。

---

## 六、验收（四步，一步不过都别算完）

1. 手机打开**高德车机版**，开始导航，路线里要有带红绿灯的路口（市区最容易看到）。
2. 看桥 App 界面：`已抓 N 条 / 已发 N 条` 两个数字都要往上涨。已抓一直是 0，说明高德没在发广播（多半装的是手机版）。
3. 车机 `control.sh status`：`Link=true`、`InputFresh=true`、`Navigation` 不是 idle。
4. 仪表屏出现倒计时卡片，数值跟高德手机上的一致。

---

## 七、已知坑（都踩过）

**坑 1｜重启后 root 和 SSH 一起没了。**
这套装的 root 通道不是原厂自带，是开机自启脚本拉起来的。如果 `control.sh autostart status` 还是 `blocked/pending`，说明自启没真正写进开机流程，**这时候重启车机，sshd 和其它服务全都不会再起来，只能靠 USB 或等后台重试，很被动**。重启前一定先确认自启是 enabled、`boot/enabled` 文件真的生成了。

**坑 2｜手机版高德完全不生效。**
桥只认包名 `com.autonavi.amapauto`（车机版）发出来的 `AUTONAVI_STANDARD_BROADCAST_SEND`。手机版高德是 `com.autonavi.minimap`，广播格式都不一样，所以「已抓」永远是 0。这不是配置问题，装错 App 了。

**坑 3｜`/data` 满导致安装报错退出。**
典型报错是空间不足、或者凭据校验直接失败退出。先清 `/data/local/hud/pcap`。

**坑 4｜GitHub Release 下载被截断。**
23 MB 的包用浏览器经常只下一半。装之前先看文件大小对不对，对不上就重下。

**坑 5｜自启一直是排队状态。**
`control.sh autostart enable` 返回 `BOOT_QUEUED` 加一串编号，但状态是 `blocked/pending`，`boot/enabled` 文件并没有生成——这种就是没生效，别当成已设置好。

---

## 八、卸载

车机上按包里自带的说明走：`/data/tmp/id6x/work/UNINSTALL.md`。

---

## 九、当前状态（2026-12-15）

- 车机端 2.2.7 已装过：41 个文件 OK，服务 active，`UI_READY` / `MENU_REGISTERED`
- 配对成功过一次（peer `10.173.189.11`）
- **仪表卡片还没有实车验收**：车主重启车机后 root/SSH 通道丢过一次，后续没跑完
- 手机高德车机版已装，抓包条数未验证
- 本文档仅作安装流程存档，未验收项勿当已可用
