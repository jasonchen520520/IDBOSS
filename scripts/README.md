# scripts 脚本

## hook.sh —— 开机自启钩子（车上路径 `/data/lge/wlan/hook.sh`）

车机开机被拉起的自启脚本，三个分支：

| 参数 | 作用 |
|---|---|
| `--serve` | 后台持久 SSH：等防火墙、生成主机密钥、放行网段、起 `sshd -D` 在 22 |
| `--adb` | AGL→Android 5555 ADB 通道：放隔离链规则 + socat 自愈守护 |
| （无参/`hook`） | 开机触发器：放行 4445 裸 shell、拉起 sshd-persistent、调用 BetterMEB boot（车上有装才生效）、CFS 兜底错峰启动 |

**上车前必改**：`ALLOW_SUBNET`（车机热点网段）、`ANDROID_IP`（Android 侧 IP）、`ADB_PORT`。

**改前备份**：`cp /data/lge/wlan/hook.sh /data/lge/wlan/hook.sh.bak`。
**铁律**：每行调用后台 `&`，不能阻塞或改变退出码，否则 `wlanmgr.service` 失败触发 `reboot-immediate` 重启循环。
改完 `sh -n hook.sh` 查语法再重启验证。

## addkey.sh —— 把 U 盘公钥加进车机 SSH 授权（车上跑 `sh /tmp/swdlusb/addkey.sh`）

从 U 盘根目录找 `id_ed25519.pub`（或任意 `*.pub`），追加到 `/data/lge/ssh/authorized_keys`。装完底座不跑它 SSH 会 `Permission denied`。

## 重要文件保留说明

- `hook.sh`（车机 `/data/lge/wlan/hook.sh`）：**SSH `--serve` 与 ADB `--adb` 都靠它，不能删**。
- `addkey.sh`：SSH 登录授权入口，不能删。
- 这两个备份已随 `packages/IDBOSS-ID4-1.6.1.zip` 的 `scripts/` 目录一起放进底座包；U 盘根目录仍有可直接执行的 `addkey.sh`。

维护步骤见 [../docs/实跑记录-U盘键盘笔记本SSH.md](../docs/实跑记录-U盘键盘笔记本SSH.md) 第 8.5 节。
