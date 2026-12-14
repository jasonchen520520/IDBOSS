# 第三方安装包镜像留存

这里是车友常用第三方插件的安装包**镜像留存**，供离线取用。版权全部归原作者，本仓库不主张任何权利；**能上网时请优先从原作者 Releases 下载最新版**，这里的版本可能落后。

下载后在 BetterMEB 商店「本地上传」安装。装前先看对应插件目录的 `README.md`（前置条件、避坑、回退都在那里）。**新插件先关自启，验收过再开。**

## 包清单与校验

| 文件 | 插件 | 版本 | 大小 | 支持固件 | 状态 | SHA-256 |
|---|---|---|---|---|---|---|
| [auto-day-night-0.2.6.tar.gz](auto-day-night-0.2.6.tar.gz) | 日夜自动模式 | 0.2.6 | 4.0 MB | 2995；3001 实验 | ⚠️ 已装未逐项验 | `e32e980b…dd84` |
| [smartlight-agl-0.5.5.tar.gz](smartlight-agl-0.5.5.tar.gz) | SmartLight 灯光精灵 | 0.5.5 | 2.85 MB | 2995 / 3001 | ⚠️ 已装未逐项验 | `c77ec4eb…cf0e` |
| [bench-console-1.0.3.tar.gz](bench-console-1.0.3.tar.gz) | 控制台 | 1.0.3 | 25 KB | 仅 3001 | ❌ 未验 | `bb9a7bc4…8388` |
| [carlife-autoconnect-0.1.2.tar.gz](carlife-autoconnect-0.1.2.tar.gz) | CarLife 自动连接 | 0.1.2 | 9.8 KB | ID.6 X 2995 | ❌ 未验 | `e174cd7a…3992` |
| [steering-key-enhance-1.0.1.tar.gz](steering-key-enhance-1.0.1.tar.gz) | 方向盘按键增强 | 1.0.1 | 10 KB | 2995（ID.3） | ❌ 未验 | `86eb53dc…44f0` |
| [ok-trip-reset-0.1.0.tar.gz](ok-trip-reset-0.1.0.tar.gz) | OK 触摸重置里程 | 0.1.0 | 3.8 MB | 2995（ID.6 X） | ❌ 未验 | `6de1be31…6ddb` |
| [nsport-studio-1.0.6.tar.gz](nsport-studio-1.0.6.tar.gz) | N-SPORT 电子声浪 | 1.0.6 | 6.75 MB | 2961/2995/3001 | ❌ 3001 音频未验 | `6e1cbfe2…af7bd` |

### 手机端 APK（非车机包）

| 文件 | 应用 | 版本 | 大小 | 适用 | 状态 | SHA-256 |
|---|---|---|---|---|---|---|
| [hypercar/](hypercar/README.md) | HyperCar（手机端无线 CarPlay，OPPO/真我 Car+） | 0.1.0.692（最新） | 12.65 MB | Android12+ / arm64，车机需支持无线 CarPlay | ⚠️ 本车 3001 未实车验证 | `a3268024…8953a` |

完整校验值见各插件 README，或在本机核对：

```sh
sha256sum -c <(curl -s <本目录 raw 地址>/CHECKSUMS.txt)
```

## 原作者渠道

- 公开库总 Releases：<https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases>
- 各插件作者署名与上游链接见对应 `plugins/<id>/README.md`。

> 刷机有风险，出问题自负（见根目录 `DISCLAIMER.md`）。
