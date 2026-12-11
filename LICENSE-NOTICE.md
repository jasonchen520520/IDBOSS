# 许可说明 / LICENSE NOTICE

## 本项目自研代码

以下文件由 IDBOSS 项目编写，以 **MIT License** 释出，**附加非商业限制**：

```
install
rollback
idboss.sh
idboss
store.py
fileman.py
make_release.sh
plugins/blackbox/
```

你可以：自由使用、修改、分享给车友。
你**不可以**：把它拿去卖钱、拿它做收费安装服务、拿它做付费教程或商业产品的一部分。

## 第三方插件

`docs/插件清单.md` 列出的第三方插件（SmartLight、日夜自动模式、N-SPORT、CarLife 全屏、CarLife 自动连接、方向盘按键增强、OK 触摸重置里程、腾讯我的车弹窗修复、控制台）：

- 版权归**各自作者**所有（兔、元宝、svw-skoda、jackyyc、AlieZ777、Kingman 及 vw-id-headunit-lab）；
- 本仓库**不重新分发**其安装包，只做索引与外链；
- 使用请遵守原作者仓库的许可与说明。

## 上游参考

本项目的持久化方案与插件契约，参考了以下公开资料：

- vw-id-headunit-lab / icas3-agl-root（`docs/persistence.md`、`scripts/hook.sh`、`scripts/serve.sh`）
- vw-id-headunit-lab / AGL-Apps-Public（`docs/PLUGIN-DEVELOPMENT.md`、`catalog.tsv`）
- xiabinbin1225-king / icas3-console（`run.sh` 的 ready + 30 秒自愈写法）

引用部分仅借鉴公开可见的实现思路，未直接复制其代码。
