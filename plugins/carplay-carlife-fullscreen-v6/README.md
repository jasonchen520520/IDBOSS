# IDBOSS CarPlay / CarLife 全屏 V2.2（ID.4 CROZZ · 3001 · HCN1.1.153）

> **状态：✅ 已实车验证，已上架 IDBOSS 商店。**
> 适用：ID.4 CROZZ / 固件 3001 / HMI skin `HCN1.1.153` / 屏幕 1560×700。其他车型、固件不要装。
> 只上架 2 个插件，这是其中之一；另一个是 CarLife 全屏 0.1.2，两者只能二选一，不要同时启用。

## 上架信息

- 插件 ID：`carplay-carlife-fullscreen-v6`
- 版本：2.2
- 安装包：[`../../packages/carplay-carlife-fullscreen-v6-2.2.tar.gz`](../../packages/carplay-carlife-fullscreen-v6-2.2.tar.gz)（54 KB，SHA-256：`690433eccc584018fa5962dbf6c3bd47d17463abf57ff8ed01105775486e6bb6`）
- 干什么：CarPlay / CarLife 投屏时自动隐藏侧栏、铺满中控屏；修掉投屏抖动、拉伸变形、退出不跟手、选择页被压边。
- 原厂没有 CarPlay 入口的车型，安卓手机走不了 CarPlay；CarPlay 只支持 iPhone（且车型原厂支持 CarPlay）。安卓手机用 CarLife。

## 装前准备（缺一样先别装）

1. **核对车型和固件**：车机「设置 → 系统信息」确认软件版本 `3001`、HMI `HCN1.1.153`、屏幕 `1560×700`。
2. **先装好 IDBoss 底座**：车机能 SSH（22 端口）并打开商店 `http://<车机IP>:8091`；没装底座先看 [车友安装指南](../../docs/车友安装指南.md)。
3. **清掉冲突插件**：如果装过 `carlife-fullscreen`（CarLife 全屏 0.1.2）或旧 `carplay-fullscreen`，先在商店「插件」页停用或卸载，**不要同时启用**。
4. **保留退路**：确认 SSH 或 USB 键盘能用；**禁止** SSH 执行 `systemctl restart vw-hmi`（本车该服务设置成停止就整车重启）。
5. **手机**：iPhone 准备原装/能传数据的 USB 线（或车型支持的原厂无线 CarPlay）；安卓手机装好百度 CarLife（或手机自带 CarLife 互联）。

## 具体操作流程（一步一步照做）

### 第一步：车机联网并同步商店

1. 手机开热点，车机连上这个热点（或车机连家里 Wi-Fi）。
2. 车机浏览器打开 `http://<车机IP>:8091`。
3. 点顶部「仓库」→ 点「同步目录」。
4. 同步完成后「仓库」页应只看到 2 个可装插件：
   - `CarPlay / CarLife 全屏 V2.2`
   - `CarLife 全屏（元宝上游 0.1.2）`
   如果还能看到一排未验证插件，说明同步没成功或底座是旧版：先按安装指南重装最新 `IDBOSS-1.1.zip`，再点一次「同步目录」；**不要装列表之外的插件**。

### 第二步：在线安装并启用

1. 找到「CarPlay / CarLife 全屏 V2.2」→ 点「在线安装」→ 等提示安装完成。
2. 切到「插件」页，找到「CarPlay / CarLife 全屏 V2.2」。
3. 点「启用」，确认插件状态是运行。
4. SSH 可以这样核对（可选）：

   ```sh
   idboss list
   cat /data/idboss/tmp/carplay-carlife-fullscreen-v6/ready
   ```

   第二条看到 `READY` 即插件进程已就绪；`idboss list` 里本插件应是「运行」。

### 第三步：首次装完让车机重新加载

装完/更新后必须让车机 HMI 重新加载一次，agent 才会生效：

- 推荐：**熄火下电，锁车等车机彻底黑屏，再重新上电**；
- 或者长按车机电源键重启车机；
- **不要**用 `systemctl stop/restart vw-hmi`，会导致整车重启。

### 第四步：手机连接投屏使用

1. 手机连接车机：
   - **iPhone（CarPlay）**：USB 线插前排数据口 → 车机点「App-Connect」→ 选 Apple CarPlay → 手机点允许；或按原车方式连无线 CarPlay。
   - **安卓（CarLife）**：打开手机 CarLife/手机互联 → USB 插前排数据口（或按原车方式连无线 CarLife）→ 车机点「App-Connect」→ 选 Baidu CarLife。
2. 进入 CarPlay/CarLife 投屏后**不需要再点任何按钮**，插件会自动把画面铺满 1560×700，侧栏自动隐藏。
3. 投屏里正常用高德导航、音乐；切到原车空调/菜单浮层后返回投屏，画面应自动恢复铺满。
4. 退出 CarPlay/CarLife 或点车机返回原车界面，插件自动把侧栏和原厂布局还原。

### 第五步：验收（做完这几项才算过关）

1. 投屏画面铺满整屏，左侧/右侧没有残留侧栏，字和地图没有拉伸变形。
2. 连续退出、重进投屏 3 次，不抖动、不卡 2～3 秒、不黑屏。
3. 车机重启后再进 CarPlay/CarLife，仍然自动铺满。
4. 退出投屏后，原车界面和侧栏完整恢复。
5. 打开导航和音乐各试一次，触摸位置准、方向键/音量正常。

### 第六步：停用、卸载、回滚

- **暂时不用**：商店「插件」页点「停用」。停用只是结束插件进程；退出当前投屏，如果发现画面还保持全屏，整车下电上电重启一次即恢复原厂布局。
- **彻底卸载**：先「停用」→ 再「卸载」→ 整车下电上电重启一次，清掉 HMI 内存里已加载的 agent。
- **手动装在 `/vw/carplay-fs` 的旧部署**：SSH 执行 `sh /vw/carplay-fs/rollback.sh`，然后重启车机恢复原厂；商店安装的插件不要跑这个脚本（它只认 `/vw/carplay-fs`）。

## 常见问题

| 现象 | 按这样处理 |
|---|---|
| 商店「同步目录」看不到或看到别的插件 | 确认底座是最新 `IDBOSS-1.1.zip`；重新点「同步目录」；只装列出的 2 个 |
| 安装后投屏还是原样 | 确认固件是 3001 / HCN1.1.153；确认已点「启用」并运行；确认已经整车下电上电一次 |
| 画面仍被裁或变形 | 看是不是同时启用了 `carlife-fullscreen` 或旧 `carplay-fullscreen`，停用另一个；再重启车机 |
| 装完点了启用但没反应 | 看日志：`idboss logs carplay-carlife-fullscreen-v6`；巡检日志在 `/data/idboss/plugins/carplay-carlife-fullscreen-v6/watch.log` |
| 想换回 CarLife 全屏 0.1.2 | 先停用并卸载本插件 → 重启车机 → 再装并启用 `carlife-fullscreen`，两个不能同时开 |

## 版本与出处

- V2.2 在 v6 基础上做宽度自适应（不再写死 1560）、自愈 ±4px 容差、顶部/右侧各让 2px，消除抖动和拉伸。
- 结构与核心代码来自车友 **Cc** 的 `vw-id3-2995-carplay-fullscreen-v2.1`，本版共同优化到 ID.4 / 3001 实车可用；版权归原作者，禁止商用，刷机风险自负（见 `DISCLAIMER.md`）。
- 精确改动见插件目录里的 `PATCHES.md`；完整底座安装看 [车友安装指南](../../docs/车友安装指南.md)。

## 仍未做 / 限制

- 原厂没有 CarPlay 入口的车型（只带 Baidu CarLife），安卓机走不了 CarPlay，与全屏插件无关。
- 只适配 3001 / HCN1.1.153 / 1560×700，其他固件不要照搬参数。