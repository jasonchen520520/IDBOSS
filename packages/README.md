# 安装包下载区

只保留 **IDBOSS 底座 1 个 + 插件 4 个（商店包） + 2 个 HUD 完整源码包**。旧版/有 bug 的 CarLife 全屏包（V2.2 / V2.8 / 上游 0.1.2）已全部删除，不再提供下载。

> 第一次装先看 [车友安装指南](../docs/车友安装指南.md)，再按 [已上架插件操作流程](../docs/已上架插件操作流程.md) 和每个插件的 `README.md` 做。完整 SHA-256 见 [`CHECKSUMS.txt`](CHECKSUMS.txt)。

## 一、底座（首次必装）

| 文件 | 版本 | 大小 | SHA-256 | 说明 |
|---|---|---|---|---|
| [IDBOSS-1.1.zip](IDBOSS-1.1.zip) | 1.1（2026-12-28 清理：catalog 只保留 4 个插件） | 51,498 B | `51e0336fc644708b0f9efae3eb48e54d7fc8ec39b6bd50aa162a79c9c247d942` | 内含 `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`fileman.py`、`watchdog.sh`、`web/index.html`、4 个插件的 `catalog/plugins.tsv`、`scripts/hook.sh`/`scripts/addkey.sh` 关键备份、说明文件；解压到 U 盘根目录，按《车友安装指南》执行。 |

底座装完提供 root SSH、8091 插件商店、8090 文件管理、开机自启守护。**不是安卓 APK，不会在桌面多图标。**

## 二、IDBOSS 商店包（4 个）

| 文件 | 插件显示名 | 版本 | 大小 | 实车验证状态 | SHA-256 |
|---|---|---|---|---|---|
| [carlife-fullscreen-v14-14.0.tar.gz](carlife-fullscreen-v14-14.0.tar.gz) | IDBOSS CarLife 全屏 V14 | 14.0 | 54,937 B | ✅ 3001/HCN1.1.153/1560×700 实车跑过；两个已知小瑕疵：左上角时间/温度字印、CarLife 图标偏小 | `c5ebe43fa017fa60368a463b57958fcf960f0e7b22a1d6f6642f81ef1ff64924` |
| [weather-card-keepalive-1.0.0.tar.gz](weather-card-keepalive-1.0.0.tar.gz) | IDBOSS 天气常驻卡片 | 1.0.0 | 9,410 B | ✅ 3001/HCN1.1.153 实车验证 | `6309f09197423c09dce408658c8968b6d85932ee1a95fa5eaca9b3bdd2516edb` |
| [hud-bt-lyric-0.1.0.tar.gz](hud-bt-lyric-0.1.0.tar.gz) | IDBOSS HUD 蓝牙歌词 | 0.1.0 | 3,981,391 B | 底层蓝牙歌词 v6.2 实车验证；拆分包待单独复验；仅 3001/HCN1.1.153/AR-HUD；需 Python3.11 | `eecff2e0669beaefa024b44ae1a8ac0b42e894e9c3a935b439bdbefbe61f4199` |
| [hud-carlife-lyric-0.1.0.tar.gz](hud-carlife-lyric-0.1.0.tar.gz) | IDBOSS HUD CarLife歌词 | 0.1.0 | 3,976,909 B | 底层 CarLife 歌词 0.2.9 实车验证；拆分包待单独复验；仅 3001/HCN1.1.153/AR-HUD；不需 Python3.11 | `01138469c4e7a7bab8679d8f1e2fef5a272d8dbe06e91a921ac482dfc9f839be` |

**安装前提（全部 4 个一样）：** 需要 root 权限 + root SSH；**都不需要 ADB**；先装 IDBOSS-1.1 底座（或天气卡片可按 README 纯 SSH 手动装）；HUD 两个歌词插件首次必须由 root SSH 在驻车 P 挡执行插件目录 `install.sh` 装 HUD 注入本体；蓝牙歌词还要先装 `/data/idboss/py311/bin/python3`。

**可共存：**
- CarLife 全屏只留 V14 一版，不要再装任何旧全屏插件（仓库里已全部删除）。
- `HUD 蓝牙歌词` 与 `HUD CarLife歌词` **可同时启用**，各管各的来源。

## 三、HUD 完整源码包（含 `idboss/` 源目录，SSH 手动用）

| 文件 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| [IDBOSS-HUD蓝牙歌词-0.1.0.tar.gz](IDBOSS-HUD蓝牙歌词-0.1.0.tar.gz) | 3,987,273 B | `cd50ceb543dce92403f64eb176d048ba0111cb06675bf957bf290cc35a5c84c3` | 蓝牙歌词完整源码/安装包（含 `idboss/`、`install-py311.sh`、README） |
| [IDBOSS-HUD-CarLife歌词-0.1.0.tar.gz](IDBOSS-HUD-CarLife歌词-0.1.0.tar.gz) | 3,983,085 B | `7d85eb8659063ac0fb84409db4270a110fe17f55445d7af3b7fc34dbcf791e8d` | CarLife 歌词完整源码/安装包（含 `idboss/`、README） |

## 四、校验

```sh
cd packages
sha256sum -c CHECKSUMS.txt
```

所有包均由本仓库当前 `plugins/` 源码重新打包；旧包已删。若校验不一致，不要安装，重新下载。
