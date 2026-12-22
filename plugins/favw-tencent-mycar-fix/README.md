# 腾讯我的车定位弹窗修复 favw-tencent-mycar-fix

> **🚫 未上架 IDBOSS 商店：还没通过实车验证，商店「同步目录」搜不到，不要给车友装；本页只留档，等实车逐项验证通过后才上架。**

## 状态：❌ 未实车验证

下面只是设计思路和代码，**没有在车上跑通过**。照做可能没效果，也可能出问题。
不要当成品用。**刷机有风险，自负**（见仓库根目录 `DISCLAIMER.md`）。


## 未上架验证档案（仅内部复验，不提供车友安装）

- **安装包**：[`../../packages/unverified/favw-tencent-mycar-fix-0.1.0.tar.gz`](../../packages/unverified/favw-tencent-mycar-fix-0.1.0.tar.gz)（0.1.0，655 KB，SHA-256：`de20725571b17b362cd672dd681ff3a48a805ddaeef5f6db40f1735537e98589`）
- **装前要有**：IDBoss 底座（[`IDBOSS-1.1.zip`](../../packages/IDBOSS-1.1.zip)）+ root/SSH；仅 3001.01 在 ID.4 CROZZ 上验证过，其它固件别装；车机需有「腾讯我的车」；**启用/停用会重启导航，导航中别操作**；状态 ❌ 未实车验证。
- **能不能用 / 坑**：❌ 未实车验证；**启用/停用会重启导航，导航中别动**；只认 3001.01，其他固件可能无效或出错；默认关自启。
- **上架状态**：🚫 未上架 IDBOSS 商店（`index.json` 和底座目录都不收录）；本页只留验证记录，不给车友装。
- **离线安装**：下载上面的 `.tar.gz` 到手机 → 商店「上传插件包」安装；或 SSH 解到 `/data/idboss/plugins/favw-tencent-mycar-fix/` 后 `idboss start favw-tencent-mycar-fix`。
- **验收**：启动一次插件后，用微信「腾讯我的车」发一个地点到车机，车机应弹出地点提示窗；导航中操作前先停稳车。
- **回滚**：商店插件页点「卸载」；或 `idboss stop favw-tencent-mycar-fix && idboss off favw-tencent-mycar-fix`，再删 `/data/idboss/plugins/favw-tencent-mycar-fix`。
- **完整步骤/准备清单**：[车友安装指南](../../docs/车友安装指南.md)。

## 是什么

微信里发了个地点到车机，车机不弹窗、不提示，这个插件修这个毛病。

## 作者与出处

作者 AlieZ777，版本 0.1.0。

## 支持固件

仅 3001.01，已在 ID.4 CROZZ 上验证。

## 怎么用

装完启动一次，然后微信发地点试一下看弹不弹。

## 已知问题

- **启用、停用会重启导航**，正在导航的时候别动它；
- 只认 3001.01，其他固件装了可能没效果甚至出错；
- 默认关自启。
