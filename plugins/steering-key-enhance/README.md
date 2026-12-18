# 方向盘按键增强 steering-key-enhance

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。

## 安装包（本仓库镜像留存）

- 下载：[`../../packages/steering-key-enhance-1.0.1.tar.gz`](../../packages/steering-key-enhance-1.0.1.tar.gz)
- 版本：1.0.1　大小：10 KB
- SHA-256：`9cb8eadb9163642d7ba8fe56ae7b671b1dc51f848ee0f5495484563e1666c915`
- 版权归原作者所有，本仓库仅镜像留存；**建议优先从原作者渠道获取最新版**：
  [AGL-Apps-Public Releases](https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases)

## 是什么

给方向盘两个按键加原车没有的功能，只读写车机本机 HMI 接口，不改任何原厂文件：

| 按键 | 场景 | 行为 |
|---|---|---|
| 语音键 PTT | 有来电 / 通话中 | 接听或挂断，不唤醒任何语音助手 |
| 语音键 PTT | 空闲，CarLife/CarPlay 在前台 | 唤醒投屏语音（手机助手） |
| 语音键 PTT | 空闲，原车界面 | 原车语音 |
| OK 键 | CarLife 会话在播放/暂停 | 切换播放/暂停 |

实现：两个守护每 0.3 秒读按键状态接口，抓「按下」边沿，同一次物理键只触发一次（语音键间隔 2 秒、其余 1 秒）。

## 作者与出处

作者 **svw-skoda**，版本 1.0.1。

## 支持固件

**2995（已在 ID.3 上验证）。3001 没验证，别装。** 依赖车机 HMI 本机 REST 接口，其他版本未测。

## 前置条件

1. 车机已装 IDBoss（已兼容官方插件包，不需要 BetterMEB）；
2. **安装前必须先卸载以前手动部署的同名守护**，否则新旧两个进程对同一次按键各发一次指令（例如来电接通后立刻被挂断）：

```sh
systemctl disable --now ptt-phone-daemon.service ok-media-daemon.service 2>/dev/null
rm -f /etc/systemd/system/ptt-phone-daemon.service /etc/systemd/system/ok-media-daemon.service
systemctl daemon-reload
```

并从自启脚本（hook.sh）里删掉启动这两个守护的两行。插件启动时发现旧版仍在会拒绝启动，日志写明原因。

## 怎么用

装上启动即生效，不用额外设置，默认关自启。数据目录 `config.json` 三个开关默认全开：

```json
{ "pttCall": true, "pttVoice": true, "okMedia": true }
```

## 避坑 / 已知问题

- **按 OK 会跳仪表行驶数据页**，这个毛病在 Linux 侧关不掉，作者也认了；
- 不连 CarLife 时 OK 键就是切页面，属正常；
- 旧守护不卸会重复触发，务必先清。

## 风险与回退

- 只读 HMI 本机接口，不改原厂文件；IDBoss 停止插件即结束守护。
- 3001 未验证，上车先关自启观察。
