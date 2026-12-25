# IDBOSS 控制台 bench-console


## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。

## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/bench-console-1.0.3.tar.gz`](../../packages/bench-console-1.0.3.tar.gz)（1.0.3，25 KB，SHA-256：`1c91bb68daa2b452fa11fe2f9a6197e1d56738c888e9c876a166537139dc00b6`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；**仅 SW3001 / HCN1.1.153**；要敲命令需插 USB 有线键盘；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；装完没反应先等够 5 分钟、别反复重装；不支持 `vim`/`top`；停止后等 `cleanup.status=CLEAN` 再卸载/换版，失败查 `/tmp/bench-console-attach.log`；车机重启后图标没了需重启插件。
- **上架状态**：✅ 已上架 IDBOSS 商店（用户确认可上架；原有验证状态与限制仍看下面，先看清坑再装）。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「终端控制台」→「在线安装」→ 回「插件」页点「启用」，再按下面流程验收。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/bench-console/` 后 `idboss start bench-console`。
- **验收**：HMI 重启后 30 秒内应用网格出现「控制台」入口；插 USB 键盘能输入命令并看到回显；停用后入口消失。
- **回滚**：商店插件页点「卸载」；或 `idboss stop bench-console && idboss off bench-console`，再删 `/data/idboss/plugins/bench-console`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。版权归原作者，镜像留存；上游见下方作者与出处。

### 具体操作流程（照做）

1. 确认固件 **SW3001 / HCN1.1.153**；插好 USB 有线键盘；确认原厂 HMI 已加载。
2. 车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「终端控制台」→「在线安装」→ 回「插件」页点「启用」（或 `idboss start bench-console`）。
3. 注入最长等 **5 分钟（330 秒）**，别反复重装；就绪后应用网格出现「控制台」图标。
4. 点开图标，用 USB 键盘敲命令看回显；**不支持 `vim`、`top` 等交互程序**。
5. 车机重启后图标会消失，重新启动插件即可；停止插件后图标自动移除。
6. 停用/卸载前确认 `cleanup.status` 为 `CLEAN`（`/data/idboss/tmp/bench-console/cleanup.status`；失败查 `/tmp/bench-console-attach.log`），再点「卸载」。

## 是什么

在原厂应用网格里加一个「控制台」入口，插 USB 键盘就能在车机屏幕上敲 shell 命令、看回显，不用再进 root 控制台。运行时通过 Java Attach + CIO 注入，停止插件后移除图标与页面，不改原厂文件。

## 作者与出处

作者 **Kingman**，版本 1.0.3，上游 icas3-console，自编代码 MIT。

## 支持固件

**仅 SW3001 / HCN1.1.153。**

## 前置条件

1. 车机已装 IDBoss（已兼容官方插件包，不需要 BetterMEB）；
2. 原厂 HMI 已正常加载。

## 怎么用

1. 商店上传包装上，点「启用」或 `idboss start bench-console`；
2. 它要花时间往 HMI 注入，**最长等 5 分钟（官方超时 330 秒）**，等写 ready 才算成；
3. 成后应用网格多一个控制台图标，点进去接 USB 键盘即可。

页面是行式终端，**不支持 `vim`、`top` 等交互程序**。

## 会不会消失

**会，这是正常的。** 运行时注入，停止插件或重启车机后自动消失。它自己每 30 秒查一次注入还在不在，丢了会自己重注入；但车机重启后得重新 `idboss start`，或开自启。

## 避坑 / 已知问题

- 装完没反应：多半注入还没完成，**等够 5 分钟再说，别反复重装**；
- 车机重启后图标没了：重新启动插件即可；
- 与红绿灯类插件可共存，不冲突；
- 停止后先确认 `$PLUGIN_TMP_DIR/cleanup.status` 为 `CLEAN` 再卸载/换版；清理失败记 `FAILED`，查 `/tmp/bench-console-attach.log` 后重试，重启 HMI 会清掉运行时注入。

## 风险与回退

- 纯运行时注入，停止即移除，不替换原厂 JAR；
- 本仓库未实车验证，上车先关自启观察。
