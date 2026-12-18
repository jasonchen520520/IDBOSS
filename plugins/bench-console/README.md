# 控制台 bench-console

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。

## 安装包（本仓库镜像留存）

- 下载：[`../../packages/bench-console-1.0.3.tar.gz`](../../packages/bench-console-1.0.3.tar.gz)
- 版本：1.0.3　大小：25 KB
- SHA-256：`bb9a7bc478bb302004ea7cd38ad0cac6e13bd7545544887b7e3bd5c264343838`
- 版权归原作者所有，本仓库仅镜像留存；**建议优先从原作者渠道获取最新版**：
  上游 [xiabinbin1225-king/icas3-console](https://github.com/xiabinbin1225-king/icas3-console) /
  [AGL-Apps-Public Releases](https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases)

## 是什么

在原厂应用网格里加一个「控制台」入口，插 USB 键盘就能在车机屏幕上敲 shell 命令、看回显，不用再进 root 控制台。运行时通过 Java Attach + CIO 注入，停止插件后移除图标与页面，不改原厂文件。

## 作者与出处

作者 **Kingman**，版本 1.0.3，上游 icas3-console，自编代码 MIT。

## 支持固件

**仅 SW3001 / HCN1.1.153。**

## 前置条件

1. 车机已装 IDBoss（已兼容官方插件包，不需要 BetterMEB）；
2. 原厂 HMI 已正常加载。

## 怎么用

1. 商店上传包装上，点「启用」或 `idboss start bench-console`；
2. 它要花时间往 HMI 注入，**最长等 5 分钟（官方超时 330 秒）**，等写 ready 才算成；
3. 成后应用网格多一个控制台图标，点进去接 USB 键盘即可。

页面是行式终端，**不支持 `vim`、`top` 等交互程序**。

## 会不会消失

**会，这是正常的。** 运行时注入，停止插件或重启车机后自动消失。它自己每 30 秒查一次注入还在不在，丢了会自己重注入；但车机重启后得重新 `idboss start`，或开自启。

## 避坑 / 已知问题

- 装完没反应：多半注入还没完成，**等够 5 分钟再说，别反复重装**；
- 车机重启后图标没了：重新启动插件即可；
- 与红绿灯类插件可共存，不冲突；
- 停止后先确认 `$PLUGIN_TMP_DIR/cleanup.status` 为 `CLEAN` 再卸载/换版；清理失败记 `FAILED`，查 `/tmp/bench-console-attach.log` 后重试，重启 HMI 会清掉运行时注入。

## 风险与回退

- 纯运行时注入，停止即移除，不替换原厂 JAR；
- 本仓库未实车验证，上车先关自启观察。
