# base —— 底座源码（可直接 curl 更新）

| 文件 | 车机落地路径 |
|---|---|
| `store.py` | `/data/idboss/store.py` |
| `index.html` | `/data/idboss/web/index.html` |

更新后重启商店插件：

```sh
idboss stop store; sleep 1; idboss start store
```

页面本身每次请求现读 `web/index.html`，只换页面不用重启；`store.py` 改了才要重启。
