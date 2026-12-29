# 安装包下载区

只保留 **IDBOSS ID4 底座 1 个 + 插件 5 个（商店包） + 2 个 HUD 完整源码包**。旧版/有 bug 的 CarLife 全屏包（V2.2 / V2.8 / 上游 0.1.2）已全部删除，不再提供下载。

> 第一次装先看 [车友安装指南](../docs/车友安装指南.md)，再按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 和每个插件的 `README.md` 做。完整 SHA-256 见 [`CHECKSUMS.txt`](CHECKSUMS.txt)。

## 一、底座（首次必装）

| 文件 | 版本 | 大小 | SHA-256 | 说明 |
|---|---|---|---|---|
| [IDBOSS-ID4-1.1.zip](IDBOSS-ID4-1.1.zip) | 1.1（2026-12-28 清理：catalog 保留 5 个插件；商店前端换青春活力皮肤；新增「更新中心」（界面一键更新/回滚、插件全部更新；插件更新后自动重启生效）；GitHub 被墙时自动改走 gh-proxy / jsDelivr 镜像；默认走公共代理 gh-proxy，GitHub 只当仓库；代理不通再回落 GitHub / jsDelivr，所有车友都能直接点；默认走公共代理 gh-proxy，GitHub 只当仓库；代理不通再回落 GitHub / jsDelivr，所有车友都能直接点） | 62,672 B | `d167fea92a464fe2a7239195aa9ff37e9050e0cc2fe5c917a9819bd676a3ee2f` | 内含 `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`fileman.py`、`watchdog.sh`、`web/index.html`、5 个插件的 `catalog/plugins.tsv`、`scripts/hook.sh`/`scripts/addkey.sh` 关键备份、说明文件；解压到 U 盘根目录，按《车友安装指南》执行。 |

底座装完提供 root SSH、8091 插件商店、8090 文件管理、开机自启守护。**不是安卓 APK，不会在桌面多图标。**

## 一·补、老车机升级（不用 SSH / U 盘）

| 文件 | 大小 | 用途 |
|---|---|---|
| [IDBOSS-ID4-底座更新-1.0.1.tar.gz](IDBOSS-ID4-底座更新-1.0.1.tar.gz) | 34,244 B | 当前版：把 8091 商店换成 2.2.0 界面。更新中心一行看清「当前界面 / 最新」、有新版按钮高亮成「更新到 xxxx」；插件卡片和详情直接写「本次更新了什么」。装法：8091 →「同步目录」→「在线安装」，装完 3 秒自动跑一次并重启商店，30 秒后刷新页面即可；老版本没有自动跑时点一次「重启」。 |
| [IDBOSS-ID4-底座更新-1.0.0.tar.gz](IDBOSS-ID4-底座更新-1.0.0.tar.gz) | 32,308 B | 回退版：只换「更新中心」旧界面（界面无「本次更新了什么」、更新中心不比远端版本）。新版界面出问题时装这个回去。 |

覆盖前自动备份 `index.html.bak-时间戳`、`store.py.bak-时间戳`；本机版本不比本包旧时自动跳过，不会把新界面打回旧版。只换这两个文件，不碰原厂组件。


## 二、IDBOSS ID4 商店包（5 个，天气另有 1.0.0 回退包）

| 文件 | 插件显示名 | 版本 | 大小 | 实车验证状态 | SHA-256 |
|---|---|---|---|---|---|
| [IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz](IDBOSS-ID4-CarLife全屏V14-14.1.tar.gz) | IDBOSS ID4 CarLife 全屏 V14 | 14.1 | 56,240 B | 14.1 修复左上角原厂左侧竖栏时间/温度字印（待实车复验）；底层 3001/HCN1.1.153/1560×700 实车跑过；仍有：图标偏小、点进约 0.5 秒拉扯 | `4515665f559b79aaf2170d29505d57969a3d3c719d74455d542557034a16c6b2` |
| [IDBOSS-ID4-天气常驻卡片-1.0.1.tar.gz](IDBOSS-ID4-天气常驻卡片-1.0.1.tar.gz) | IDBOSS ID4 天气常驻卡片 | 1.0.1 | 11,362 B | 1.0.0 底层 3001/HCN1.1.153 实车验证；1.0.1＝v5 提速（出卡 15~30 秒）+ 30 分钟保鲜刷新，脚本自测通过、待实车复验；回退包 1.0.0 仍在本目录 | `65d023ba265843b5fa5befca714bbce3986d5ef0ba83bf892798a93b9a6a4bf6` |
| [IDBOSS-ID4-HUD蓝牙歌词-0.1.1.tar.gz](IDBOSS-ID4-HUD蓝牙歌词-0.1.1.tar.gz) | IDBOSS ID4 HUD 蓝牙歌词 | 0.1.1 | 3,985,940 B | 底层蓝牙歌词 v6.2 实车验证；0.1.1 修复旧歌词残留，待实车复验；仅 3001/HCN1.1.153/AR-HUD；需 Python3.11 | `dd7d4dc4791c7257976b0014a14255728f252cc4eb959d7eb7a4ef6fa3aa271f` |
| [IDBOSS-ID4-HUD-CarLife歌词-0.1.1.tar.gz](IDBOSS-ID4-HUD-CarLife歌词-0.1.1.tar.gz) | IDBOSS ID4 HUD CarLife歌词 | 0.1.1 | 3,981,648 B | 底层 CarLife 歌词 0.2.9 实车验证；0.1.1 修复旧歌词残留，待实车复验；仅 3001/HCN1.1.153/AR-HUD；不需 Python3.11 | `cb16278c88e1cfbae986d6a42ef1da99e99dfc64602fc74b8b163ed268dfdf27` |
| [IDBOSS-ID4-联网体检-1.0.0.tar.gz](IDBOSS-ID4-联网体检-1.0.0.tar.gz) | IDBOSS ID4 联网体检 | 1.0.0 | 4,035 B | ⚠️ 只读诊断件，未实车跑过；不改任何规则 | `0dfac4def9bf6a91ac27900b1332a739eda188606abe26ee8fbc2588d49c35cf` |

**安装前提（全部 4 个一样）：** 需要 root 权限 + root SSH；**都不需要 ADB**；先装 IDBOSS-ID4-1.1 底座（或天气卡片可按 README 纯 SSH 手动装）；HUD 两个歌词插件首次必须由 root SSH 在驻车 P 挡执行插件目录 `install.sh` 装 HUD 注入本体；蓝牙歌词还要先装 `/data/idboss/py311/bin/python3`。

**可共存：**
- CarLife 全屏只留 V14 一版，不要再装任何旧全屏插件（仓库里已全部删除）。
- `HUD 蓝牙歌词` 与 `HUD CarLife歌词` **可同时启用**，各管各的来源。

## 三、HUD 完整源码包（含 `idboss/` 源目录，SSH 手动用）

| 文件 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| [IDBOSS-ID4-HUD蓝牙歌词-0.1.1-完整源码.tar.gz](IDBOSS-ID4-HUD蓝牙歌词-0.1.1-完整源码.tar.gz) | 3,991,547 B | `d504f0f92a07bd5e88fb6da2a383393c5f8fc8551897b9f79a58ce6972692dea` | 蓝牙歌词完整源码/安装包（含 `idboss/`、`install-py311.sh`、README） |
| [IDBOSS-ID4-HUD-CarLife歌词-0.1.1-完整源码.tar.gz](IDBOSS-ID4-HUD-CarLife歌词-0.1.1-完整源码.tar.gz) | 3,986,928 B | `cf28f65c431e147181590d877e391ad47c0d9ac8fb7a5085cb4e0e6ee70ea26c` | CarLife 歌词完整源码/安装包（含 `idboss/`、README） |

## 四、校验

```sh
cd packages
sha256sum -c CHECKSUMS.txt
```

所有包均由本仓库当前 `plugins/` 源码重新打包；旧包已删。若校验不一致，不要安装，重新下载。
