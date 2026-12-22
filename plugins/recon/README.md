# recon — 车机环境侦察

## 状态：❌ 未实车验证

只是侦察脚本，**没有在车上跑通过**。只读，不改东西。**刷机有风险，自负**。

## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/recon-0.1.0.tar.gz`](../../packages/recon-0.1.0.tar.gz)（0.1.0，4.3 KB，SHA-256：`ffbeb9347f05f1b1edf603b77051951a0eb10d6c550d36b03917216504253594`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；只读采集，无额外依赖；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；只读不改系统；只产出证据包，不修故障；产物在 `/data/idboss/state/recon/` 或手动 `recon-out/`。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「全车侦察」→「在线安装」→ 回插件页「启用」。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/recon/` 后 `idboss start recon`。
- **验收**：启用后等采集完成，`idboss logs recon` 无报错；产物在 `/data/idboss/state/recon/`（手动跑则在 `recon-out/`），解压应包含端口、进程、系统与屏幕信息。
- **回滚**：商店插件页点「卸载」；或 `idboss stop recon && idboss off recon`，再删 `/data/idboss/plugins/recon`；采集包不需要可一并删 `/data/idboss/state/recon/`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

## 干什么

把车机上能读到的环境信息一次抓全，用来判断某个功能有没有做的基础：

- 固件版本、内核、机型
- 进程清单、服务端口、systemd 单元
- 屏幕与渲染面尺寸
- 已有日志目录

## 用法

```sh
sh run.sh
```

结果落 `recon-out/`，打包带走分析。

## 什么时候用

接手一台没摸过的车机、或者怀疑某个服务没起来，先跑这个，比一条条敲命令快。
