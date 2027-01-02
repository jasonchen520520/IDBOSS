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
- 这两个备份已随 `packages/IDBOSS-ID4-1.6.11.zip` 的 `scripts/` 目录一起放进底座包；U 盘根目录仍有可直接执行的 `addkey.sh`。

维护步骤见 [../docs/实跑记录-U盘键盘笔记本SSH.md](../docs/实跑记录-U盘键盘笔记本SSH.md) 第 8.5 节。

## check_version.sh —— 版本串一致性自检（只读）

一条命令查全部插件：`manifest.json` / `rules.json` / `run.sh` 头注释 / 二进制内建版本串 / `index.json` 这五处版本号对不对得上，有一处不一致就非零退出。

```sh
sh scripts/check_version.sh
```

发版前必跑。二进制里的版本串是“包含”弱校验（Go 会把字符串常量并池），最终以车机 `curl -s http://127.0.0.1:47700/health` 的 `version` 为准。

## bump_voice_expand.sh —— 语音扩展包一处改版本，全链路跟着走

```sh
sh scripts/bump_voice_expand.sh 0.3.1 --bin /path/to/arm64/voice-expand
sh scripts/bump_voice_expand.sh 0.3.1 --bin /path/to/bin --no-pack   # 只改版本串不打包
```

干的事，顺序固定：

1. **先验二进制**：二进制里找不到新版本号就退出（防止“包升了、程序里还是老版本”这种坑再现）；
2. 写 `plugins/voice-expand/VERSION`，改 `manifest.json`、`rules.json`、`run.sh` 第 2 行注释；
3. 换 `bin/voice-expand`；
4. 打 `packages/IDBOSS-ID4-语音扩展包-<版本>.tar.gz`（顶层 `voice-expand/`；**同名包已存在直接拒绝**，版本号必须往上走）；
5. 回写 `index.json` 的 `version` / `file_url` / `size` / `sha256`，补 `packages/CHECKSUMS.txt`；
6. 收尾自动跑 `check_version.sh` 与 `check_packages.sh`，任一不过就非零退出。

源码侧的 `const pluginVersion`、`rules.go` 的 `Version` 仍要自己改（源码不在本仓库），改完 `go build` 再跑本脚本——如果忘了改源码，第 1 步就会拦住。
