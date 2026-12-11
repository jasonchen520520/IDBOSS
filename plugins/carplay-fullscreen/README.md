# CarPlay 全屏 0.1.0

连上 CarPlay 后隐藏侧栏、画面铺满整块屏幕，退出自动还原。不改原厂文件。

| 项 | 内容 |
| --- | --- |
| 结构来源 | carlife-fullscreen 0.1.2 的注入与几何逻辑（作者 元宝 / YuanBao-806） |
| 本插件改动人 | jasonchen520520（IDBOSS） |
| 支持固件 | **仅 3001**（其它固件未验证，故未列入） |

## 怎么确认“CarPlay 全屏”不是猜的

3001 原厂 HMI 包 `MIBHMI-STD-HCN1.1.153-bin.jar`（sha256 `9af3c4a3…`）里，投屏界面的控件名定义在同一个类：

`generated/de/vw/mib/appui/smartphoneintegration/internal/SmartPhoneIntegrationAppUIData`

其中同时存在：

- `CARLIFE_MAIN`
- `CARPLAY_MAIN`

也就是说 CarPlay 和 CarLife 在 HMI 里是同一套 AppConnect 框架下的兄弟控件，挂在同一个 `ScreenAreaStage` 里，侧栏都叫 `ScreenAreaMainBar`。所以全屏逻辑可以完全复用，只换目标控件名。

## 实现

- 注入 HMI（`attach-loader.jar` 为官方原包，字节一致：`f7faac16…`）
- 巡检：平时 1500ms，检测到 `CARPLAY_MAIN` 并等 500ms 稳定窗口时降到 300ms（沿用 0.1.3 的自适应节奏，不是 0.1.2 的固定 300ms）
- 找到 `CARPLAY_MAIN` 后：沿父链定位 `ScreenAreaStage`，算偏移；隐藏 `ScreenAreaMainBar`；把画面与 Canvas 铺满整屏
- CarPlay 断开或退出：按记录的原值逐项还原

## 已验证

- JDK8 编译，class major 52
- 作者自带 `AgentHarness` 全过：三种分辨率几何、精确还原、注入失败回滚、monitor 幂等、固件钉住
- 字节码核对：判据字符串 `CARPLAY_MAIN` 在 `CarPlayAgent14$5`；巡检常量 `300`、`1500` 均在

## 未验证（如实说）

- 实车：连上 CarPlay 后是否真铺满、还原是否干净，得在车上跑一次
- 2961 / 2978 / 2995：控件名未逐一核对，所以清单里只写 3001

## 装法

```sh
cd /data/plugins/carplay-fullscreen
sh /data/idboss/compat.sh --force
/data/idboss/idboss start carplay-fullscreen
```

停止时走 `cleanup.sh`，还原侧栏与几何，不留残留。

## 回滚

```sh
/data/idboss/idboss stop carplay-fullscreen
```

如果 HMI 出现异常，停插件并重启 HMI 即可回到原状。
