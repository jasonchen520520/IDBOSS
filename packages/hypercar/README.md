# HyperCar 安装包离线镜像（手机端 APK）

> 这是**手机端** App，不是车机插件，装在安卓手机上。版权归原作者，能上网请优先从原作者 Releases 下载最新版，本仓版本可能落后。
>
> 使用教程（视频同款步骤 + 截图 + 支持手机清单）见 [../../docs/hypercar/README.md](../../docs/hypercar/README.md)。
>
> **最新版直链**：<https://raw.githubusercontent.com/jasonchen520520/IDBOSS/main/packages/hypercar/HyperCar-0.1.0.714-release.apk>

## 适用范围

- Android 12+、arm64-v8a；所有版本同一个 APK，不按机型分包；不支持 Android 11 及以下、32 位 / x86 手机、iPhone；
- 车机需支持**无线 Apple CarPlay**；本车 Gen1 / 3001 原厂无 CarPlay 协议栈，**未实车验证**；
- **OPPO / 一加 / 真我**（ColorOS / realme UI）：画面来源选 **Car+**，基础投屏不用 Shizuku；
- **小米 / Redmi**：画面来源选 **CarWith**，需启用 CarWith 并装 CarLife+ 插件；
- **vivo / iQOO、荣耀、三星及其他 Android 12+ 手机**：画面来源选 **系统 CarLife+**，手机系统必须自带可用的无线 CarLife+；没有就用不了（HyperCar 不自带引擎）。

## 版本清单

| 文件 | 版本 | 大小 | 更新要点 | 状态 | SHA-256（前 8 位） |
|---|---|---|---|---|---|
| [HyperCar-0.1.0.714-release.apk](HyperCar-0.1.0.714-release.apk) | **0.1.0.714（最新，推荐）** | 14.81 MB | 接入高德车机版导航与车机定位；完善宝马仪表复用、切歌和入网恢复；日志出口改非阻塞 | ⚠️ 未实车验证 | `a3bd9bed` |
| [HyperCar-0.1.0.692-release.apk](HyperCar-0.1.0.692-release.apk) | 0.1.0.692 | 12.65 MB | 新增无线 CarPlay Box + 雪铁龙 Visteon 档案；完善宝马重连 / M2PRO 耳机 / 待机控制 | ⚠️ 未实车验证 | `a3268024` |
| [HyperCar-0.1.0.691-release.apk](HyperCar-0.1.0.691-release.apk) | 0.1.0.691 | 12.55 MB | **首次新增应用内更新安装与歌词、红绿灯功能** | ⚠️ 未实车验证 | `9a10f453` |
| [HyperCar-0.1.0.690-release.apk](HyperCar-0.1.0.690-release.apk) | 0.1.0.690 | 12.40 MB | 统一 Shizuku 授权管理；仪表地图恢复；微信来电控制 | ⚠️ 未实车验证 | `e4bbf51f` |
| [HyperCar-0.1.0.689-release.apk](HyperCar-0.1.0.689-release.apk) | 0.1.0.689 | 12.31 MB | 微信通话分轨 + CarPlay 配对音频协商 + Car+ 仪表地图 + 来电铃声 | ⚠️ 未实车验证 | `10deec67` |
| [HyperCar-0.1.0.687-release.apk](HyperCar-0.1.0.687-release.apk) | 0.1.0.687 | 12.10 MB | 仪表地图裁剪左侧 + 凯迪拉克双工音频 | ⚠️ 未实车验证 | `dfd2f379` |
| [HyperCar-0.1.0.686-release.apk](HyperCar-0.1.0.686-release.apk) | 0.1.0.686 | 12.01 MB | 投屏性能采样统计 + 蓝牙候选策略 | ⚠️ 未实车验证 | `006c96fe` |
| [HyperCar-0.1.0.685-release.apk](HyperCar-0.1.0.685-release.apk) | 0.1.0.685 | 11.96 MB | fix(iap2) 通讯状态采样竞态 | ⚠️ 未实车验证 | `f35a710c` |

> 版本号跳号（无 684 / 688），是上游发布节奏，不是漏文件。

## 校验

完整 SHA-256 见同目录 `CHECKSUMS.txt`，本机核对：

```sh
cd packages/hypercar
sha256sum -c CHECKSUMS.txt
```

## 上游

- 原仓库：<https://github.com/fw867/hypercar>
- Releases：<https://github.com/fw867/hypercar/releases>（直链格式 `https://github.com/fw867/hypercar/releases/download/v0.1.0.xxx/HyperCar-0.1.0.xxx-release.apk`）
