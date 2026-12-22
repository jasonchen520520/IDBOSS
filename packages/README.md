# 安装包下载区

这里只放**底座一键包**和**已上架 IDBOSS 商店的 2 个插件包**。未实车验证的 19 个插件包全部移到 `packages/unverified/` 留档，**不上架、不提供车友安装**。

> **规则：没核实能上车的插件，一律不上架 IDBOSS 商店。** 商店只认 `status=verified`；同步目录只会出现下面 2 个插件，两个只能二选一，不能同时启用。
> **第一次装、不知道从哪一步开始：先看 [车友安装指南](../docs/车友安装指南.md)，再按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 一步一步做。**
> 版权归原作者；刷机有风险，保留 SSH/键盘退路。

## 零、首次必装：IDBoss 底座（不含插件）

| 文件 | 版本 | 大小 | SHA-256 | 里面有什么 |
|---|---|---|---|---|
| [IDBOSS-1.1.zip](IDBOSS-1.1.zip) | 1.1（已更新：商店只放行 verified） | 见 CHECKSUMS | 见 [`CHECKSUMS.txt`](CHECKSUMS.txt) | `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`fileman.py`、`watchdog.sh`、`web/index.html`、只含 2 个上架插件的 `catalog/plugins.tsv`、安装说明 |

**这是车友从零开始的第一步，不是插件**：装完才有 root SSH、8091 商店、8090 文件管理和开机自启守护。把 zip 解压后全部文件放到 U 盘根目录，再按 [车友安装指南](../docs/车友安装指南.md) 执行 `sh /tmp/swdlusb/install` 和 `sh /tmp/swdlusb/addkey.sh`。

## 一、IDBOSS 商店已上架插件包（只 2 个）

| 文件 | 插件 | 版本 | 大小 | 适用固件 | 状态 | SHA-256（完整见 CHECKSUMS.txt） |
|---|---|---|---|---|---|---|
| [carplay-carlife-fullscreen-v6-2.2.tar.gz](carplay-carlife-fullscreen-v6-2.2.tar.gz) | CarPlay / CarLife 全屏 V2.2 | 2.2 | 54 KB | 3001 | ✅ 已实车验证 | `690433ec…6bb6` |
| [carlife-fullscreen-0.1.2.tar.gz](carlife-fullscreen-0.1.2.tar.gz) | CarLife 全屏（元宝上游 0.1.2） | 0.1.2 | 16 KB | 3001 | ✅ 已实车验证 | `b5c186b8…6441` |

- 在线安装：车机 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 只看到这 2 个 →「在线安装」→ 回「插件」页点「启用」。
- 具体步骤、验收、停用/卸载看 [已上架插件操作流程](../docs/已上架插件操作流程.md)。
- 两个只能二选一启用，不要同时开。

## 二、未上架验证档案（19 个，不进商店，不给车友装）

`auto-day-night`、`smartlight-agl` 装过车但功能未逐项验证；其余 17 个未实车验证。**全部不在 `index.json` 和底座目录，商店同步不到**，包只留在 [`unverified/`](unverified/) 供内部继续验证；每个的限制和坑见 [插件能不能用总表](../docs/插件能不能用总表.md)。

HUD 注入底座 [`hud-inject-1.0.tar.gz`](hud-inject-1.0.tar.gz) 也只供未上架的 HUD 验证用；**当前 2 个上架插件都不依赖它，普通车友不用装**。

## 三、手动工具 / 旧包（不进在线市场）

| 文件 | 用途 | 说明 |
|---|---|---|
| [vw-http-3001-net-suite.tar.gz](vw-http-3001-net-suite.tar.gz) | 3001 联网补丁 + 应用白名单管理 APK | **未实车验证、不是插件包**，无 manifest，不能由商店安装。按 [说明](../plugins/vw-http-3001-net-suite/README.md) 手动部署，改错会断网，风险高。 |
| [carplay-carlife-fullscreen-2.2.tar.gz](carplay-carlife-fullscreen-2.2.tar.gz) | V2.2 全屏手动旧版 | 只保留给 `/vw/carplay-fs` 手动部署对照；车友请用上架包 `carplay-carlife-fullscreen-v6-2.2.tar.gz`。 |
| [carplay-fullscreen-0.1.0.tar.gz](carplay-fullscreen-0.1.0.tar.gz) | 旧 CarPlay 全屏 | 已被 V2.2 接替，不推荐安装。 |

## 四、只有源码、不能在线安装的搬运目录

| 目录 | 原因 |
|---|---|
| `plugins/vw-id-vwhub` | 缺原厂 `hmi.jar`、`osgi.jar`，编不出可运行 agent jar；不伪造安装包，留源码与编译步骤。 |
| `plugins/vw-id-dvr-panel` | 同样缺原厂 `hmi.jar`、`osgi.jar`，Java agent 无法编译；只留源码。 |
| `plugins/carlife-res`、`plugins/hud360`、`plugins/carlife-fullscreen-opt` | 诊断脚本/构建脚本/只读探针，不是插件包。 |
| `plugins/traffic-countdown` | 仅说明文档，无安装包。 |

## 校验

所有包的 SHA-256 在 [`CHECKSUMS.txt`](CHECKSUMS.txt)。校验方法：

```sh
cd packages
sha256sum -c CHECKSUMS.txt
```