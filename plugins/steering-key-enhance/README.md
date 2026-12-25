# IDBOSS 方向盘按键增强 steering-key-enhance


## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。

## 车友安装（下载 / 安装 / 验收 / 回滚）

- **安装包**：[`../../packages/steering-key-enhance-1.0.1.tar.gz`](../../packages/steering-key-enhance-1.0.1.tar.gz)（1.0.1，10 KB，SHA-256：`9cb8eadb9163642d7ba8fe56ae7b671b1dc51f848ee0f5495484563e1666c915`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；**仅 2995 在 ID.3 上验证，3001 未验证、别装**；依赖车机 HMI 本地 REST 接口；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；旧守护不卸会重复触发（可能接通后立刻挂断）；按 OK 会跳仪表行驶数据页，Linux 侧关不掉；不连 CarLife 时 OK 只切页面属正常。
- **上架状态**：✅ 已上架 IDBOSS 商店（用户确认可上架；原有验证状态与限制仍看下面，先看清坑再装）。
- **在线安装**：车机浏览器打开 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「方向盘按键增强」→「在线安装」→ 回「插件」页点「启用」，再按下面流程验收。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/steering-key-enhance/` 后 `idboss start steering-key-enhance`。
- **验收**：有来电/通话中按语音键能接听/挂断；CarLife/CarPlay 在放歌时按 OK 能暂停/播放；空闲时语音键仍走原车逻辑；同一次按键不应重复触发两次。
- **回滚**：商店插件页点「卸载」；或 `idboss stop steering-key-enhance && idboss off steering-key-enhance`，再删 `/data/idboss/plugins/steering-key-enhance`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。版权归原作者，镜像留存；上游见下方作者与出处。

### 具体操作流程（照做）

1. 核对固件：**仅 2995（ID.3 验证），3001 别装**。
2. **先卸载旧的手动守护**（不卸会重复触发，可能接通后立刻挂断）：`systemctl disable --now ptt-phone-daemon.service ok-media-daemon.service`，删 `/etc/systemd/system/` 下这两个 service 文件，执行 `systemctl daemon-reload`，并从 `hook.sh` 删掉启动这两个守护的两行。
3. 车机浏览器 `http://<车机IP>:8091` →「仓库」→「同步目录」→ 找到「方向盘按键增强」→「在线安装」→ 回「插件」页「启用」；旧版还在时插件会拒绝启动，日志会写明原因。
4. 测试：来电/通话中按语音键接听/挂断；CarLife/CarPlay 放歌时按 OK 暂停/播放；空闲时语音键仍走原车逻辑。
5. 同一次按键不应重复触发两次；**按 OK 会跳仪表行驶数据页且 Linux 侧关不掉**；不连 CarLife 时 OK 切页面属正常。
6. 配置 `config.json` 三项默认全开：`pttCall`、`pttVoice`、`okMedia`，不需要哪个改 `false`。
7. 停用/卸载：商店「停用」→「卸载」；或 `idboss stop steering-key-enhance && idboss off steering-key-enhance` 后删 `/data/idboss/plugins/steering-key-enhance`。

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
