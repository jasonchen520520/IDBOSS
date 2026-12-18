# 实跑记录：U 盘 + 键盘 + 转接头 + 笔记本 → SSH 通

> 这份是在我们自己的一汽-大众 ID.4 CROZZ（3001 固件）上**真跑通**的流程，不是推演。每一步都有验收点，卡住就停在原地，翻第 9 节的坑表，别硬往下走。

---

## 0. 要准备什么

| 东西 | 具体要求 | 常见踩雷 |
|---|---|---|
| U 盘 | FAT32，≥8G，普通 U 盘 | 用移动硬盘/NTFS 可能认不到 |
| USB 键盘 | **有线** USB-A 键盘 | 无线 2.4G 接收器经常认不到 |
| 转接头 | **Type-C 转 USB-A 母口** | 车机只有 Type-C 口，没转接头键盘插不上 |
| 笔记本电脑 | Windows 自带 OpenSSH 即可 | 装好 `ssh`/`scp`，别用网页版终端 |
| 车机 | 通电、开机进主界面、**挂 P 挡** | 行驶中不要折腾 |

U 盘根目录结构（文件名不能改）：

```
U盘/
  install
  addkey.sh
  rollback
  idboss.sh
  idboss
  compat.sh
  configd.py
  store.py
  fileman.py
  watchdog.sh
  id_ed25519.pub     ← 自己的公钥，必须放
```

---

## 1. 笔记本上先生成密钥（这一步先做）

```powershell
ssh-keygen -t ed25519 -C "mycar" -f $env:USERPROFILE\.ssh\id4_ed25519 -N '""'
```

生成两个文件：

- `%USERPROFILE%\.ssh\id4_ed25519` —— 私钥，留在笔记本，不给任何人
- `%USERPROFILE%\.ssh\id4_ed25519.pub` —— 公钥，**拷到 U 盘根目录**

> 为什么必须先做：`install` 里带的是别人（作者）的公钥，你没有对应私钥就永远登不进去。自己的车用自己的钥匙。

---

## 2. 车机上进 root 控制台

1. 车机开机，进主界面；
2. **先插 U 盘，再插键盘**（顺序反了偶发认不到盘）；
3. 按 `Ctrl+Alt+F1`（个别固件是 `Alt+F3`）；
4. 屏幕变黑是**正常现象**，不是死机，别拔键盘；
5. 用户名输 `root`，密码**直接回车**（出厂空密码）；
6. 提示符变成 `#` 后敲 `id`，必须看到 `uid=0(root)`。

验收点：`uid=0(root)`。看不到就停，别往下做。

---

## 3. 找到 U 盘挂载点

```sh
ls /tmp
```

车机把 U 盘挂在 **`/tmp/swdlusb`**，不是常见的 `/media`。
如果 `/tmp` 下没有 `swdlusb`，先拔插一次 U 盘再看。

```sh
ls /tmp/swdlusb
```

能看到 `install`、`addkey.sh` 就是对了。

---

## 4. 跑一键安装

```sh
sh /tmp/swdlusb/install
```

等约 1 分钟，屏幕上打印"装完了"。U 盘根目录会生成 `安装结果.txt`，逐行对照：

```
sshd单元: active          ← 必须 active
框架单元: active          ← 必须 active
22端口: 1                 ← 必须 1
8090端口: 1
8091端口: 1
8080端口: 1
configd: {"ok": true ...} ← 必须 ok
>>> 提权测试通过            ← 必须通过
```

任何一行不对，停下来看第 9 节，不要继续。

---

## 5. 装自己的公钥（**不做这步 SSH 永远进不去**）

```sh
sh /tmp/swdlusb/addkey.sh
```

看到 `共添加 1 条` 才算成功。

然后：

```sh
reboot
```

拔 U 盘、拔键盘。

---

## 6. 笔记本连车机热点

- 车机会发出热点，名字形如 `My VW xxxx`；
- **笔记本连这个热点**，不要连手机热点，也不要用家里的 WiFi；
- 连上后看笔记本 IP，必须是 `10.173.189.x`（车机热点默认就发这个网段）；
- 车机固定是 `10.173.189.1`。

验收点：`ipconfig` 里默认网关是 `10.173.189.1`。

---

## 7. 笔记本 SSH 连车机

```powershell
ssh -i $env:USERPROFILE\.ssh\id4_ed25519 -o StrictHostKeyChecking=no root@10.173.189.1
```

进去后敲：

```sh
id          # 要 uid=0(root)
idboss list # 要能列出 netup / configd / fileman / store
```

两条都有输出，底座就算走通了。

**SSH 连不上时的兜底**：4445 端口（只认 `10.173.189.*` / `192.168.254.*` 网段）

```powershell
ncat 10.173.189.1 4445
```

---

## 8. SSH 通了之后怎么跑命令

两条一样的效果，看习惯：

```powershell
# 方式一：远程单条执行（适合让豆包/脚本跑）
ssh -i $env:USERPROFILE\.ssh\id4_ed25519 root@10.173.189.1 "idboss list"

# 方式二：进交互 shell，一条一条敲（适合排查）
ssh -i $env:USERPROFILE\.ssh\id4_ed25519 root@10.173.189.1
```

传文件上去：

```powershell
scp -i $env:USERPROFILE\.ssh\id4_ed25519 -r .\某个目录 root@10.173.189.1:/data/local/
```

**一条一条跑，别整段粘**——中间某条失败你根本看不到，最后得出的结论全是错的。

---

## 8.5 开机自启钩子 `hook.sh`（改前必备份）

车机开机被拉起的自启脚本在 **`/data/lge/wlan/hook.sh`**。它负责：后台 SSH（`--serve`）、Android ADB 通道（`--adb`）、SmartLight / CFS 灯效与手势兜底。仓库里存了一份我们车上的基线副本：[`../scripts/hook.sh`](../scripts/hook.sh)。里面的网段 `10.173.189.0/24`、`ANDROID_IP=192.168.0.99`、ADB 端口按自己车改，别照抄。

**改任何自启项之前，先备份：**

```sh
cp /data/lge/wlan/hook.sh /data/lge/wlan/hook.sh.bak
```

装带守护的插件前，先清掉旧的手动自启，否则新旧两个进程对同一次动作各发一次指令（例：来电接通后立刻被挂断）：

```sh
# 方向盘增强（steering-key-enhance）：删旧守护
systemctl disable --now ptt-phone-daemon.service ok-media-daemon.service 2>/dev/null
rm -f /etc/systemd/system/ptt-phone-daemon.service /etc/systemd/system/ok-media-daemon.service
systemctl daemon-reload
# 并从 hook.sh 里删掉启动这两个守护的两行
```

```sh
# CarLife 自动连接（carlife-autoconnect）从 hook 切到 IDBoss 托管（IDBoss 兼容官方插件包）：
# 备份后，从 hook.sh 里删掉调用 carlife-boot.sh 的四行，并停旧 service
```

**铁律：hook.sh 里每一行调用都要后台执行（`&`），绝不能阻塞或改变脚本退出码。** 它上游的 `wlanmgr.service` 失败就 `FailureAction=reboot-immediate`，写错直接进重启循环，只能 USB 键盘进控制台救。改完先 `sh -n /data/lge/wlan/hook.sh` 查语法，再 `reboot` 验证入口能回来。

---

## 9. 坑表（我们实际踩到的）

| 现象 | 原因 | 怎么处理 |
|---|---|---|
| 键盘插上没反应 | 没转接头 / 无线接收器 | 换 **Type-C 转 USB-A + 有线键盘** |
| 按 Ctrl+Alt+F1 黑屏，以为死机 | 这是切控制台正常表现 | 别拔，直接敲 `root` 回车 |
| `ls /media` 是空的 | 车机挂在 `/tmp/swdlusb` | 用 `/tmp/swdlusb` 这个路径 |
| `sh /tmp/swdlusb/install` 提示找不到文件 | U 盘没挂上或文件名变了 | 拔插 U 盘，`ls /tmp/swdlusb` 确认文件名 |
| SSH `Permission denied (publickey)` | 没跑 `addkey.sh`，或公钥没拷到 U 盘 | 回车机跑 `addkey.sh`，确认 `共添加 1 条` |
| 笔记本 SSH 连不上、ping 也不通 | 笔记本连了手机热点/家里 WiFi，不同网段 | 连车机热点 `My VW xxxx`，确认本机是 `10.173.189.x` |
| 换个网络环境就再也连不上 | 车机服务只监听本机 `::1`，对外只开 22 | 实测从别的机器扫，只有 22 通，80/443/5555 全不通。必须在**同一网段**的笔记本上连 |
| 远程/云电脑连不上车机 | 车机网关不在公网 | 只能本地笔记本同网络操作，云端没有这条路 |
| 断电锁车再上车，SSH 没了 | 开机钩子没生效 | 先看 `systemctl is-active id6x-sshd.service`；再 `cat /data/idboss/hook.log` |
| 重启后插件全回原厂 | 注入型插件是运行时的，HMI 重启即还原 | 设计如此，等 30 秒自动重注入，不行 `idboss reload-hmi` |

---

## 10. 想全部撤掉

```sh
sh /tmp/swdlusb/rollback
```

或手动：

```sh
systemctl stop idboss-core.service id6x-sshd.service
cp -a /data/lge/ssh/wlan.installbak /lge/app_rw/wlan/wlan_startup.sh
reboot
```

---

## 11. 一句话记住

**转接头 + 有线键盘 → `Ctrl+Alt+F1` → `root` 空密码 → `sh /tmp/swdlusb/install` → `addkey.sh` → `reboot` → 笔记本连 `My VW` 热点 → `ssh -i 私钥 root@10.173.189.1` → `idboss list`。**
