# IDBOSS ID4 商店安装与图标恢复操作步骤

适用基线：一汽-大众 ID.4 CROZZ / ICAS3 / SW 3001 / HMI HCN1.1.153 / 1560×700。  
其他固件或车型不要照抄，先确认兼容性。刷车机有风险，详见 [DISCLAIMER.md](../DISCLAIMER.md)。

> **先记住一句话：IDBOSS 商店后台（8091 端口）和桌面上的「IDBOSS」图标是两回事。**
>
> - 后台商店：`store` 插件，手机/电脑浏览器打开 `http://车机IP:8091` 就能用；底座装好就有。
> - 桌面图标：`idboss-store-icon` 插件运行时往原厂应用网格里注册的「IDBOSS」菜单项，点开进入商店页；它不是安卓 App，也不是单独 APK。
> - 后台商店正常，不代表桌面图标一定在；图标消失，也不代表商店后台坏了。
> - **安卓版 `IDBOSS 新版 UI 测试`（0.4.x，`com.idboss.hmitest`）不是商店**，不要拿它当商店图标安装。

---

## 情况一：以前装过 IDBOSS，桌面「IDBOSS」图标消失了，重新装回车机

适用于：车机里已经有 `/data/idboss` 底座，浏览器能打开 8091，但原厂应用网格里找不到 IDBOSS 图标。

### 1.1 准备

- 车辆停稳、**P 挡、通电、车机在主界面**；全程不要行驶中操作。
- 笔记本或手机连车机热点（名称类似 `My VW xxxx`，车机地址常见 `10.173.189.1`，以实际为准）。
- 能 SSH 登录车机 root；SSH 进不去就用 USB 有线键盘 + 转接头插车机，`Ctrl+Alt+F1` 进 root 控制台（用户名 `root`，密码直接回车）。
- 可选备份工具：U 盘 + USB 键盘（SSH 不通时使用）。
- 需要的文件：图标插件包 `idboss-store-icon-1.0.0.tar.gz`。车机上通常备份在：
  ```text
  /data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz
  ```
  如果车机里也没有，见 1.4 的“两边都找不到”处理。

### 1.2 第一步：判断丢的是哪一层

SSH 登录车机后执行：

```sh
id
# 必须是 uid=0(root)

idboss list
# 看有没有 store（插件商店）和 idboss-store-icon（IDBOSS 商店图标）

curl -s -o /dev/null -w 'store_http=%{http_code}\n' http://127.0.0.1:8091/
# 返回 200 说明后台商店正常
```

再看图标插件目录和备份包：

```sh
ls -l /data/idboss/plugins/idboss-store-icon/ 2>/dev/null || echo MISSING_PLUGIN_DIR
ls -l /data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz 2>/dev/null || echo MISSING_BACKUP_TAR
```

会出现三种情况：

| 情况 | 现象 | 处理 |
|---|---|---|
| A | `/data/idboss/plugins/idboss-store-icon/` 还在 | 直接跳到 1.3 启动插件 |
| B | 插件目录没了，但 `/data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz` 还在 | 先按 1.3 解压恢复，再启动 |
| C | 目录和备份包都没了 | 按 1.4 找备份/维护者要包，别乱装别的 APK |

> 如果 `store_http` 不是 200，先确认 `/data/idboss/store.py` 存在、`idboss list` 里有 `store` 在运行；`store` 不在可执行 `idboss start store`，等 20 秒再看。商店后台和图标可以分别修，先保证 8091 能打开。

### 1.3 第二步：恢复并启动图标插件

#### 情况 A：插件目录还在，只是没在跑

```sh
idboss on idboss-store-icon
idboss start idboss-store-icon
```

`idboss start` 对 entrypoint 型插件会提示“已启用，框架 20 秒内拉起”，这是正常的；不要连续重复敲。

#### 情况 B：插件目录没了，但备份包在

先看压缩包里面是“带一层目录”还是平铺文件：

```sh
tar tzf /data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz | head -20
```

如果条目是 `idboss-store-icon/manifest.json` 这种带一层目录：

```sh
cd /data/idboss/plugins
tar xzf /data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz
```

如果条目直接是 `manifest.json`、`run.sh` 这种平铺文件：

```sh
mkdir -p /data/idboss/plugins/idboss-store-icon
tar xzf /data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz -C /data/idboss/plugins/idboss-store-icon
```

解压后检查文件、权限和语法：

```sh
ls -l /data/idboss/plugins/idboss-store-icon/
# 应该能看到 manifest.json、run.sh、cleanup.sh、attach-loader.jar、store7-agent.jar、idboss.png

chmod 755 /data/idboss/plugins/idboss-store-icon/run.sh /data/idboss/plugins/idboss-store-icon/cleanup.sh
sh -n /data/idboss/plugins/idboss-store-icon/run.sh && echo RUN_SYNTAX_OK
sh -n /data/idboss/plugins/idboss-store-icon/cleanup.sh && echo CLEAN_SYNTAX_OK

idboss on idboss-store-icon
idboss start idboss-store-icon
```

然后等 20～60 秒，让框架自己拉起插件；插件 `start_timeout_sec` 是 330 秒，最慢等到 330 秒再判断失败。

### 1.4 第三步：确认注册成功，车机上能看到图标

等待后执行验收命令：

```sh
idboss list
# 期望能看到：
# idboss-store-icon      启用=1 自启=1 运行

tail -n 50 /data/idboss/tmp/idboss-store-icon/run.log 2>/dev/null
tail -n 30 /data/idboss/tmp/idboss-store-icon/attach.log 2>/dev/null
```

期望日志里能看到类似：

```text
installed: STORE_MENU_REGISTERED id=... filter=DefaultSimpleGridMenuOrder icon=true
```

或查询状态返回：

```text
STORE_V3_STATUS owned=true grid=true page=false
```

同时检查商店页：

```sh
curl -s -o /dev/null -w 'store_http=%{http_code}\n' http://127.0.0.1:8091/
# 200 正常
```

最后看车机屏幕：退到原厂应用列表（应用网格），找粉色/深色的 **IDBOSS** 图标，点开应该进入 IDBOSS 插件商店。第一次没立刻看到就等 30 秒或退出菜单重新进一次，插件每 30 秒会自检补注册；不要为此重启 HMI。

#### 两边都找不到（情况 C）

先全车搜索残留：

```sh
find /data /data/local/tmp -maxdepth 5 \( -name 'idboss-store-icon*' -o -name 'store7-agent.jar' \) 2>/dev/null
```

- 找到别的备份包：确认是 `idboss-store-icon` 的 `1.0.0` 包后，按情况 B 解压恢复。
- 找不到：从另一台同固件（3001 / HCN1.1.153）已经恢复好的车拷 `/data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz`，或向维护者要这个包；不要从 GitHub 随便找别的 APK 代替。
- 临时仍要用商店：手机/电脑浏览器打开 `http://车机IP:8091`，后台商店不依赖桌面图标。

**备用人工 attach（只在插件没跑、需要排查或应急时用）**

前提：插件目录 6 个文件齐全，且 `/lge/hmi/jvm/bin/java`、`/lge/hmi/jvm/lib/tools.jar` 存在。必须用 root 在车机上执行：

```sh
D=/data/idboss/plugins/idboss-store-icon
PID=""
for p in /proc/[0-9]*; do
  if tr '\0' '\n' < $p/cmdline 2>/dev/null | grep -qx de.vw.mib.MIBMain; then
    case "$(readlink $p/exe)" in */java) PID=${p#/proc/};; esac
  fi
done
[ -n "$PID" ] || { echo "NO_HMI_PID，停手，不要继续"; exit 1; }

/lge/hmi/jvm/bin/java -cp /lge/hmi/jvm/lib/tools.jar:$D/attach-loader.jar \
  carplay.loader.AttachLoader --pid $PID --agent $D/store7-agent.jar \
  --options "$(printf 'install\n/tmp/reply.txt\n%s' $D/store7-agent.jar)"

sleep 3
cat /tmp/reply.txt
```

注意：

- `--options` 必须是**三行**：操作名 `install`、回执文件路径、agent jar 绝对路径；不要加空格或改成一行。
- attach 是异步的，命令本身返回快，**结果看 `/tmp/reply.txt`**，不要只看命令输出。
- 正常恢复优先让 `idboss-store-icon` 的 `run.sh` 自己跑；不要和插件同时重复 attach。
- 成功回执应含 `STORE_MENU_REGISTERED ... filter=DefaultSimpleGridMenuOrder icon=true`。

### 1.5 防止再次消失

```sh
idboss on idboss-store-icon
idboss list | grep idboss-store-icon
# 必须是 启用=1 自启=1 运行
```

如果 `自启=0`，核对 `/data/idboss/plugins/idboss-store-icon/manifest.json` 里应有：

```json
"enabled": true,
"autostart": true,
"entrypoint": "run.sh",
"cleanup_entrypoint": "cleanup.sh"
```

清理规则或清理脚本不要把 `/data/idboss/plugins/idboss-store-icon` 和 `/data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz` 当垃圾删；删之前先看 [IDBOSS商店图标丢失与找回记录-20261231.md](IDBOSS商店图标丢失与找回记录-20261231.md)。

`idboss-store-icon` 的机制是：框架开机拉起 → `run.sh` attach 到 HMI Java 进程注册菜单项 → 写 ready → 每 30 秒查一次，图标掉了自动补。**它不改原厂文件、不重启 HMI、不重启车机。** 正常上下电后约 1 分钟内图标会自己回来。

### 1.6 情况一常见问题

| 现象 | 先查什么 | 怎么处理 |
|---|---|---|
| `idboss list` 有 `store`、8091 200，但屏幕没图标 | 图标插件是否在跑 | `idboss list`、`tail /data/idboss/tmp/idboss-store-icon/run.log` |
| 日志 `NO_HMI_PID` | HMI 还没起来或进程名不同 | 等车机主界面完全出来再试；不要杀 HMI、不要重启 `vw-hmi` |
| 日志 `MISSING_TOOLS_JAR` | `/lge/hmi/jvm/lib/tools.jar` 不存在 | 该固件没有这个入口，停止 attach，不要硬改原厂文件 |
| `START_TIMEOUT` | 车机没进主界面 / 还在启动 | 等 1 分钟；确认车机已在主界面再 `idboss start idboss-store-icon` |
| 点击图标提示/页面空白 | 8091 后台是否正常 | 先 `curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8091/`；不是 200 修 store |
| 图标重复或残留 | 是否有旧注入器/重复插件 | 先停 `idboss-store-icon`；只执行一次 `cleanup.sh` 清掉菜单项，再启动一次插件；不要删原厂文件 |
| 重启后图标又没了 | 插件是否被清理或自启关闭 | 查 `/data/idboss/plugins/idboss-store-icon` 是否存在、`idboss list` 是否 `自启=1` |
| `scp` 多文件时断连接 | 车机对多文件 scp 不稳 | 一个文件一个文件传，或本地 `base64 -w0 文件` 后通过 ssh 写入车机 `base64 -d > 目标文件`，再核对 `md5sum`/`sha256sum` |

---

## 情况二：从来没有装过 IDBOSS，从零开始安装

适用于：车机里还没有 `/data/idboss`，桌面没有 IDBOSS 图标，8091 也打不开。

> 结论先说明：**底座安装包只装“框架 + SSH + 文件管理 8090 + 插件商店 8091”**，装完商店就能用，但**底座默认不带桌面上的 IDBOSS 图标**。要让原厂应用网格出现 IDBOSS 图标，底座装完后还要按情况一的 1.3～1.4 安装 `idboss-store-icon` 图标插件（见 2.8）。

### 2.1 先确认车型和固件能不能装

在车机 root 控制台或 SSH 里确认：

```sh
uname -r
# 应为 4.14.137-* 这一类 ICAS3 内核

test -e /lge/app_ro/network/firewall_rules.IPv4 && echo ICAS3_OK
```

- 适用：ID.3 / ID.4 X / ID.4 CROZZ，2021–2023，ICAS3 车机，软件版本 2xxx / 3xxx；实车验证基线是 3001 / HMI HCN1.1.153 / 1560×700。
- 不适用：ID.S 5.0 系列（Gen2，2024 起）。
- 进不了 root 控制台就别硬装，先解决键盘/转接头问题。

### 2.2 准备东西

| 东西 | 要求 / 说明 |
|---|---|
| U 盘 | FAT32，建议 ≥8GB，普通 U 盘；车机一般挂到 `/tmp/swdlusb` |
| USB 有线键盘 | 必须有线；2.4G 无线键盘经常认不到 |
| Type-C 转 USB-A 母口 / USB 扩展器 | 车机只有一个数据口，**U 盘和键盘要同时插**；建议带 USB-A 母口的 Type-C 一转多 Hub |
| 笔记本/手机 | 生成 SSH 密钥、连车机热点、打开 8091 商店 |
| 底座安装包 | 本仓库 [`packages/IDBOSS-ID4-1.6.14.zip`](../packages/IDBOSS-ID4-1.6.14.zip) |
| 自己的 SSH 公钥 | 笔记本生成，放 U 盘根目录，文件名 `id_ed25519.pub` |
| 可选：图标插件包 | `idboss-store-icon-1.0.0.tar.gz`，只影响桌面图标入口；没有它先只用网页商店 |

底座包校验值在 [`packages/CHECKSUMS.txt`](../packages/CHECKSUMS.txt)，当前 `IDBOSS-ID4-1.6.14.zip` 的 SHA-256：

```text
c0cabb7db32b414cd970569fd16edb9ebbe12929f892d60d2cceec82aefca850  IDBOSS-ID4-1.6.14.zip
```

电脑上下载后先核对：

```sh
sha256sum IDBOSS-ID4-1.6.14.zip
# 或 Windows PowerShell：
Get-FileHash .\IDBOSS-ID4-1.6.14.zip -Algorithm SHA256
```

### 2.3 生成 SSH 密钥并制作 U 盘

电脑上生成密钥（Windows PowerShell / macOS / Linux 都可用 ssh-keygen）：

```sh
ssh-keygen -t ed25519 -C "id4-car" -f ~/.ssh/id4_ed25519 -N ""
```

- 私钥 `id4_ed25519` 留在电脑，不要外发。
- 公钥 `id4_ed25519.pub` 复制到 U 盘根目录，文件名叫 `id_ed25519.pub`（`addkey.sh` 会找 `id_ed25519.pub` 或 `*.pub`）。

把 `IDBOSS-ID4-1.6.14.zip` 解压后，把**里面的文件和文件夹直接放 U 盘根目录**，不要套一层 `IDBOSS-ID4-1.6.5/` 文件夹。U 盘根目录至少应有：

```text
U盘根目录/
  install
  addkey.sh
  rollback
  idboss.sh
  idboss
  store.py
  market.py
  fileman.py
  watchdog.sh
  store_guard.sh
  hud_guard.sh
  web/
  catalog/
  scripts/
  说明.md
  id_ed25519.pub
```

`scripts/` 不要删，里面有 `scripts/hook.sh`、`scripts/addkey.sh` 的备份。文件编码不要改成 CRLF；用原包文件即可。

### 2.4 车机进 root 控制台

1. 车机开机，停在 P 挡，进主界面。
2. 通过 USB Hub **先插 U 盘，再插键盘**（顺序反了偶发认不到 U 盘）。
3. 按 `Ctrl+Alt+F1`（个别固件是 `Alt+F3`）。屏幕变黑是进入控制台，不是死机。
4. 用户名输入 `root`，密码直接回车（出厂空密码）。
5. 输入 `id`，必须看到 `uid=0(root)`。

如果键盘没反应：换 Type-C 转 USB-A 转接头、换 Hub 另一个口、换有线键盘。不要用无线键盘硬试。

### 2.5 确认 U 盘并运行一键安装

```sh
ls /tmp/swdlusb
# 应能看到 install、addkey.sh、store.py 等文件
```

如果没有 `/tmp/swdlusb`：拔插 U 盘等 10 秒再看；仍没有就换 U 盘/换 Hub 口。确认能看到文件后再执行：

```sh
sh /tmp/swdlusb/install
```

等约 1 分钟，屏幕会显示“装完了”。然后看 U 盘根目录的 `安装结果.txt`（如果 U 盘写不进，脚本会写到 `/tmp/安装结果.txt`）：

```sh
cat /tmp/swdlusb/安装结果.txt 2>/dev/null || cat /tmp/安装结果.txt
```

必须满足：

- 没有 `!!` 开头的缺件/失败行（有就先排查，别继续）。
- `sshd单元: active`
- `框架单元: active`
- 22、8090、8091 端口有监听（脚本输出里对应端口数为 1）。
- 出现 `>>> 提权测试通过`。

### 2.6 装自己的 SSH 公钥，重启一次

仍然在 root 控制台执行：

```sh
sh /tmp/swdlusb/addkey.sh
```

必须看到“本次新增 1 条”（如果是重复执行显示已存在且新增 0 条，说明之前已经加过，也可以继续）。如果公钥没放 U 盘根目录会报错，先把 `id_ed25519.pub` 放对再跑。

确认 `安装结果.txt` 无异常后，车停稳在 P 挡，重启一次车机让开机链路生效：

```sh
reboot
```

重启时拔掉 U 盘和键盘。**不要在行驶中重启车机；不要用 `systemctl stop/restart vw-hmi`。**

### 2.7 连车机热点、SSH 和验收

1. 笔记本/手机连车机热点 `My VW xxxx`，确认本机 IP 在 `10.173.189.x` 网段（车机一般是 `10.173.189.1`）。
2. 电脑 SSH 登录：

```sh
ssh -i ~/.ssh/id4_ed25519 -o StrictHostKeyChecking=no root@10.173.189.1
```

3. 进去后逐项验收：

```sh
id
# uid=0(root)

idboss list
# 底座自身应有：netup、fileman、store 等，且在运行

curl -s -o /dev/null -w 'fileman=%{http_code}\n' http://127.0.0.1:8090/
curl -s -o /dev/null -w 'store=%{http_code}\n' http://127.0.0.1:8091/
# 两个都应返回 200
```

4. 手机/电脑浏览器打开：

```text
文件管理：http://10.173.189.1:8090
插件商店：http://10.173.189.1:8091
```

能打开商店页面、能看到插件列表，就说明底座和商店后台已经装好。首次可能列表为空，在商店里点「同步目录」即可拉取仓库清单；车机没有外网时用「上传插件包」离线安装。CarLife 全屏等插件装之前先看各自 README；全屏类不要同时装多个，HUD 插件按 README 要求驻车操作。

5. 断电冷启动复验：正常锁车/下电再上电后，重复第 2、3 步，SSH 和 8091 仍然通，说明开机自启生效。不通过就先看 `/data/idboss/hook.log`、`/data/idboss/idboss.log`，不要直接拆文件。

### 2.8 给新装的底座补上桌面「IDBOSS」图标（可选）

底座 `1.6.8` 不包含 `idboss-store-icon` 图标插件；装完后桌面不会有 IDBOSS 图标，这是正常的。要让原厂应用网格出现图标：

1. 准备图标插件包 `idboss-store-icon-1.0.0.tar.gz`（同固件已恢复好的车机 `/data/idboss/pkgs/` 里有备份，或向维护者索取；不要拿安卓 0.4.x 新版 UI 测试包冒充）。
2. 把包传到车机 `/data/idboss/pkgs/`：

```sh
# 在电脑上执行；scp 不稳时改用 base64 经 ssh 写入
scp -O -i ~/.ssh/id4_ed25519 idboss-store-icon-1.0.0.tar.gz root@10.173.189.1:/data/idboss/pkgs/
```

`scp` 中途断开时：

```sh
# 电脑上
base64 -w0 idboss-store-icon-1.0.0.tar.gz | \
  ssh -i ~/.ssh/id4_ed25519 root@10.173.189.1 \
  'base64 -d > /data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz'

# 车机上核对大小/哈希
ls -l /data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz
```

3. 回到情况一的 1.3～1.4：解压到 `/data/idboss/plugins/idboss-store-icon`，执行 `idboss on idboss-store-icon`、`idboss start idboss-store-icon`，等待日志出现 `STORE_MENU_REGISTERED ... icon=true`，屏幕应用网格出现 IDBOSS 图标。

### 2.9 想全部撤掉（回滚）

在车机 root 控制台或 SSH 执行：

```sh
sh /tmp/swdlusb/rollback
```

该脚本会停掉 IDBOSS/SSH 自启、恢复原厂开机脚本并清理规则。HUD 相关插件如装过，先按对应插件 README 的 `uninstall.sh` 恢复到 `STOCK_OK`。不要手动删除原厂 `/lge` 文件。

---

## 三、通用注意事项和坑（两种情况都看）

1. **红线：禁止 `systemctl stop/restart vw-hmi`。** 本车这个服务可能触发整车重启；我们只允许在 HMI 里做动态注册，不重启 HMI。
2. **全程 P 挡、停稳操作。** 不要在行驶中、充电时或车辆未上电稳定时安装/重启。
3. **IDBOSS 商店不是安卓 APK。** 底座是 Web 控制台 + 插件框架；安卓 `com.idboss.hmitest` 0.4.x 是新版 UI 测试，不是商店，安装它不会恢复商店图标。
4. **8091 正常 ≠ 图标在。** 图标归 `idboss-store-icon` 插件管；商店后台归 `store` 插件管，两者分开检查。
5. **不要随便清理 `/data/idboss/plugins/`。** 特别是 `idboss-store-icon`、`store`、`fileman`、`netup` 以及 `/data/idboss/pkgs/idboss-store-icon-1.0.0.tar.gz`；清理时误删图标插件，就会复现“图标消失”。
6. **改任何脚本或开机钩子前先备份。** `hook.sh`、`wlan_startup.sh` 改错会影响 `wlanmgr.service`，可能导致重启循环；改完先 `sh -n` 语法检查。
7. **传文件优先单文件 scp 或 base64 经 ssh。** 多文件 scp 在这台车机上可能被直接断连接；传完用 `md5sum` 或 `sha256sum` 与本地比对，脚本再 `sh -n`。
8. **attach 看回执，不看返回速度。** `--options` 三行格式不能错，写回执到 `/tmp/reply.txt` 或插件自己的 `reply.txt`，等 1～3 秒读取；看到 `STORE_MENU_REGISTERED` 才算注册成功。
9. **不要重复拉起。** 框架每 20 秒扫描插件，`idboss start` 后等 20～60 秒；插件启动最长需要几十秒，期间不要反复执行 attach 或启动多个实例。
10. **HMI 未就绪时不要硬注入。** 如果日志出现 `NO_HMI_PID`、`START_TIMEOUT`，等车机完全进入主界面后再启动插件；不要杀 HMI 进程。
11. **工具依赖。** `idboss-store-icon` 依赖 `/lge/hmi/jvm/bin/java`、`/lge/hmi/jvm/lib/tools.jar`、HMI 进程 `de.vw.mib.MIBMain`；缺任意一个就停止，不要改用写文件或改原厂 JAR 的方式硬上。
12. **图标掉了先看日志。** 依次看：`idboss list` → `/data/idboss/idboss.log` → `/data/idboss/state/idboss-store-icon.log`（或 `/data/idboss/tmp/idboss-store-icon/run.log`、`attach.log`）→ 原厂应用列表。不要一上来就重装底座。
13. **重启后验证。** 图标是运行时注册的，车机重启后要靠框架+插件重新注册；正常情况下约 1 分钟内回来。若回来不了，确认 `idboss-core.service` active、插件目录存在、manifest 里 `enabled/autostart` 为 true。
14. **详细找回记录**：见 [IDBOSS商店图标丢失与找回记录-20261231.md](IDBOSS商店图标丢失与找回记录-20261231.md)；从零安装底座细节见 [车友安装指南.md](车友安装指南.md) 和 [实跑记录-U盘键盘笔记本SSH.md](实跑记录-U盘键盘笔记本SSH.md)。
