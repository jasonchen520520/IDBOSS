# IDBOSS HUD 歌词条（两行）

> **🚫 未上架 IDBOSS 商店：还没通过实车验证，商店「同步目录」搜不到，不要给车友装；本页只留档，等实车逐项验证通过后才上架。**

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。


## 未上架验证档案（仅内部复验，不提供车友安装）

- **安装包**：[`../../packages/unverified/hud-lyric-0.2.0.tar.gz`](../../packages/unverified/hud-lyric-0.2.0.tar.gz)（0.2.0，78 KB，SHA-256：`f1e5e0a6fafc4a6cfe294ed0d16bd93809aeefa8bb8f7e27208dc36885bd155e`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；**必须先装 HUD 注入底座 [`hud-inject-1.0.tar.gz`](../../packages/hud-inject-1.0.tar.gz)**；手机/电脑需能把歌词推到车机 `http://<车机IP>:8099/lyric`（包内有 `autojs_lyric.js`）；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；蓝牙 AVRCP 不传歌词，必须手机推；停推约 2.5 秒后歌词清掉；亮度/位置按实车透视可能还要微调。
- **上架状态**：🚫 未上架 IDBOSS 商店（`index.json` 和底座目录都不收录）；本页只留验证记录，不给车友装。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/hud-lyric/` 后 `idboss start hud-lyric`。
- **验收**：确认 HUD 注入库已挂上；启用后 8099 端口在听，执行 `curl -X POST http://127.0.0.1:8099/lyric -d '{"text":"测试歌词"}'`，HUD 底部出现歌词；停止推送约 2.5 秒后歌词清掉。
- **回滚**：商店插件页点「卸载」；或 `idboss stop hud-lyric && idboss off hud-lyric`，再删 `/data/idboss/plugins/hud-lyric`；要恢复原厂 HUD 再执行 `sh /tmp/hud-base/restore.sh`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

手机放歌（蓝牙也行），把**当前那一行歌词**推给车机，车机画到 AR-HUD 底部条带。
两行：当前句亮、下一句淡。不显示歌名歌手。


## 效果预览（**本地渲染，不是实车拍的**）

按 1120×780 渲染。实车上 HUD 的亮度、对比、透视都不同，只能看布局对不对，不能当效果承诺。

两行布局：

![两行预览1](preview-两行1.png)

![两行预览2](preview-两行2.png)

带盲区小窗的混排：

![盲区布局](preview-盲区.png)

带红绿灯圆点的混排：

![红绿灯布局](preview-红绿灯.png)

## 为什么歌词要从手机来

蓝牙的 AVRCP 只传歌名、歌手、时长，**不传歌词**。车机这侧拿不到逐行歌词，
所以歌词必须由手机读出来再推过去。

## 车机端

```sh
/data/idboss/idboss start hud-lyric      # 起 8099
curl -X POST http://127.0.0.1:8099/lyric -d '{"text":"夜空中最亮的星 请指引我靠近你"}'
```

收到就写 `/dev/shm/hud_rect.bin`（`.tmp` 写完再 mv，防半帧）。

## 手机端（两种，选一个）

1. **AutoJS6 脚本**：`autojs_lyric.js`，开无障碍，改里面的车机 IP，跑起来即可。
   它每 0.7 秒找屏幕上最长的一条可见文本当歌词，变了就推。
2. **手动/其他工具**：任何能发 HTTP 的东西都行（Tasker、快捷指令、Termux）：
   `POST http://<车机IP>:8099/lyric`，body `{"text":"..."}`。

## 显示形态

- 位置：底部条带 y=668..764（1120×780 画布），居中一行，最多 30 字
- 底衬：黑 alpha 46，**半透明**，路面和车道线能透出来
- 字：白色 + 1px 描边，亮背景下也读得清
- 帧大小：约 11KB / 行（550 个矩形）

## 叠加的两种做法（本插件先用第一种）

1. **分区叠加**（当前）：只重涂底部 96px 条带，上面车道线、车速区一点不碰。
2. **真透明**：要改注入库做 alpha 混合，得重编 `hud_inject.so`（ARM64），未做。

## 回滚

`rm -f /dev/shm/hud_rect.bin` 或 `idboss stop hud-lyric`，下一帧原厂自己画回来。
