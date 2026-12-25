# IDBOSS CarLife 全屏（元宝上游 0.1.2）

> **状态：✅ ID.4 CROZZ / 固件 3001 已实车验证 attach 成功，已上架 IDBOSS 商店。**
> 只做 CarLife 投屏铺满，不管 CarPlay。只上架 2 个插件，这是其中之一；另一个是 CarPlay / CarLife 全屏 V2.2，两者只能二选一，不要同时启用。

## 上架信息

- 插件 ID：`carlife-fullscreen`
- 版本：0.1.2
- 安装包：[`../../packages/carlife-fullscreen-0.1.2.tar.gz`](../../packages/carlife-fullscreen-0.1.2.tar.gz)（16 KB，SHA-256：`b5c186b8484bff4d444e4e2d9842b5fdecf881f4ed2fbcb3b9fd559767946441`）
- 干什么：手机连 CarLife 后，自动把 CarLife 窗口铺满中控屏、隐藏原车侧栏；退出、停用或注入失败时恢复原车布局。不修改原厂文件。
- 来源：`vw-id-headunit-lab/AGL-Apps-Public` 标签 `carlife-fullscreen-v0.1.2`，未改字节码。

## 装前准备（缺一样先别装）

1. **核对车型和固件**：ID.4 CROZZ，车机「设置 → 系统信息」确认软件版本 `3001`（3001 / HCN1.1.153 / 1560×700 实车验证通过）。
2. **先装好 IDBoss 底座**：车机能 SSH（22 端口）并打开商店 `http://<车机IP>:8091`；没装底座先看 [车友安装指南](../../docs/车友安装指南.md)。
3. **清掉冲突插件**：如果已经装了或启用了「CarPlay / CarLife 全屏 V2.2」（`carplay-carlife-fullscreen-v6`）或旧 `carplay-fullscreen`，先到商店「插件」页停用或卸载，**两套全屏注入不能同时开**。
4. **保留退路**：确认 SSH 或 USB 键盘能用；**禁止** SSH 执行 `systemctl restart vw-hmi`。
5. **手机**：安卓手机装好百度 CarLife（或手机自带 CarLife 互联），数据线用能传数据的 USB 线；无线连接按车型原厂方式。

## 具体操作流程（一步一步照做）

### 第一步：车机联网并同步商店

1. 手机开热点，车机连上这个热点（或车机连可用 Wi-Fi）。
2. 车机浏览器打开 `http://<车机IP>:8091`。
3. 点顶部「仓库」→ 点「同步目录」。
4. 同步完成后「仓库」页应只看到 2 个可装插件：
   - `CarPlay / CarLife 全屏 V2.2`
   - `CarLife 全屏（元宝上游 0.1.2）`
   如果还能看到一排未验证插件，说明同步没成功或底座是旧版：先按安装指南重装最新 `IDBOSS-1.1.zip`，再点「同步目录」；**不要装列表之外的插件**。

### 第二步：在线安装并启用

1. 找到「CarLife 全屏（元宝上游 0.1.2）」→ 点「在线安装」→ 等提示安装完成。
2. 切到「插件」页，找到「CarLife 全屏（元宝上游 0.1.2）」→ 点「启用」。
3. SSH 核对插件已挂上（两条都要看）：

   ```sh
   idboss list
   cat /data/idboss/tmp/carlife-fullscreen/ready
   cat /data/idboss/tmp/carlife-fullscreen/agent.status
   ```

   - `idboss list` 里 `carlife-fullscreen` 是「运行」；
   - `ready` 文件内容是 `READY`；
   - `agent.status` 内容是 `monitor=started`。
   - 如果看不到这些文件，看运行日志：`idboss logs carlife-fullscreen`（文件在 `/data/idboss/state/carlife-fullscreen.log`）。

### 第三步：手机连接 CarLife 使用

1. 手机打开百度 CarLife（或手机自带 CarLife 互联）。
2. 用能传数据的 USB 线插车机前排数据口（无线 CarLife 按原车方式在手机发起），车机点「App-Connect」→ 选 Baidu CarLife。
3. 车机出现 CarLife 画面后**不需要再点别的按钮**，等约 0.5 秒自动铺满中控屏，原车侧栏隐藏。
4. 在 CarLife 里正常用高德导航、音乐；切到空调/菜单浮层再返回，画面应保持铺满。
5. 在 CarLife 里点退出，或拔线/断开连接，原车布局和侧栏应恢复。

### 第四步：验收（做完这几项才算过关）

1. 连上 CarLife 后画面铺满中控屏，左侧/右侧没有残留侧栏。
2. 进入导航和音乐，画面没有拉伸、错位，触摸位置正常。
3. 连续进出 CarLife 3 次，每次都能铺满，退出后原车界面恢复，不卡死。
4. 车机重启后再连 CarLife，依然自动铺满。

### 第五步：停用、卸载、回滚

- **暂时不用**：商店「插件」页点「停用」。商店停用是直接结束进程，不会自动跑包内 `cleanup.sh`；停用后退出 CarLife，如果画面还保持全屏，整车下电上电重启一次即可恢复原厂布局。
- **规范恢复原厂（不重启也行）**：先点「停用」，再 SSH 执行：

  ```sh
  cd /data/idboss/plugins/carlife-fullscreen
  PLUGIN_DIR="$PWD" PLUGIN_TMP_DIR=/data/idboss/tmp/carlife-fullscreen sh ./cleanup.sh
  cat /data/idboss/tmp/carlife-fullscreen/cleanup.status
  ```

  看到 `CLEAN` 表示已把原厂布局还原；如果显示失败或文件不存在，直接重启车机也能恢复。
- **彻底卸载**：停用并确认恢复原厂后，在商店「插件」页点「卸载」→ 整车下电上电重启一次，清掉 HMI 内存里已加载的 agent。
- **手动装在 `/data/carlife-fs` 的旧部署**：SSH 执行 `pkill -f /data/carlife-fs/run.sh`，删 `/data/carlife-fs`，删 `/vw/hmiroot.sh` 里 `carlife-fs-hook` 段（或从 `hmiroot.sh.bak-cfl` 还原），再重启车机。

## 常见问题

| 现象 | 按这样处理 |
|---|---|
| 商店「同步目录」看不到或看到别的插件 | 确认底座是最新 `IDBOSS-1.1.zip`；重新点「同步目录」；只装列出的 2 个 |
| 装完连 CarLife 没铺满 | 先看 `idboss list` 是否运行、`/data/idboss/tmp/carlife-fullscreen/ready` 是否有 `READY`；再看 `idboss logs carlife-fullscreen` 有没有 `error=` |
| 日志报固件/JAR 校验不匹配 | 本版只认匹配的原厂 HMI JAR；确认固件是 3001 / HCN1.1.153，其他固件不要装 |
| 画面还是被压或侧栏还在 | 看是否同时启用了 V2.2 全屏或旧 `carplay-fullscreen`，停用另一个；退出 CarLife 重进一次 |
| 停用后画面没恢复 | 整车下电上电重启一次；或按上面「规范恢复原厂」跑 `cleanup.sh` 看 `CLEAN` |
| 想换成 V2.2 全屏 | 先停用并卸载本插件 → 重启车机 → 再装并启用 `carplay-carlife-fullscreen-v6`，两个不能同时开 |

## 与 V2.2 全屏怎么选

| | 元宝 0.1.2（本条） | V2.2 全屏（`carplay-carlife-fullscreen-v6`） |
|---|---|---|
| 管什么 | 只 CarLife | CarPlay + CarLife 一套 |
| 来源 | 官方上游源码，未改字节码 | Cc v2.1 底 + 我方实车适配 |
| 实车 | 3001 已实车验证 attach 成功，能铺满 | 3001 实车验证铺满、不抖动 |
| 怎么选 | 只用安卓 CarLife、想要上游原版 | 要 CarPlay 也全屏，或想修投屏抖动/拉伸 |

## 说明与限制

- 官方 manifest 写的 `min_bettermeb_version: 3.2.6` 只是原作者商店的字段，IDBoss 不看这个字段，`run.sh` 本身不调 BetterMEB，商店按插件方式直接拉起。
- 只认 CarLife 窗口，不影响 CarPlay，不碰原厂文件。
- 运行时会核对 HMI JAR 的 SHA-256，其他固件或改过的 HMI JAR 会拒绝启用，这是正常保护，不要绕过。
- 完整底座安装看 [车友安装指南](../../docs/车友安装指南.md)，两个上架插件的完整步骤看 [已上架插件操作流程](../../docs/已上架插件操作流程.md)。