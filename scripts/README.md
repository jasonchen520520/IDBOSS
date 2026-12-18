# scripts 脚本

## hook.sh —— 开机自启钩子（车上路径 `/data/lge/wlan/hook.sh`）

车机开机被拉起的自启脚本，三个分支：

| 参数 | 作用 |
|---|---|
| `--serve` | 后台持久 SSH：等防火墙、生成主机密钥、放行网段、起 `sshd -D` 在 22 |
| `--adb` | AGL→Android 5555 ADB 通道：放隔离链规则 + socat 自愈守护 |
| （无参/`hook`） | 开机触发器：放行 4445 裸 shell、拉起 sshd-persistent、调用 BetterMEB boot（车上有装才生效）、SmartLight/CFS 兜底错峰启动 |

**上车前必改**：`ALLOW_SUBNET`（车机热点网段）、`ANDROID_IP`（Android 侧 IP）、`ADB_PORT`。

**改前备份**：`cp /data/lge/wlan/hook.sh /data/lge/wlan/hook.sh.bak`。
**铁律**：每行调用后台 `&`，不能阻塞或改变退出码，否则 `wlanmgr.service` 失败触发 `reboot-immediate` 重启循环。
改完 `sh -n hook.sh` 查语法再重启验证。

维护步骤见 [../docs/实跑记录-U盘键盘笔记本SSH.md](../docs/实跑记录-U盘键盘笔记本SSH.md) 第 8.5 节。
