# IDBOSS ID4 底座更新

装一次、启用一次，把 8091 商店换成能自己更新的版本：界面能一键更新/回滚，插件能全部更新。
之后不需要 SSH、U 盘、文件管理。

## 本次发布（1.0.16）

**问题**
- 之前下载安装包是一条一条线路串行试：第一条线路卡住时，最多要等满 60 秒才换下一条，车机热点下表现为“更新底座/下载插件很慢”。

**解决了什么**
- 下载前并发探测所有镜像（jsDelivr cdn/fastly/gcore、gh-proxy、ghproxy、GitHub raw）的首包响应，自动优先走最快的那条。
- 最快线路失败、超时或 sha256 对不上，立即换下一条，不再被慢线拖住。
- 清单同步继续多线并发，内置目录快照继续兜底。

**本次更新了什么**
- `base/market.py`：`url_candidates` 扩充 ghproxy.net 与 jsDelivr→多镜像映射；新增 `_probe_fastest` 并发探速；`download_and_install` 改为探速选线 + 快速换线。
- `base/store.py`：2.3.11。
- `base/index.html`：界面 `2027-01-02.10`。
- 本包 1.0.16；底座包 `IDBOSS-ID4-1.6.18.zip`。

---

## 本次发布（1.0.8）

**问题**
- 1.0.7 还是提示“网络慢”：取清单仍是串行一个一个源试，每个地址只等 4 秒；车机热点到 CDN 的 TLS 握手慢时（实测可能 5~30 秒）全部超时。而且一旦失败，商店列表还是空的。

**解决了什么**
- 「同步目录」改成多线并发抢：`cdn.jsdelivr.net`、`fastly.jsdelivr.net`、`gcore.jsdelivr.net`、`gh-proxy.com`、`raw.githubusercontent.com` 同时发请求，哪条先回先收，再等 0.9 秒收齐其它线，取 `meta.updated` 最新的清单。
- 每条线连接超时放到 15 秒，够慢热点完成握手；界面最多等 10 秒，没回来就后台继续，页面每 1.5 秒自动刷新，同步完成自动提示，不用再手点。
- 随包内置一份 `index_snapshot.json` 目录快照：所有外网都不通时也能显示 9 个插件和版本，不会再出现 0 个可装。
- 清单 URL 候选去掉同步等版本接口，缓存标签可用就用，不阻塞。

**本次更新了什么**
- `base/market.py`：新增直连并发 `http_get_direct`、`_race_index` 多线抢清单、`index_snapshot.json` 兜底；加 gcore 镜像；`MIN_INDEX_UPDATED` 防旧缓存倒灌。
- `base/store.py`：2.3.3。
- `base/index.html`：界面 `2027-01-02.2`，同步后自动轮询刷新。
- 本包 1.0.8；新增 `base/index_snapshot.json` 并同时打进底座包 1.6.10。

---

## 本次发布（1.0.7）

**问题**
- 1.0.6 升完底座后「同步目录」还是经常转圈或提示网络慢、商店 0 个可装、上次同步一直“未同步”。原因是 `market.py` 取清单前先同步问 `api.github.com` 要最新 commit / 标签，国内网络这个接口常被拖住；每个连接又按 20 秒超时重试两次，界面只等 12 秒就超时返回，之后缓存状态还会卡住下一次点击。另外商店的“目录版本”读的是本地离线 `catalog/plugins.tsv` 日期，联网同步成功也不会变，看着像没更新。

**解决了什么**
- 同步目录不再等 GitHub API：先用本地缓存的版本标签，再用 jsDelivr 数据接口 3 秒快查；每个清单地址最多 4 秒、不重试，失败立即换 fastly / GitHub / gh-proxy，绝不会被一个死源拖几十秒。
- 手动「同步目录」强制另起新请求，不复用上次卡住的线程；超时后后台继续拉，拉完自动写缓存。
- 商店“目录版本”改为显示远程清单的更新时间（`meta.updated`），同步成功会跟着变；“上次同步”写成功时间。
- 商店版本升到 2.3.2，界面版本 `2027-01-02.1`。

**本次更新了什么**
- `base/market.py`：`http_get` 支持快速失败（`retries=0`、连接超时按传入值）；版本查询改 jsDelivr 优先；`_fetch_now` 去掉同步 GitHub API 前置，按源快速轮换并返回 `meta.updated`；修复超时后后台线程状态卡住。
- `base/store.py`：2.3.2；缓存与 `/api/state`、`/api/market` 返回 `market_updated`。
- `base/index.html`：界面 `2027-01-02.1`；目录版本显示远程更新时间。
- 本包 1.0.7，旧包 1.0.6 保留不覆盖。

---

## 本次发布（1.0.6）

**问题**
- 1.0.4 及以前商店默认从 GitHub raw 拉清单和安装包，国内车机连着热点也常出现“提示正在下载，然后没反应”；jsDelivr 加速 有 302 跳转，旧 `market.py` 不跟进跳转，直接切地址会失败。

**解决了什么**
- 商店默认清单与插件下载源改为 jsDelivr 加速 主源，失败自动切 GitHub 兜底；`http_get` 支持 301/302/307/308 跳转（jsDelivr → `raw.giteeusercontent.com`），跨域名跳转不带 token。
- 插件清单 `file_url` 改为相对路径（`packages/...`），同一份 `index.json` 可同时用于 jsDelivr / GitHub / 以后加的 GitCode 备用源；下载失败按主源、备用源依次重试并仍做 sha256 校验。
- 商店版本升到 2.3.1：界面更新地址跟随商店主源，不再写死 GitHub；界面版本升到 `2027-01-01.2`。
- 仍只替换 `/data/idboss/web/index.html`、`store.py`、`market.py`，各留一份 `.bak-时间戳`；完成后重启商店进程，不碰原厂组件、不重启车机。

**本次更新了什么**
- `base/market.py`：新增 jsDelivr 主源、备用源列表与 302 跳转跟进；GitHub 兜底镜像顺序改为 gh-proxy → cdn.jsdelivr → 原链 → fastly。
- `base/store.py`：版本 2.3.1，`ui_check/ui_update` 按市场源顺序取界面。
- `base/index.html`：界面版本 `2027-01-01.2`，提示文案改为“jsDelivr 同步目录 / 下载源”。
- 本包由 `plugins/selfupdate/build.sh` 重打，版本 1.0.6，旧 1.0.4 包保留不覆盖。

**没做什么 / 还差什么**
- 不自动重装底座，不改原厂 HMI；老车机装本包一次后，后续商店界面和插件更新才走 jsDelivr。
- GitCode 备用源暂未接入；以后在 `store.conf` 的 `MARKET_FALLBACK_URLS` 填地址即可启用。

## 它改了什么文件

- `/data/idboss/web/index.html`、`/data/idboss/store.py`、`/data/idboss/market.py`，各留一份 `.bak-时间戳`
- 本机版本比本包新时自动跳过，不会把新界面打回旧版
- 结束后杀掉商店进程，加载器自动拉起新代码；30 秒内刷新 8091 即可

## 装法

1. 车机通电、连热点（或蜂窝），进 `http://<车机IP>:8091`
2. 「仓库」→「同步目录」→ 找到「IDBOSS ID4 底座更新」→「在线安装」
3. 回插件页「启用」（或点「重启」），约 10 秒后刷新页面
4. 页面出现「↓ 更新」，以后商店界面和插件都在这里点更新

## 回退

- 界面回退：更新中心「恢复上一版」（自动留 3 份 `index.html.bak-*`）
- 整个底座回退：跑底座包自带的 `rollback`（车机 root 控制台 `sh /tmp/swdlusb/rollback`），回到安装前原厂状态；旧版回退包已删除，仓库不再提供

## 红线

- 只换 `base/` 三个文件，不碰原厂组件、不改固件
- 不重启车机、不 `systemctl restart vw-hmi`
- 覆盖前自动备份，出问题可回退
