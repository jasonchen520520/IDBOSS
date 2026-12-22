# 安装包下载区

这里放**底座一键包、所有插件的真实安装包和 HUD 注入底座**：每个插件 `.tar.gz` 都含 `manifest.json`、入口脚本和运行文件，IDBoss 商店（`http://<车机IP>:8091`）可以直接从仓库在线安装，也可以下载后本地上传。

> 版权归原作者；能上网时建议优先去原作者 Releases 看最新版。**新插件先别开自启，验收过再开。**
> 全部 21 个市场包已用 IDBoss 商店的真实安装逻辑逐个解包安装验证通过；功能是否已实车验证看「状态」列。
> **21 个里只有 2 个实车验证通过（V2.2 全屏、CarLife 全屏 0.1.2）；`auto-day-night`、`smartlight-agl` 装上车看过界面但功能未逐项验证，其余 17 个未实车验证。每个插件要什么、有哪些坑见 [21 个插件能不能用总表](../docs/插件能不能用总表.md)。**
> **第一次装、不知道从哪一步开始：先看 [车友安装指南](../docs/车友安装指南.md)。**

## 零、首次必装：IDBoss 底座（不含插件）

| 文件 | 版本 | 大小 | SHA-256 | 里面有什么 |
|---|---|---|---|---|
| [IDBOSS-1.1.zip](IDBOSS-1.1.zip) | 1.1 | 46 KB | `a119a16e94ddea5256e4db92ae6ef4906161b9291dfbd2a7e0992b847fda9d93` | `install`、`rollback`、`addkey.sh`、`idboss.sh`、`idboss`、`store.py`、`market.py`、`fileman.py`、`watchdog.sh`、`web/index.html`、`catalog/plugins.tsv`、安装说明 |

**这是车友从零开始的第一步，不是插件**：装完才有 root SSH、8091 商店、8090 文件管理和开机自启守护。把 zip 解压后全部文件放到 U 盘根目录，再按 [车友安装指南](../docs/车友安装指南.md) 第三步执行 `sh /tmp/swdlusb/install` 和 `sh /tmp/swdlusb/addkey.sh`。

## 一、IDBoss 商店在线可装包（21 个）

| 文件 | 插件 | 版本 | 大小 | 最低固件 | 状态 | SHA-256（完整见 CHECKSUMS.txt） |
|---|---|---|---|---|---|---|
| [carplay-carlife-fullscreen-v6-2.2.tar.gz](carplay-carlife-fullscreen-v6-2.2.tar.gz) | CarPlay / CarLife 全屏 V2.2 | 2.2 | 54 KB | 3001 | ✅ 已实车验证 | `690433ec…6bb6` |
| [carlife-fullscreen-0.1.2.tar.gz](carlife-fullscreen-0.1.2.tar.gz) | CarLife 全屏（元宝上游 0.1.2） | 0.1.2 | 16 KB | 3001 | ✅ 已实车验证 | `b5c186b8…6441` |
| [vw-id-carlife-white-border-fix-0.1.0.tar.gz](vw-id-carlife-white-border-fix-0.1.0.tar.gz) | CarLife 白圆角描边去除 | 0.1.0 | 60 KB | 2976 | ❌ 未实车验证 | `2274a992…03a7` |
| [auto-day-night-0.2.6.tar.gz](auto-day-night-0.2.6.tar.gz) | 日夜自动模式 | 0.2.6 | 3.8 MB | 2995 | ⚠️ 装过车未逐项验证 | `e32e980b…dd84` |
| [smartlight-agl-0.5.5.tar.gz](smartlight-agl-0.5.5.tar.gz) | 极智灯光联动 | 0.5.5 | 2.6 MB | 2995 | ⚠️ 装过车未逐项验证 | `40367b21…567a` |
| [bench-console-1.0.3.tar.gz](bench-console-1.0.3.tar.gz) | 终端控制台 | 1.0.3 | 25 KB | 3001 | ❌ 未实车验证 | `1c91bb68…00b6` |
| [carlife-autoconnect-0.1.2.tar.gz](carlife-autoconnect-0.1.2.tar.gz) | CarLife 自动连接 | 0.1.2 | 10 KB | 2995 | ❌ 未实车验证 | `e174cd7a…3992` |
| [steering-key-enhance-1.0.1.tar.gz](steering-key-enhance-1.0.1.tar.gz) | 方向盘按键增强 | 1.0.1 | 10 KB | 2995 | ❌ 未实车验证 | `9cb8eadb…c915` |
| [ok-trip-reset-0.1.0.tar.gz](ok-trip-reset-0.1.0.tar.gz) | OK 触摸重置里程 | 0.1.0 | 3.7 MB | 2995 | ❌ 未实车验证 | `6de1be31…ddb2` |
| [nsport-studio-1.0.6.tar.gz](nsport-studio-1.0.6.tar.gz) | 电子声浪 | 1.0.6 | 6.4 MB | 2961 | ❌ 未实车验证 | `ed5d9801…f13a` |
| [favw-tencent-mycar-fix-0.1.0.tar.gz](favw-tencent-mycar-fix-0.1.0.tar.gz) | 腾讯我的车定位弹窗修复 | 0.1.0 | 655 KB | 3001 | ❌ 未实车验证 | `de207255…8589` |
| [blackbox-1.0.1.tar.gz](blackbox-1.0.1.tar.gz) | 黑匣子 | 1.0.1 | 4 KB | 2978 | ❌ 未实车验证 | `4503632b…db83` |
| [gaode-location-fix-0.1.0.tar.gz](gaode-location-fix-0.1.0.tar.gz) | 高德联网与定位修复 | 0.1.0 | 8 KB | 2978 | ❌ 未实车验证 | `993d3ce7…d272` |
| [recon-0.1.0.tar.gz](recon-0.1.0.tar.gz) | 全车侦察 | 0.1.0 | 4 KB | 2978 | ❌ 未实车验证 | `ffbeb934…3594` |
| [hud3-0.1.0.tar.gz](hud3-0.1.0.tar.gz) | HUD 三件套 | 0.1.0 | 74 KB | 2978 | ❌ 未实车验证 | `15b13e5a…0bc8` |
| [hud-frame-0.2.0.tar.gz](hud-frame-0.2.0.tar.gz) | HUD 抬头显示 | 0.2.0 | 17 KB | 2978 | ❌ 未实车验证 | `34ed1bab…6e78` |
| [hud-lyric-0.2.0.tar.gz](hud-lyric-0.2.0.tar.gz) | HUD 歌词条 | 0.2.0 | 78 KB | 2978 | ❌ 未实车验证 | `f1e5e0a6…155e` |
| [hud-lyric-bt-0.1.0.tar.gz](hud-lyric-bt-0.1.0.tar.gz) | HUD 歌词·蓝牙 | 0.1.0 | 8 KB | 2978 | ❌ 未实车验证 | `2aafa1c1…00fd` |
| [hud-lyric-cp-0.1.0.tar.gz](hud-lyric-cp-0.1.0.tar.gz) | HUD 歌词·CarPlay | 0.1.0 | 8 KB | 2978 | ❌ 未实车验证 | `17cf7915…db8a` |
| [hud-lyric-cl-0.2.0.tar.gz](hud-lyric-cl-0.2.0.tar.gz) | HUD 歌词·CarLife | 0.2.0 | 14 KB | 2978 | ❌ 未实车验证 | `06aaa8d8…ecb2` |
| [vw-id-lamp-panel-0.1.0.tar.gz](vw-id-lamp-panel-0.1.0.tar.gz) | 灯光/车况 Web 控制台 | 0.1.0 | 4.7 MB | 3001 | ❌ 未实车验证 | `e3df9fea…3dd6` |

清单同步格式为市场 v3：仓库根目录 [`../index.json`](../index.json) 写全了中文名、分类、功能、使用步骤、风险、完整下载地址、sha256 和大小；车机商店拉清单后直接显示「仓库」页，点「在线安装」即可下载安装。

## 二、装 HUD 插件前必装：HUD 注入底座

`hud3`、`hud-frame`、`hud-lyric`、`hud-lyric-bt`、`hud-lyric-cp`、`hud-lyric-cl` 这些 HUD 插件只负责把帧写进 `/dev/shm/hud_rect.bin`；原厂 AR-HUD 不会自己读，必须先装下面这个注入底座，把 `hud_inject.so` 挂到原厂 `arcreator.service` 上。

| 文件 | 版本 | 大小 | SHA-256 | 用途 |
|---|---|---|---|---|
| [hud-inject-1.0.tar.gz](hud-inject-1.0.tar.gz) | 1.0 | 16 KB | `164b130b443a59b0e5a3bc740b7f5dfcecfb73f6da8a0f049c63669feebd9121` | 含 `hud_inject.so`、`install.sh`、`restore.sh`、启动模板和说明 |

安装（**必须停稳 P 挡**，安装会重启 AR，HUD 闪一下）：

```sh
mkdir -p /tmp/hud-base
tar xzf /tmp/hud-inject-1.0.tar.gz -C /tmp/hud-base
sh /tmp/hud-base/install.sh
```

看到 `INJECT_OK` 即成；还原原厂 HUD 执行 `sh /tmp/hud-base/restore.sh`。详细验收和风险见包内 `README.md` 和 [车友安装指南](../docs/车友安装指南.md)。

## 三、手动工具 / 旧包（不进在线市场）

| 文件 | 用途 | 说明 |
|---|---|---|
| [vw-http-3001-net-suite.tar.gz](vw-http-3001-net-suite.tar.gz) | 3001 联网补丁 + 应用白名单管理 APK | **不是插件包**，无 manifest，不能由商店安装。按 [说明](../plugins/vw-http-3001-net-suite/README.md) 传到 `/lge/app_rw/3001` 后 `sh deploy.sh`，改错会断网，风险高。 |
| [carplay-carlife-fullscreen-2.2.tar.gz](carplay-carlife-fullscreen-2.2.tar.gz) | V2.2 全屏手动版 | 保留给手动 `/vw/carplay-fs` 部署与对照；商店安装请用 `carplay-carlife-fullscreen-v6-2.2.tar.gz`。 |
| [carplay-fullscreen-0.1.0.tar.gz](carplay-fullscreen-0.1.0.tar.gz) | 旧 CarPlay 全屏 | 已被 V2.2 接替，不推荐安装。 |

## 四、只有源码、不能在线安装的搬运目录

| 目录 | 原因 |
|---|---|
| `plugins/vw-id-vwhub` | 缺原厂 `hmi.jar`、`osgi.jar`，编不出可运行 agent jar；不伪造安装包，留源码与编译步骤。 |
| `plugins/vw-id-dvr-panel` | 同样缺原厂 `hmi.jar`、`osgi.jar`，Java agent 无法编译；只留源码。 |
| `plugins/carlife-res`、`plugins/hud360`、`plugins/carlife-fullscreen-opt` | 诊断脚本/构建脚本/只读探针，不是插件包。 |
| `plugins/traffic-countdown` | 仅说明文档，无安装包。 |

## 校验

完整 SHA-256 见同目录 [`CHECKSUMS.txt`](CHECKSUMS.txt)，本机核对：

```sh
cd packages
sha256sum -c CHECKSUMS.txt
```

或在线拉取校验列表：

```sh
sha256sum -c <(curl -s https://raw.githubusercontent.com/jasonchen520520/IDBOSS/main/packages/CHECKSUMS.txt)
```

> 刷机有风险，出问题自负（见根目录 `DISCLAIMER.md`）。
