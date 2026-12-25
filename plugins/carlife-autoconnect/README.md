# IDBOSS CarLife 自动连接 carlife-autoconnect


## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。

## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/carlife-autoconnect-0.1.2.tar.gz`](../../packages/carlife-autoconnect-0.1.2.tar.gz)（0.1.2，10 KB，SHA-256：`e174cd7ad42e4674320eed8f3f13ce857a662221914f2eb37fbcf9724cb83992`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；**仅在 ID.6 X S2995 / HCN1.1.134 验证，ID.4 3001 未验证、别装**；依赖固件自带 `rsi-send`、`rsi-subscribe`、`flock`，抓包模式还要 `tcpdump` + root；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；**非 2995 别装**；热点/蓝牙没开不动；旧 PID 或旧 hook 不清理会拒绝启动或双实例；默认关自启。
- **上架状态**：✅ 已上架 IDBOSS 商店（用户确认可上架；原有验证状态与限制仍看下面，先看清坑再装）。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「CarLife 自动连接」→「在线安装」→ 回「插件」页点「启用」，再按下面流程验收。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/carlife-autoconnect/` 后 `idboss start carlife-autoconnect`。
- **验收**：手机连车机热点+蓝牙并主动发起无线 CarLife，车机端应自动请求连接，不用在屏幕上手点确认；没出现无线服务时不应无限卡死。
- **回滚**：商店插件页点「卸载」；或 `idboss stop carlife-autoconnect && idboss off carlife-autoconnect`，再删 `/data/idboss/plugins/carlife-autoconnect`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。版权归原作者，镜像留存；上游见下方作者与出处。

### 具体操作流程（照做）

1. 核对固件：**仅 ID.6 X 中国版 S2995 / HCN1.1.134 验证，ID.4 3001 别装**；确认车机有 `rsi-send`、`rsi-subscribe`、`flock`。
2. 如有旧版/旧 hook/旧 service：先在插件页停掉旧版并确认清理完成，删掉 `/data/lge/wlan/hook.sh` 里调用 `carlife-boot.sh` 的四行、停掉旧 `carlife-autoconnect.service`，只留一套实例。
3. 车机热点和蓝牙保持开启；商店同步→在线安装「CarLife 自动连接」→插件页启用（默认关自启，手动启动）。
4. 手机连车机热点+蓝牙并发起无线 CarLife；以车机实际进入 CarLife 且日志出现 `已 connected` 为准，仅 ready 不算成功。
5. 验收：没出现无线服务时不应无限卡死（约 40 秒退出）。
6. 停用/卸载前确认 cleanup.status 为 `CLEAN`；失败保留记录重试；要回退 hook 从备份 `/data/lge/wlan/hook.sh` 恢复。

## 是什么

手机连上车机热点与蓝牙、发起无线 CarLife 后，插件通过车机本地服务请求连接，不用手动点。IDBoss 托管前台进程，默认关自启。

## 作者与出处

作者 **jackyyc**，版本 0.1.2（预发布，修复未出现无线服务时约 40 秒退出的问题）。

## 支持固件

**ID.6 X 中国版 ICAS3 S2995 / HCN1.1.134。ID.4 的 3001 没验证，别装。**

## 前置条件

1. 车机连手机热点、蓝牙也开着；
2. 运行依赖 S2995 的 `rsi-send`、`rsi-subscribe`、`flock`；抓包模式还需 `tcpdump` + root/CAP_NET_RAW（抓包失败自动降级 rsi）。

## 怎么用

1. IDBoss 商店/本地上传装入，默认关自启，手动启动；
2. 手机发起无线 CarLife，插件识别后自动请求连接；
3. **以车机实际进入 CarLife、日志出现 `已 connected` 为准**，就绪不代表手机已连上。

## 避坑 / 已知问题

- 热点或蓝牙没开，它就不动；
- 从 0.1.0 升级：先在 IDBoss 停旧版并确认清理完成，再传新版；旧 PID 残留时新版报冲突拒绝启动；
- 从 hook 自启切换：先备份 `/data/lge/wlan/hook.sh`，移除调用 `carlife-boot.sh` 的四行，停掉旧 `carlife-autoconnect.service`，保持一套实例；
- 默认关自启，每次上车手动开或自己开自启；
- 不是 2995 的车别装。

## 风险与回退

- 停止后检查 `$PLUGIN_TMP_DIR/cleanup.status`，`CLEAN` 才能升级/卸载/切回 hook；`FAILED` 保留记录可重试；
- 回退 hook：停并禁用插件，从备份恢复 `hook.sh` 的 CarLife 调用，原厂脚本无需改动；
- 本仓库未实车验证，上车先关自启观察。
