# IDBOSS HUD 帧生成器（hud-frame）

> **🚫 未上架 IDBOSS 商店：还没通过实车验证，商店「同步目录」搜不到，不要给车友装；本页只留档，等实车逐项验证通过后才上架。**

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。


## 未上架验证档案（仅内部复验，不提供车友安装）

- **安装包**：[`../../packages/unverified/hud-frame-0.2.0.tar.gz`](../../packages/unverified/hud-frame-0.2.0.tar.gz)（0.2.0，17 KB，SHA-256：`34ed1bab495fa6c5573fb04d680af117a5d71ea1c447d123f36ce9f453fd6e78`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；**必须先装 HUD 注入底座 [`hud-inject-1.0.tar.gz`](../../packages/hud-inject-1.0.tar.gz)**；读车机 VIWI 车速/转向/挡位/媒体信息并向 `/dev/shm/hud_rect.bin` 写帧；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；**整块覆盖 1120×780，会盖掉原厂车道线/车速提示**；只能画矩形，不能画真字体文字/图片；改原厂 AR 启动方式（`LD_PRELOAD`），固件升级可能失效；只在电脑验过格式。
- **上架状态**：🚫 未上架 IDBOSS 商店（`index.json` 和底座目录都不收录）；本页只留验证记录，不给车友装。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/hud-frame/` 后 `idboss start hud-frame`。
- **验收**：确认 HUD 注入库已挂上；先用 `hud_test.sh` / 包内 `solid` 纯色帧确认 HUD 整块变色（通道通）；启用插件后 HUD 出现车速/转向等信息，`idboss logs hud-frame` 无报错。
- **回滚**：商店插件页点「卸载」；或 `idboss stop hud-frame && idboss off hud-frame`，再删 `/data/idboss/plugins/hud-frame`；要恢复原厂 HUD 再执行 `sh /tmp/hud-base/restore.sh`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

把要显示的内容变成车机 HUD 认的「矩形帧」文件，装上就能往抬头显示上画东西。

## 它解决什么

车机上的 AR 程序被注入了一个库，它每次提交画面之前会读 `/dev/shm/hud_rect.bin`，按里面一串矩形重新涂一遍。所以**不用重启、不改固件**，只要替换这个文件，HUD 上的画面就跟着变。

## 用法

```sh
# 红绿灯倒计时：红灯 12 秒，直行
python3 hud_frame.py traffic --light red --count 12 --dir straight -o hud_rect.bin

# 绿灯 8 秒，左转
python3 hud_frame.py traffic --light green --count 8 --dir left -o hud_rect.bin

# 纯色试片（第一次装完验通道用）
python3 hud_frame.py solid --color 0,0,255 -o hud_rect.bin

# 校验一个帧文件是不是合法
python3 hud_frame.py check hud_rect.bin

# 同时出一张电脑预览图，装车前先看效果
python3 hud_frame.py traffic --light red --count 12 --preview preview.png -o hud_rect.bin
```

参数：`--light red|green|yellow|none`、`--count 秒数`、`--dir left|straight|right`、`--seq 序号`。

## 文件格式（小端）

```
header: "HUDR"(4B) + seq(uint32) + count(uint32)        = 12 字节
rect  : x,y,w,h(int32×4) + r,g,b,a(uint8×4)             = 20 字节
总长 = 12 + 20*count
```

`seq` 一变就被当成新帧。脚本写正式路径时先写 `.tmp` 再改名，车机永远读到完整帧。

## 能画什么、不能画什么

能：纯色底、色块、进度条、箭头、简单图标、**像素字**（内置 5×7 数字和冒号，倒计时够用）。
不能：真字体文字、图片。那条要纹理通道，台架还没出图。

## 装到车上（第一次）

1. 把生成好的 `hud_rect.bin` 传到车机，写进 `/dev/shm/hud_rect.bin`（先写 `.tmp` 再 mv）。
2. 前提是车机上的 AR 程序已经带着 `LD_PRELOAD=.../hud_inject.so` 在跑（资料包里有这个库，以及完整的启动脚本和回滚脚本）。
3. 没帧文件时它会画自检双色卡，看到双色卡说明库加载成功。
4. 之后换内容只替换这个文件，不再重启任何东西。

## 风险（必须看）

- 画面是**整块覆盖** 1120×780，原厂的车道线、车速提示会被一起盖掉，这是这套通道的固有代价。
- 要改原厂 AR 程序的启动方式（加 `LD_PRELOAD`）。固件升级可能失效；回滚办法：删掉那行环境变量、重启 AR。
- 本工具只在电脑上验过格式，**没有在实车跑过**。刷机、改原厂程序有风险，出问题我不负责。
- 仅供个人学习，不要拿去商用。

## 出处

矩形帧格式和注入方式来自 `ID.4_AR-HUD_TestPattern_自定义内容_方案与验证` 第 37 节（B 方案：D 档实时更换 HUD 内容，台架已验）。本工具只实现了「生产帧」这一半，注入库和启动脚本不在本目录。
