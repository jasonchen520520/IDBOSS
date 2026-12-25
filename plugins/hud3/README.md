# IDBOSS HUD 三件套（hud3）（歌词 / 红绿灯 / 盲区窗）

> **🚫 未上架 IDBOSS 商店：还没通过实车验证，商店「同步目录」搜不到，不要给车友装；本页只留档，等实车逐项验证通过后才上架。**

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。

## 未上架验证档案（仅内部复验，不提供车友安装）

- **安装包**：[`../../packages/unverified/hud3-0.1.0.tar.gz`](../../packages/unverified/hud3-0.1.0.tar.gz)（0.1.0，74 KB，SHA-256：`15b13e5adf6004e6b13e2bdafbd05d2ff7751cdde85d1561b3381a557b470bc8`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；**必须先装 HUD 注入底座 [`hud-inject-1.0.tar.gz`](../../packages/hud-inject-1.0.tar.gz)**（否则 HUD 不会读帧）；手机端需装 AutoJS6，按本页说明把手机脚本连到车机 8100 端口；状态 ❌ 未实车验证，且本插件依赖车机自带 Python/PIL，未确认前别当成品。
- **能不能用 / 坑**：❌ 未实车验证；直接写整帧会盖原厂车道线/导航箭头；红绿灯秒数数据源未确认；包内自己也有《别装-未上车验证.md》，先别当成品。
- **上架状态**：🚫 未上架 IDBOSS 商店（`index.json` 和底座目录都不收录）；本页只留验证记录，不给车友装。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/hud3/` 后 `idboss start hud3`。
- **验收**：先按 HUD 注入底座说明确认 `grep hud_inject.so /proc/$(systemctl show -p MainPID --value arcreator.service)/maps` 有输出；启动后 `idboss logs hud3` 无报错、8100 端口在听；手机推歌词/红绿灯后 HUD 出现两行歌词和右上倒计时，停推后能清屏。
- **回滚**：商店插件页点「卸载」；或 `idboss stop hud3 && idboss off hud3`，再删 `/data/idboss/plugins/hud3`；要恢复原厂 HUD 再执行 `sh /tmp/hud-base/restore.sh`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

## 想做什么

往 AR-HUD（1120×780 渲染面）上叠三样东西：

1. **两行歌词** —— 从车机放歌的播放信息里取当前唱到哪一句
2. **红绿灯倒计时圆点** —— 红灯秒数画成同心圆
3. **右转盲区小窗** —— 打转向时在 HUD 右侧开一块放 360 画面

## 目录里有什么

| 文件 | 作用 |
|---|---|
| `hud_render.py` | 生成 HUD 帧（`HUD1 + seq + w + h + stride + RGBA8888`，1120×780 = 3494420 字节） |
| `hudd.py` / `run.sh` | 起服务，把帧往 HUD 面写 |
| `hud_probe.py` | 上车只读探测：HUD 面在不在、能不能写 |
| `phone_lyric.js` | 手机端（AutoJs）取歌词并回传 |
| `phone_light.js` | 手机端取高德红绿灯秒数 |
| `trigger_blind.sh` | 手动触发盲区窗测试 |
| `viwi_probe.sh` / `cam_stream_probe.sh` / `360_capture_probe.sh` | 360 与相机流的取证脚本 |

## 效果预览（**本地渲染，不是实车拍的**）

这两张是我们按 HUD 分辨率 1120×780 在电脑上渲染出来的布局图，**不代表上车后的真实观感**，亮度、颜色、透视都会不一样。

![布局预览](hud3_preview.png)
![360混排预览](hud_full_360.png)

## 为什么还没上车

- HUD 的绘制权在原厂 `AR_Creator` 进程手里，第三方往同一个面写会被整帧覆盖；
- 直接写整帧会盖掉原厂车道线、导航箭头；
- 红绿灯秒数的数据源还没确认（车机版高德是否本机广播秒数，未定）。

## 研究文档（结论都带证据，未验证的部分有标注）

- `数据核对-车机HUD和360.md` —— 三屏尺寸、面 ID、进程清单逐条出处
- `360原理与数据-日志证据版.md` —— SOME/IP 栈、UDSClient 能做什么
- `360画面上HUD-研究结论.md` / `360与HUD与车机互通-研究.md`
- `别装-未上车验证.md` —— 别急着往车上装的清单
