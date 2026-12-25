# IDBOSS 底座安装 + HUD 歌词同步 0.1.9 接入 IDBOSS + 亮度调节（2026-12-25 实车记录）

> 适用：ID.4 CROZZ / ICAS3 Gen1 / 固件 3001 / HMI HCN1.1.153 / 1560×700 / 原厂 AR-HUD。
> 目标车 IP：`10.173.189.1`（车机热点网关），SSH 端口 22。所有操作**驻车 P 挡**；**禁止整机 reboot，禁止 `systemctl restart vw-hmi`**。

---

## 0. 先说清楚：IDBOSS 是什么

- IDBOSS 底座是 **Web 控制台**，不是安卓 APK，也不会在车机桌面多出一个图标：
  - `http://<车机IP>:8090/` 文件管理
  - `http://<车机IP>:8091/` 插件商店 / 控制台（同步目录、启停插件、查看日志）
  - `http://<车机IP>:8100/panel` HUD 歌词亮度/开关面板
- 本车已装：IDBOSS 1.1 底座（适配 3001）+ Python 3.11 独立运行环境 + `hud-lyric-sync 0.1.9` 插件登记，`idboss status` 显示 `hud-lyric-sync 运行`。
- 本车**没有**安装/启用自建桌面壳 `aurora-skin`（此前白屏，未解决，不影响本套功能）。

---

## 1. 要准备什么

| 准备项 | 说明 |
|---|---|
| root SSH | 已有 `id4_ed25519` 私钥；车机 SSH `root@10.173.189.1` |
| 电脑连车机热点 | 电脑与车机同一网段，才能直连 8090/8091/8100；Windows 的 scp 要加 `-O` |
| `idboss-deploy-3001.tar.gz` | 本仓库 `packages/idboss-deploy-3001.tar.gz`（底座 + 本车适配 + HUD 插件 manifest + py311 安装脚本） |
| `py311.tar.gz` | `cpython-3.11.18+20261215-aarch64-unknown-linux-gnu-install_only_stripped.tar.gz`（28,926,096 字节）；放到车机 `/tmp/py311.tar.gz` |
| 已装 HUD 本体 | `/data/local/hud/hud_watcher.sh` 为 0.1.9 v5（md5 `c875bd0e0b51d0d03679c5a98675477e`） |
| ADB | 不需要；本车 3001 只对外开 22（SSH）/4445（裸 shell），没开 5555 |

---

## 2. 安装步骤（照抄即可）

```sh
# 电脑上先传两个文件到车机
scp -O -i id4_ed25519 idboss-deploy-3001.tar.gz root@10.173.189.1:/tmp/idboss-deploy.tar.gz
scp -O -i id4_ed25519 py311.tar.gz root@10.173.189.1:/tmp/py311.tar.gz

# 上车机 root shell
mkdir -p /tmp/idboss-deploy
tar -xzf /tmp/idboss-deploy.tar.gz -C /tmp/idboss-deploy
cd /tmp/idboss-deploy

# 1) 先装 Python 3.11（车机自带 Python2.7 是裁剪版，缺 json/shutil/cgi/socket）
sh install-py311.sh /tmp/py311.tar.gz
# 期望输出：Python 3.11.18 / PY3_OK

# 2) 装 IDBOSS 底座（写 /data/idboss、写 boot-root 钩子、放行 iptables 8090/8091/8100）
sh install-idboss-base.sh
# 期望输出：IDBOSS base installed

# 3) 把 HUD 歌词 0.1.9 登记进 IDBOSS
sh install-idboss-hud-plugin.sh
# 期望输出：HUD plugin manifest installed: /data/idboss/plugins/hud-lyric-sync
```

启动后等约 30 秒（`idboss.sh` 要等 HMI 进程 pid 再拉插件；`py311` 启动 `store.py` 约 1～2 秒）。

---

## 3. 验收（逐条核对）

```sh
# 进程与端口
ps -ef | grep -E 'idboss.sh|watchdog.sh|store.py|fileman.py' | grep -v grep
netstat -ltn | grep -E ':8090|:8091|:8100'
# 本机 HTTP
for u in 8090/ 8091/ 8091/api/state 8100/state 8100/panel; do
  printf '%s -> ' "$u"; curl -s -o /dev/null -w '%{http_code}\n' --max-time 15 "http://127.0.0.1:$u"
done
# 插件状态
/data/idboss/idboss status
# 期望看到：fileman 运行、store 运行、hud-lyric-sync 运行
```

- 电脑浏览器：`http://10.173.189.1:8091/` 能打开插件页，能看到「IDBOSS HUD 歌词同步（ID.4 3001）0.1.9」。
- 手机连车机热点：`http://10.173.189.1:8100/panel` 能打开亮度面板。
- 开机自启：`/lge/app_rw/wlan/boot-root.sh` 里同时保留 `IDBOSS-GUARD`、`IDBOSS-CFS`、`IDBOSS-HUD`、`IDBOSS-CORE` 钩子；`IDBOSS-CORE` 调 `/data/idboss/start-idboss.sh`。

---

## 4. 亮度怎么调（车机/手机/语音）

### 4.1 已实测可用：手机或电脑浏览器面板

- 地址：`http://<车机IP>:8100/panel`（本车 `10.173.189.1`）
- 功能：开关歌词、0～255 亮度滑条、「回到自动（白天/夜间）」
- 手机建议：连车机热点后打开该页 → 浏览器菜单「添加到主屏幕」，以后点一下就能调。
- 也可直接调接口：

```sh
curl 'http://10.173.189.1:8100/state'          # 看当前 enabled/level/effective
curl -X POST 'http://10.173.189.1:8100/level?level=160'
curl -X POST 'http://10.173.189.1:8100/level?level=auto'
curl -X POST 'http://10.173.189.1:8100/on'
curl -X POST 'http://10.173.189.1:8100/off'
```

### 4.2 语音调亮度的实话

- **车机原厂语音不能加自定义指令**（“歌词亮一点”做不到）：原厂 NLU 封闭、没有自定义词表/回调入口，已反编译核实。
- **车机中控触摸下拉面板也做不到**：系统没有 `wl_seat`，触摸走 `/dev/css` 私有设备，第三方进程收不到。
- 目前可落地的“语音”路线只有手机端：用手机语音助手/快捷指令（如 Siri 快捷指令「打开 URL」、小爱/其他快捷方式工具）打开 `http://10.173.189.1:8100/level?level=160` 这类链接。**这条未在本车实机验证**，只作为可选玩法；最稳还是 4.1 的面板。
- 原厂 HUD RSI 自带的 `actionArHud/brightnessValue` 调的是原厂投影层，**不是**我们叠加的歌词层，不能混用。

---

## 5. 本车真实踩过的坑（避坑清单）

1. **车机 Python2.7 被裁过**：`/usr/lib/python2.7` 缺 `json/shutil/cgi/socket/threading/zipfile/tarfile` 等，`store.py`、`fileman.py` 起不来；必须用 `/data/idboss/py311/bin/python3` 跑。`idboss.sh`/`idboss` 里的 `mget` 也改成 py311，并在 manifest `run` 写死 py311 路径。
2. **BusyBox tar 不支持 `--strip-components=1`**：解压 py311 用 `tar -xzf` 后把 `python/*` 移到 `/data/idboss/py311/`，再删 `python/` 空目录。
3. **`HTTPServer.server_bind` 会调 `socket.getfqdn("0.0.0.0")`，车机无 DNS 卡 10.5 秒**：`store.py` 已重写 `ThreadingServer.server_bind`，跳过 getfqdn，8091 秒起。
4. **插件市场第一次拉远程 index 会被 DNS 卡约 13 秒**：已缩短超时并把失败冷却改 300 秒；首次打开 8091 若慢一次，后续刷新是 0 秒；车机无外网时页面只显示本地插件，属正常。
5. **`start-idboss.sh` 不能用整条 cmdline 子串判断已运行**：会把 ssh 命令自身误判成“idboss 已运行”而不启动；已改成直接拉起，单实例靠 `idboss.sh` 内部 `flock`。
6. **杀进程别用通配整条命令**：`case "$cmdline" in *"store.py"*)` 会把正在执行这段脚本的 ssh shell 一起杀掉；只按精确 cmdline 前缀匹配。
7. **车机 Python 环境变量 PYTHONPATH 别指向 py2 的 pylib**：会污染 py311 的 stdlib `json`；py311 不需要 pylib。
8. **改 `/lge/app_rw/wlan/boot-root.sh` 必须 `cat 新文件 > 原文件` 保留 SMACK**；改完 `sh -n` 验语法，钩子必须后台 `&`，不能影响原脚本退出码（原厂有 `reboot-immediate`）。
9. **屏幕上看不到 IDBOSS 图标是正常的**：IDBOSS 是 Web 控制台，不是桌面 App；之前 `aurora-skin` 自定义桌面白屏、`HMI_PID_NOT_FOUND` 问题未解决，不要把它当 IDBOSS 本体。
10. **8100/8090/8091 外部访问**：daemon 本身监听 `0.0.0.0:8100`，但需要 iptables 放行 + 电脑/手机在车机热点同网段；本车 `10.173.189.x` 实测 8090/8091/8100 全部 200。
11. **HUD 守护红线不变**：未连 CarLife、没播放时只读探测或清屏，绝不重启 AR；只有 `playbackState=playing` 且 AR 非 active 才校验 `FailureAction=none` 后重启 `arcreator.service` 单服务；不重启 `vw-hmi`、不整机重启。

---

## 6. 版本与文件指纹

| 文件 | 版本 | SHA-256 |
|---|---|---|
| `packages/idboss-deploy-3001.tar.gz` | 本车适配 2026-12-25 | `34d347fd8065d8456a7ab55f95691a42cc493bfff554c92a7f958306467d7208` |
| `packages/hud-lyric-sync-0.1.9-idboss.tar.gz` | 0.1.9 IDBOSS 插件登记包 | `92f925ede3d022ce5f2710467bf746b1243d5a3ef7ace17aef98876f05fb2e8d` |
| `packages/hud-lyric-sync-0.1.9.tar.gz` | 0.1.9 HUD 本体 | `ef84fe5357a2d4c95731952abff8902a82d90b96f426b341c336035672af5f9b` |
| 车机 `hud_watcher.sh` v5 | 0.1.9 | md5 `c875bd0e0b51d0d03679c5a98675477e` |

---

## 7. 回滚/停用（安全做法，不要动整机）

- 停 HUD 插件登记：`/data/idboss/idboss stop hud-lyric-sync`（只是 IDBOSS 不再托管，不会杀死已在本体链路上的歌词）。
- 停 IDBOSS 底座：杀 `/data/idboss/idboss.sh`、`/data/idboss/watchdog.sh` 及 `store.py`/`fileman.py`；把 `/lge/app_rw/wlan/boot-root.sh` 里 `# >>> IDBOSS-CORE >>>` 到 `# <<< IDBOSS-CORE <<<` 那段钩子删掉（用 `cat 新文件 > 原文件` 保留 SMACK），并保留 `IDBOSS-HUD`/`IDBOSS-GUARD`/`IDBOSS-CFS`。
- 备份：安装前 `/data/idboss/boot-root.sh.bak_before_idboss_core`；不要删除 `/data/local/hud/` 下原有文件。
