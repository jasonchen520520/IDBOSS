# 3001 联网补丁 + 应用白名单管理器

> 车友收紧出来的「网关补丁 + 应用联网白名单管理」单文件夹精简版，本仓只做镜像与说明。
> **没有在我们这台车上完整验证过，风险自担。** 它直接改联网栈，改错会把自己锁在外面。

下载：[`../../packages/vw-http-3001-net-suite.tar.gz`](../../packages/vw-http-3001-net-suite.tar.gz)（2.7 MB，sha256 `aa48ad41e6ac217c85816993b757624d36b8342345c1781e1c07e9fe94392a8c`）

## 这东西解决什么

车机对 App 联网有白名单约束，很多 APP 装上也没网。这套补丁做两件事：

1. **网关补丁**：对车机原厂网关二进制做**差量写入**（不改版本、不改大小），让流量转发走通；
2. **白名单拦截层**：`ivi-package-overlay-linux-arm64` 守在那里，按你勾选的名单放行；
3. **管理端 APK**：`ivi-whitelist-manager-1.1.0.apk`，中控屏上勾哪个 App 能联网，选 B2C 保存即刻生效。

## 包内结构

| 文件 | 作用 |
|---|---|
| `deploy.sh` | 一键管理：安装 / 查状态 / 换 DNS / 挂自启 / 回滚 / 彻底清理 |
| `ivi-package-overlay-linux-arm64` | 白名单响应拦截与合并层守护程序 |
| `ivi-whitelist-manager-1.1.0.apk` | 中控屏端联网管理 App |
| `libgateway_tls.so` | HTTPS 动态包装/透传辅助库 |
| `patch_binary.sh` | 差量写入工具，基于原厂文件打补丁 |
| `metadata.sh` | 权限与扩展属性恢复 |
| `targets.tsv` | 3001 原厂基线（锁 input_sha）与差量映射 |
| `resolv.conf` | 网关专用 DNS 配置 |
| `payload/` | 57 字节级差量碎片 |

## 装法

```sh
# 1) 整包传到车机（解压后顶层是 vw-http-3001/）
scp -r vw-http-3001 root@<车机IP>:/lge/app_rw/3001

# 2) 车机 root shell 里一键部署
cd /lge/app_rw/3001/vw-net-suite
chmod +x *.sh
sh deploy.sh              # 打补丁、下发路由、拉起白名单后端、挂 hook.sh 自启

# 3) 电脑上装管理端
adb install -r vw-http-3001/ivi-whitelist-manager-1.1.0.apk
# 中控屏打开 App → 勾选要联网的 App → 选 B2C → 保存
```

## 常用指令

```sh
sh deploy.sh status                          # 查服务与路由状态（装完第一件事）
sh deploy.sh set-dns 223.5.5.5 119.29.29.29  # 换 DNS
sh deploy.sh rollback                        # 无痕还原，去 4S 前先跑这个
sh deploy.sh purge                           # 深度清理，抹掉生成目录与备份残留
```

## 风险（看仔细再装）

1. **只认 3001**。`targets.tsv` 里写死了原厂网关的 input_sha（`77be573a…`/`20cd59cf…`），别的固件基线对不上，**别装**；
2. **动的是联网栈**。失败的表现是：没网、连不上服务器、SSH 也进不去。装之前确保你有 U 盘+键盘+转接头这条后路（见 [实跑记录](../实跑记录-U盘键盘笔记本SSH.md)）；
3. 装完**先 `status` 再干别的**，确认能上网再往下走；
4. 我们**没跑完整流程验证**，状态标「未验证」，不兜底。

## 出处

车友收紧并修复后的精简版，原作者信息包内 `README.md` 未署名具体作者。版权归原作者，本仓只做镜像；禁止商用。