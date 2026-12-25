# IDBOSS vw-id-carlife-white-border-fix（CarLife 白圆角描边去除）


## 这个插件干什么用

去掉大众 MEB 车机（ID. 系列）CarLife 投屏画面外面那圈白色圆角描边。不改固件、不刷机、不动只读分区。

## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/vw-id-carlife-white-border-fix-0.1.0.tar.gz`](../../packages/vw-id-carlife-white-border-fix-0.1.0.tar.gz)（0.1.0，60 KB，SHA-256：`2274a992c6fc9017562d4ed7f81a75fe2e8ec0e10ce736c3f3118b70412203a7`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；仅 ID.3 2976 实车验证，**ID.4/3001 未验证**；先确认 `/lge/hmi/jvm/bin/java` 存在；先跑 `scripts/probe.sh`，确认 `borderImage=1772`、`borderImageColor=0xffffffff`、`borderImageMode=0` 再装；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未在 ID.4 验证；探针三项对不上就别装；固件/车型不对可能无效或 HMI 异常，重启可恢复；两种方案别同时开。
- **上架状态**：✅ 已上架 IDBOSS 商店（用户确认可上架；原有验证状态与限制仍看下面，先看清坑再装）。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「CarLife 白圆角描边去除」→「在线安装」→ 回「插件」页点「启用」，再按下面流程验收。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/vw-id-carlife-white-border-fix/` 后 `idboss start vw-id-carlife-white-border-fix`。
- **验收**：连接 CarLife 后投屏外圈白色圆角描边消失；停用插件或重启车机恢复原状；探针三项字段对不上时不要硬装。
- **回滚**：商店插件页点「卸载」或「停用」；手动部署跑 `scripts/uninstall.sh`，重启车机即恢复原厂。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。上游作者与仓库见下方「上游溯源」。

### 具体操作流程（照做）

1. 核对固件：仅 ID.3 / 2976 实车验证，ID.4/3001 未验证；先确认 `/lge/hmi/jvm/bin/java` 和 `tools.jar` 存在。
2. SSH 跑只读探针 `scripts/probe.sh`，确认三项对得上再装：`borderImage=1772`、`borderImageColor=0xffffffff`、`borderImageMode=0`；对不上就别装。
3. 车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「CarLife 白圆角描边去除」→「在线安装」→「启用」；插件会自动等 HMI 并注入 `border-fix.jar`。
4. 连接 CarLife，看投屏外圈白色圆角描边是否消失；停用后重启车机恢复原状，重启车机后插件会重新注入。
5. **两种方案（运行时注入 / 资源替换）只能选一个，不要同时开**；资源替换强依赖固件版本，风险高，需自行备份。
6. 停用/卸载：商店「停用」→「卸载」；手动部署跑 `scripts/uninstall.sh`，重启车机即恢复原厂。

## IDBoss 商店安装

商店「仓库」→「同步目录」→ 找到「CarLife 白圆角描边去除」→「在线安装」→ 点「启用」。入口脚本会自动等 HMI 并调用 `boot.sh` 注入 `border-fix.jar`，HMI 重启后会重新注入；停用后重启车机恢复原状。**仅 ID.3 2976 实车验证，ID.4/3001 未验证，先确认 `/lge/hmi/jvm/bin/java` 存在。**

## 两种方案（任选其一，不要同时启用）

| 方案 | 做法 | 特点 |
| --- | --- | --- |
| 方案一（默认）运行时内存修改 | JDK Attach 注入 `border-fix.jar`，常驻把 `Canvas.borderImageMode` 置为 `-1` | 不写文件，重启即恢复，版本兼容性较好 |
| 方案二 资源替换（治本） | 在 `viewhandler.jar` 的 `Cm_429C__0.class` 中把 `borderImageMode` 的 `iconst_0` 改成 `iconst_m1` | 不依赖常驻扫描，但强依赖固件版本，需自行备份部署 |

## 目录与源码位置

| 路径 | 内容 |
| --- | --- |
| `assets/agent/src/` | `AttachLoader.java`（注入加载器）、`BorderFix.java`（运行时改描边模式）、`BorderProbe.java`（只读探针） |
| `assets/agent/*.jar` | 编译好的 `attach-loader.jar`、`border-fix.jar`、`probe-readonly.jar` |
| `scripts/` | `install.sh` / `install_hook.sh` / `probe.sh` / `verify.sh` / `remove_hook.sh` / `uninstall.sh` |
| `references/` | 资源替换原理、技术笔记、排障、验证记录 |
| `ORIGINAL-README.md` | 上游原始说明（含实车验证机型、探针判定字段） |

## 关键判定字段（探针只读，不写）

跑 `scripts/probe.sh`，对上以下三项再装：`borderImage = 1772`、`borderImageColor = 0xffffffff`、`borderImageMode = 0`。对不上说明描边不是同一个 widget 画的，本方案不适用。

## 上游溯源

- 上游作者：`copyleft-1`
- 上游仓库：https://github.com/copyleft-1/vw-id-carlife-white-border-fix
- 语言：Java / Shell
- 搬运到 IDBOSS：`jasonchen520520`，源码原样保留。

## 状态与风险

- **已实车验证**：大众 ID.3 · 车机软件 2976 · HMI `MIBHMI-STD-H48.6728.13` · 1365×700 中控；**ID.4 / ID.6 / Buzz 及 2978、2995、3001 等版本未验证**。
- 两种方案都需要 root、SSH 免密；先备份、核对车型与软件版本。最坏情况 HMI 异常，重启车机即恢复原样，不会变砖。
- 仅用于个人学习与自有车辆实验，风险自负（见 `DISCLAIMER.md`）。
