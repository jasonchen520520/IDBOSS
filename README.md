# IDBOSS — 大众 ID. 车机插件框架

给大众 ID. 系列（ICAS3 车机，2978 / 2995 / 3001 固件）用的**车机插件框架**，以及配套插件。

装一次，断电、锁车、再上车，SSH、网页控制台、插件全部自己回来，不用每次插 U 盘和键盘。

> **刷机有风险，出问题我不负责。** 不是官方功能，属于个人折腾，详见 [DISCLAIMER.md](DISCLAIMER.md)。
> 本项目**仅供个人学习交流，不用于任何商业用途**。

## v1.2 改了什么

v1.1 只能拉起“框架自己格式”插件，官方的 BetterMEB 插件包（AGL-Apps-Public 那批）装上去没反应。
v1.2 把官方那套契约补齐了：

1. 清单新增 `dir` 字段，启动时 cd 到插件**真实目录**（`/data/plugins/<id>`），插件里的相对路径才找得到；
2. 补上官方要的 `PLUGIN_ID` 和 `PLUGIN_CONFIG` 两个变量（以前缺这两个，`auto-day-night` 这类直接报错退出）；
3. 插件目录自带的 `config.json` 自动拷到 `PLUGIN_CONFIG`；
4. 新增 `configd.py`：本地 8080 配置接口（`GET/PUT /api/v1/plugins/<id>/settings`，返回 `values + revision`），N-SPORT 这类要读配置的插件不再 `Connection refused`；
5. 新增 `compat.sh`：扫 `/data/plugins/*/manifest.json`，自动转成框架能拉起的清单，**不改插件任何文件**；
6. 新增 `addkey.sh`：把你自己的 SSH 公钥装进车机（内置公钥是作者的，你没有对应私钥就登不上去）；
7. `install` 自动装上面三个、自动跑 compat，并在结果里自检 8080。

升级方法：把新包拷进 U 盘，重跑 `sh /tmp/swdlusb/install` 即可，原有配置不丢。

## 这套东西解决什么

原厂车机改不了，第三方做法是“运行时注入”，重启就没了。IDBOSS 做的事：

1. 把开机钩子插进原厂启动脚本，提权后交给 systemd 独立托管，**断电冷启动自动重建**；
2. 进程死了 systemd 负责拉起，插件崩了框架负责重启；
3. 额外一条 4445 兜底 shell，SSH 万一没起来也能进车；
4. 自带插件商店（网页）和文件管理，车机上点开就能装插件；
5. 按官方契约拉起第三方插件，不用改插件代码。

## 目录

```
install                 一键安装脚本（U 盘里跑这个）
addkey.sh               装你自己的 SSH 公钥（必跑，不跑登不上）
rollback                一键回滚，退回原厂状态
idboss.sh               插件加载器（开机钩子拉起的就是它）
idboss                  命令行：list / start / stop / on / off / restart / logs / compat
compat.sh               把官方契约插件转成框架清单
configd.py              8080 本地配置接口
store.py                插件商店（8091）
fileman.py              网页文件管理（8090）
watchdog.sh             看门狗，60 秒自检自愈
make_release.sh         生成发布包
docs/车友安装与使用.md   ★ 从生成公钥到装插件验收的全套流程
车友安装说明.txt        打印版安装步骤
说明.md                  设计与原理说明
plugins/                插件源码（blackbox 等）
catalog/plugins.tsv     机器可读插件目录
```

## 安装

完整步骤见 **[docs/车友安装与使用.md](docs/车友安装与使用.md)**，最短版：

1. 仓库根目录全部文件拷到 U 盘根目录（FAT32），自己的 `id_ed25519.pub` 也放进去；
2. 车机通电进主界面，插 U 盘，再插 USB 键盘；
3. `Ctrl+Alt+F1` 进 root 控制台（用户名 root，密码空）；
4. 敲 `sh /tmp/swdlusb/install`，等它跑完；
5. 敲 `sh /tmp/swdlusb/addkey.sh` 装你自己的公钥；
6. 拔 U 盘键盘，`reboot`，验 SSH / 框架 / 网页。

出问题：`sh /tmp/swdlusb/rollback`，重启就是原厂状态。

## 装完怎么用（三句）

```sh
/data/idboss/idboss list                    # 看所有插件和状态
/data/idboss/idboss start smartlight-agl    # 单独拉一个
/data/idboss/idboss logs smartlight-agl     # 看它报什么错
```

装官方包：商店网页上传，或 `tar xzf` 解到 `/data/plugins` 后跑 `sh /data/idboss/compat.sh --force`。

## 插件

自己的插件在 `plugins/` 下；第三方插件见 [docs/插件清单.md](docs/插件清单.md)。

| 插件 | 版本 | 功能 | 作者 | 出处 |
|---|---|---|---|---|
| 黑匣子 blackbox | 1.0.1 | 每 5 分钟记录 SSH、4445、网页服务、HMI、插件数状态，用于故障取证 | IDBOSS | 本仓库 |
| 控制台 bench-console | 1.0.3 | 应用网格加终端入口，键盘执行命令 | Kingman | [AGL-Apps-Public](https://github.com/vw-id-headunit-lab/AGL-Apps-Public) |
| SmartLight 灯光精灵 | 0.5.5 | 导航转弯 ID.Light 灯带联动 | 官方 | 同上 |
| 日夜自动模式 | 0.2.6 | 跟随原厂日夜信号切主题 | 官方 | 同上 |
| N-SPORT 电子声浪 | 1.0.6 | 五种发动机音色 | 兔 | 同上 |
| CarLife 全屏 | 0.1.2 | CarLife 投屏铺满屏 | 元宝 | 同上 |
| CarLife 自动连接 | 0.1.2 | 手机发起无线 CarLife 后自动连 | jackyyc | 同上 |
| 方向盘按键增强 | 1.0.1 | 语音键接听挂断、OK 键控 CarLife | svw-skoda | 同上 |
| OK 触摸重置里程 | 0.1.0 | 轻触 OK 清零里程 | jackyyc | 同上 |
| 腾讯我的车弹窗修复 | 0.1.0 | 修微信发地点不弹窗 | AlieZ777 | 同上 |

**第三方插件不在本仓库重新分发安装包**，只做索引和署名，安装包请到原作者仓库 Releases 下载。

## 兼容（v1.2 已实测的部分）

支持官方契约的全部变量与约定：

| 项 | 状态 |
|---|---|
| `PLUGIN_ID` / `PLUGIN_DIR` / `PLUGIN_CONFIG` / `PLUGIN_DATA_DIR` / `PLUGIN_TMP_DIR` / `PLUGIN_GENERATION` | 已注入，实测验证 |
| 启动时 cd 到插件真实目录（`dir` 字段） | 已实现，实测相对路径 config.json 可读 |
| `$PLUGIN_TMP_DIR/ready` 就绪等待（超时读 `start_timeout_sec`） | 已实现，实测 1 秒判定就绪 |
| `cleanup_entrypoint`（停插件时回调清理，带 `cleanup.status` 回执） | 已实现，实测通过 |
| 8080 `GET/PUT /api/v1/plugins/<id>/settings` + `revision` 冲突 409 | 已实现，实测 health/GET/PUT/409 全过 |
| compat.sh 转换官方包（缺 entrypoint 的自动跳过） | 已实现，实测 2 进 1 跳 |
| `manifest.json` 里 `settings` 默认值下发给插件 | 已实现 |
| `web_panel` 网页面板转发 | 未实现（插件自带网页的需手动开端口） |
| 注入型插件的 HMI 重注入 | 已实现（`reload_on_hmi` + `idboss reload-hmi`） |

> 上面写“实测”的项目，是在 Linux 上用模拟插件目录跑完的真实结果，**车机侧尚未上车验证**（车机未联网）。

已知限制（实事求是）：

- **3001 固件的声浪出不了声**：音频出口被系统音频进程独占，第三方进程写声卡到不了功放（实测五路硬件 PCM 同时 RUNNING，喇叭无输出）。2995 / 2978 老架构可正常出声。
- CarLink（ICCOA）是固件市场配置，不属于插件能加的能力。
- 注入型插件（控制台 / CarLife 全屏 / 日夜 / 声浪界面）在 HMI 重启后需等 20~30 秒重注入。

## 许可

本项目自研代码（`install`、`rollback`、`idboss.sh`、`idboss`、`compat.sh`、`configd.py`、`addkey.sh`、`store.py`、`fileman.py`、`plugins/blackbox`）以 MIT 释出，**仅限个人学习研究，不得商用**。第三方插件版权归各自作者。详见 [LICENSE-NOTICE.md](LICENSE-NOTICE.md)。

## 致谢

- vw-id-headunit-lab 的 icas3-agl-root / AGL-Apps-Public：持久化与插件契约的公开文档、官方插件；
- xiabinbin1225-king/icas3-console：控制台插件的注入与自愈写法；
- 各插件作者：兔、元宝、svw-skoda、jackyyc、AlieZ777、Kingman。
