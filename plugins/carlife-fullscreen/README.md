# CarLife 全屏（元宝官方上游 0.1.2）

来源：`vw-id-headunit-lab/AGL-Apps-Public` 标签 `carlife-fullscreen-v0.1.2`，
只做一件事：手机连 CarLife 后把投屏窗口铺满中控屏。

## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/carlife-fullscreen-0.1.2.tar.gz`](../../packages/carlife-fullscreen-0.1.2.tar.gz)（0.1.2，16 KB，SHA-256：`b5c186b8484bff4d444e4e2d9842b5fdecf881f4ed2fbcb3b9fd559767946441`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；只做 CarLife，3001 已实车验证 attach 成功；**不要和「CarPlay / CarLife 全屏 V2.2」同时启用**；状态 ✅ 已实车验证。
- **能不能用 / 坑**：✅ 能用；和 V2.2 二选一别同时开；只铺 CarLife 不管 CarPlay；建议直接用商店装，手动部署路径 `/data/carlife-fs` 仅旧法。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「CarLife 全屏（元宝上游 0.1.2）」→「在线安装」→ 回插件页点「启用」。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；手动 SSH 部署步骤见本页下方「手动安装」。
- **验收**：连接 CarLife 后投屏内容铺满中控屏、无侧栏；看 `/tmp/carlife-fullscreen/ready` 出现 `READY`、`agent.status` 为 `monitor=started`；断开/退出后恢复原样、无卡死。
- **回滚**：商店插件页点「卸载」；手动部署则停 `run.sh`、删 `/data/carlife-fs`，并恢复 `hmiroot.sh.bak-cfl`（见下方「回退」）。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

## 和 v6（CarPlay/CarLife 全屏 V2.2）怎么选

| | 元宝 0.1.2（本条） | v6 / V2.2 |
|---|---|---|
| 管什么 | 只 CarLife | CarPlay + CarLife 一套 |
| 来源 | 官方上游源码，未改字节码 | Cc v2.1 底 + 我方实车适配 |
| 拉起方式 | IDBoss 商店在线安装/启用，或手动 `run.sh` | IDBoss 商店在线安装/启用 |
| 实车 | 3001 已上车验证 attach 成功 | 3001 实车铺满验证 |

只用 CarLife、想要上游原版，选本条；要 CarPlay 也全屏，用 v6。

## IDBoss 商店在线安装（推荐）

车机打开 IDBoss 商店 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「CarLife 全屏（元宝上游 0.1.2）」→「在线安装」→ 回插件页点「启用」。包已含 `manifest.json` 与入口脚本，商店直接装。

> 注意：不要和「CarPlay / CarLife 全屏 V2.2」同时启用。

## 手动安装（SSH，备用）

1. 把包解到 `/data/carlife-fs/`：`run.sh`、`lifecycle.sh`、`manifest.json`、`cleanup.sh`、`payload/attach-loader.jar`、`payload/carlife-agent.jar`。
2. 拉起：
   ```sh
   PLUGIN_DIR=/data/carlife-fs nohup setsid sh /data/carlife-fs/run.sh </dev/null >/dev/null 2>&1 &
   ```
3. 看 `/tmp/carlife-fullscreen/ready` 出现 `READY`、`agent.status` 为 `monitor=started` 即挂上。
4. 开机自启：在 `/vw/hmiroot.sh` 的 `/vw/hmi/runHMI.sh` 前插一段，开机先 `pkill -f /data/carlife-fs/run.sh` 再按第 2 步拉起；备份 `hmiroot.sh.bak-cfl`。

## 回退

```sh
pkill -f /data/carlife-fs/run.sh
rm -rf /data/carlife-fs
# 删 /vw/hmiroot.sh 里 carlife-fs-hook 段，或从 hmiroot.sh.bak-cfl 还原
```

## 说明

- 官方 manifest 写的 `min_bettermeb_version: 3.2.6` 只是原作者商店的上架要求；IDBoss 不看这个字段，`run.sh` 本身不调 BetterMEB，手动给 `PLUGIN_DIR` 就能跑。
- 只认 CarLife 窗口，不影响 CarPlay、不碰原厂布局。
