# IDBoos — 大众 ID. 车机插件框架

给大众 ID. 系列（ICAS3 车机，2978 / 2995 / 3001 固件）用的**车机插件框架**，以及配套插件。

装一次，断电、锁车、再上车，SSH、网页控制台、插件全部自己回来，不用每次插 U 盘和键盘。

> **刷机有风险，出问题我不负责。** 不是官方功能，属于个人折腾，详见 [DISCLAIMER.md](DISCLAIMER.md)。
> 本项目**仅供个人学习交流，不用于任何商业用途**。

## 这套东西解决什么

原厂车机改不了，第三方做法是“运行时注入”，重启就没了。IDBoos 做的事：

1. 把开机钩子插进原厂启动脚本，提权后交给 systemd 独立托管，**断电冷启动自动重建**；
2. 进程死了 systemd 负责拉起，插件崩了框架负责重启；
3. 额外一条 4445 兜底 shell，SSH 万一没起来也能进车；
4. 自带插件商店（网页）和文件管理，车机上点开就能装插件。

## 目录

```
install                 一键安装脚本（U 盘里跑这个）
rollback                一键回滚，退回原厂状态
idboos.sh                插件加载器（开机钩子拉起的就是它）
idboos                  命令行工具：list / start / stop / on / off / restart
store.py               插件商店（8091）
fileman.py             网页文件管理（8090）
make_release.sh        生成发布包
车友安装说明.txt        打印版安装步骤
说明.md                设计与原理说明
plugins/               插件源码
  blackbox/            黑匣子（本项目自研）
docs/                  安装方法与插件清单
catalog/plugins.tsv    机器可读插件目录
```

## 安装

完整步骤见 [docs/安装方法.md](docs/安装方法.md)，最短版：

1. 全部文件拷到 U 盘根目录；
2. 车机通电进主界面，插 U 盘，再插 USB 键盘；
3. `Ctrl+Alt+F1` 进 root 控制台（root 回车，空密码回车）；
4. 敲 `sh /tmp/swdlusb/install`，等它跑完；
5. 拔 U 盘键盘，重启，验证 SSH 和商店。

出问题：`sh /tmp/swdlusb/rollback`，重启就是原厂状态。

## 插件

自己的插件在 `plugins/` 下；第三方插件见 [docs/插件清单.md](docs/插件清单.md)。

| 插件 | 版本 | 功能 | 作者 | 出处 |
|---|---|---|---|---|
| 黑匣子 blackbox | 1.0.1 | 每 5 分钟记录 SSH、4445、网页服务、HMI、插件数状态，用于故障取证 | IDBoos | 本仓库 |
| 控制台 bench-console | 1.0.3 | 应用网格加终端入口，键盘执行命令 | Kingman | [AGL-Apps-Public](https://github.com/vw-id-headunit-lab/AGL-Apps-Public) |
| SmartLight 灯光精灵 | 0.5.5 | 导航转弯 ID.Light 灯带联动 | 官方 | 同上 |
| 日夜自动模式 | 0.2.6 | 跟随原厂日夜信号切主题 | 官方 | 同上 |
| N-SPORT 电子声浪 | 1.0.6 | 五种发动机音色 | 兔 | 同上 |
| CarLife 全屏 | 0.1.2 | CarLife 投屏铺满屏 | 元宝 | 同上 |
| CarLife 自动连接 | 0.1.1 | 手机发起无线 CarLife 后自动连 | jackyyc | 同上 |
| 方向盘按键增强 | 1.0.0 | 语音键接听挂断、OK 键控 CarLife | svw-skoda | 同上 |
| OK 触摸重置里程 | 0.1.0 | 轻触 OK 清零里程 | jackyyc | 同上 |
| 腾讯我的车弹窗修复 | 0.1.0 | 修微信发地点不弹窗 | AlieZ777 | 同上 |

**第三方插件不在本仓库重新分发安装包**，只做索引和署名，安装包请到原作者仓库 Releases 下载。

## 兼容

- 认 BetterMEB 的插件契约（`manifest.json` + `entrypoint`），官方插件包格式能直接解析；
- 插件要写 `$PLUGIN_TMP_DIR/ready` 表示就绪；
- 不加 `autostart: false` 的插件开机不会被拉起。

## 许可

本项目自研代码（`install`、`rollback`、`idboos.sh`、`idboos`、`store.py`、`fileman.py`、`plugins/blackbox`）以 MIT 释出，**仅限个人学习研究，不得商用**。第三方插件版权归各自作者。详见 [LICENSE-NOTICE.md](LICENSE-NOTICE.md)。

## 致谢

- vw-id-headunit-lab 的 icas3-agl-root / AGL-Apps-Public：持久化与插件契约的公开文档、官方插件；
- xiabinbin1225-king/icas3-console：控制台插件的注入与自愈写法；
- 各插件作者：兔、元宝、svw-skoda、jackyyc、AlieZ777、Kingman。
