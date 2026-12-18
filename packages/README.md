# 安装包下载区

这里放**所有插件的可下载安装包**，供离线取用。版权全部归原作者，本仓库不主张任何权利；**能上网时请优先从原作者 Releases 下载最新版**，这里的版本可能落后。

下载后：
- **车机插件（.tar.gz）** → 在 IDBoss 商店（`http://<车机IP>:8091`）「上传并安装」，无需 BetterMEB；
- **手机 APK** → 直接装手机上，见 [hypercar/](hypercar/README.md)。

装前先看对应插件目录的 `README.md`（前置条件、避坑、回退都在那里）。**新插件先关自启，验收过再开。**

## 一、核心：CarLife / CarPlay 全屏（实车验证）

| 文件 | 插件 | 版本 | 大小 | 支持固件 | 状态 | SHA-256 |
|---|---|---|---|---|---|---|
| [carplay-carlife-fullscreen-2.2.tar.gz](carplay-carlife-fullscreen-2.2.tar.gz) | CarPlay/CarLife 全屏 | 2.2 | 56 KB | **3001 / HCN1.1.153（ID.4 CROZZ 实车）** | ✅ **已实车验证** | `d3d75687…392f` |

说明与逐处改动见 [`plugins/carplay-carlife-fullscreen-v6/`](../plugins/carplay-carlife-fullscreen-v6/README.md)。包内 `carplay-fs/` 对应车机 `/vw/carplay-fs/`。

## 二、联网（网关 + 应用白名单）

| 文件 | 插件 | 版本 | 大小 | 支持固件 | 状态 | SHA-256 |
|---|---|---|---|---|---|---|
| [vw-http-3001-net-suite.tar.gz](vw-http-3001-net-suite.tar.gz) | 3001 联网补丁 + 应用白名单管理（含中控屏管理 APK） | 1.0 | 2.79 MB | **仅 3001**（锁原厂 input_sha） | ❌ 本仓未完整验证 | `bf626cd9…a789` |

装法与回退见 [`plugins/vw-http-3001-net-suite/`](../plugins/vw-http-3001-net-suite/README.md)。**它直接改联网栈，改错会断网且 SSH 进不去，去 4S 前先 `sh deploy.sh rollback`。**

## 三、第三方插件（原作者发布，本仓镜像）

| 文件 | 插件 | 版本 | 大小 | 支持固件 | 状态 | SHA-256 |
|---|---|---|---|---|---|---|
| [auto-day-night-0.2.6.tar.gz](auto-day-night-0.2.6.tar.gz) | 日夜自动模式 | 0.2.6 | 3.9 MB | 2995；3001 实验 | ⚠️ 已装未逐项验 | `e32e980b…dd84` |
| [smartlight-agl-0.5.5.tar.gz](smartlight-agl-0.5.5.tar.gz) | SmartLight 灯光精灵 | 0.5.5 | 2.8 MB | 2995 / 3001 | ⚠️ 已装未逐项验 | `c77ec4eb…cf0e` |
| [nsport-studio-1.0.6.tar.gz](nsport-studio-1.0.6.tar.gz) | N-SPORT 电子声浪 | 1.0.6 | 6.5 MB | 2961/2995/3001 | ❌ 3001 音频未验 | `6e1cbfe2…af7bd` |
| [ok-trip-reset-0.1.0.tar.gz](ok-trip-reset-0.1.0.tar.gz) | OK 触摸重置里程 | 0.1.0 | 3.7 MB | 2995（ID.6 X） | ❌ 未验 | `6de1be31…6ddb` |
| [carlife-autoconnect-0.1.2.tar.gz](carlife-autoconnect-0.1.2.tar.gz) | CarLife 自动连接 | 0.1.2 | 12 KB | ID.6 X 2995 | ❌ 未验 | `e174cd7a…3992` |
| [steering-key-enhance-1.0.1.tar.gz](steering-key-enhance-1.0.1.tar.gz) | 方向盘按键增强 | 1.0.1 | 12 KB | 2995（ID.3） | ❌ 未验 | `86eb53dc…44f0` |
| [bench-console-1.0.3.tar.gz](bench-console-1.0.3.tar.gz) | 控制台 | 1.0.3 | 28 KB | 仅 3001 | ❌ 未验 | `bb9a7bc4…8388` |

## 四、自研插件

| 文件 | 插件 | 版本 | 大小 | 说明 | 状态 | SHA-256 |
|---|---|---|---|---|---|---|
| [hud3-0.1.0.tar.gz](hud3-0.1.0.tar.gz) | HUD 三件套（歌词/红绿灯/盲区窗） | 0.1.0 | 76 KB | 内置探测脚本与预览图 | ❌ 未验证 | `168ca393…5740` |
| [hud-lyric-0.2.0.tar.gz](hud-lyric-0.2.0.tar.gz) | 手机取歌词 → HUD 两行 | 0.2.0 | 80 KB | 含 AutoJs 取词脚本 | ❌ 未验证 | `1819b431…d05e` |
| [hud-lyric-bt-0.1.0.tar.gz](hud-lyric-bt-0.1.0.tar.gz) | 蓝牙放歌来源歌词上 HUD | 0.1.0 | 8 KB | — | ❌ 未验证 | `086dc3f9…b761` |
| [hud-lyric-cp-0.1.0.tar.gz](hud-lyric-cp-0.1.0.tar.gz) | CarPlay 来源歌词上 HUD | 0.1.0 | 8 KB | — | ❌ 未验证 | `23cfe3cd…9be1` |
| [hud-lyric-cl-0.1.0.tar.gz](hud-lyric-cl-0.1.0.tar.gz) | CarLife 来源歌词上 HUD | 0.1.0 | 8 KB | — | ❌ 未验证 | `469d767e…a819` |
| [hud-frame-0.2.0.tar.gz](hud-frame-0.2.0.tar.gz) | HUD 帧读写最小测试 | 0.2.0 | 20 KB | 含明/暗样张，先验通不通 | ❌ 未验证 | `2ac71285…985a` |
| [gaode-location-fix-0.1.0.tar.gz](gaode-location-fix-0.1.0.tar.gz) | 高德定位漂移修正 | 0.1.0 | 8 KB | 思路版，含诊断脚本 | ❌ 未验证 | `807dbc98…f2ef` |
| [recon-0.1.0.tar.gz](recon-0.1.0.tar.gz) | 一次抓全车机环境 | 0.1.0 | 8 KB | 排障用，只读 | ❌ 未验证 | `fde0755a…ee1f` |
| [blackbox-1.0.1.tar.gz](blackbox-1.0.1.tar.gz) | 每 5 分钟写状态日志 | 1.0.1 | 4 KB | 长期观测用 | ❌ 未验证 | `8b1100c1…fd98` |
| [carplay-fullscreen-0.1.0.tar.gz](carplay-fullscreen-0.1.0.tar.gz) | CarPlay 全屏（元宝结构壳） | 0.1.0 | 4 KB | 旧条目，正式请用第一栏 2.2 | ❌ 已被 2.2 接替 | `6cd47261…5b2d` |

## 五、手机端 APK

| 文件 | 应用 | 版本 | 大小 | 适用 | 状态 |
|---|---|---|---|---|---|
| [hypercar/](hypercar/README.md) | HyperCar（安卓手机走无线 CarPlay） | 0.1.0.692（最新，共 7 版） | 12.65 MB | Android 12+ / arm64，车机需支持无线 CarPlay | ⚠️ 本车 3001 未实车验证 |

## 六、没有安装包的条目（说明原因）

| 插件 | 原因 |
|---|---|
| `carlife-fullscreen` | 已被 2.2 全屏接替，目录只留跳转说明 |
| `favw-tencent-mycar-fix` | 原作者未在此发布，请去 [AGL-Apps-Public Releases](https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases) 取 |
| `carlife-res` | 纯诊断脚本（探测/改分辨率/回滚），非可装插件包，脚本在插件目录内 |
| `carlife-fullscreen-opt` | 构建脚本形态，产物即上面的 2.2 |
| `hud360` | 只读门限探测脚本，单独跑，不打插件包 |

## 校验

完整 SHA-256 见同目录 `CHECKSUMS.txt`，本机核对：

```sh
sha256sum -c <(curl -s https://raw.githubusercontent.com/jasonchen520520/IDBOSS/main/packages/CHECKSUMS.txt)
```

## 原作者渠道

- 公开库总 Releases：<https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases>
- 各插件作者署名与上游链接见对应 `plugins/<id>/README.md`。

> 刷机有风险，出问题自负（见根目录 `DISCLAIMER.md`）。