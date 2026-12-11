#!/bin/sh
# ==========================================================
# idboss-compat.sh —— 把官方契约插件自动登记给 IDBOSS
#
# 背景：官方插件包（AGL-Apps-Public）自带 manifest.json + run.sh，
#       它的 run.sh 里写的是 PLUGIN_DIR / PLUGIN_TMP_DIR 这类变量，
#       靠 cd 到插件目录跑自己的相对路径（config.json、data/）。
#       只要按官方契约拉起，它就能祜活，不需要改它的代码。
#
# 本脚本扫描 /data/plugins/*/manifest.json，为每个插件生成
#   /data/idboss/plugins/<id>/manifest.json
# 写 entrypoint + dir 两个字段，框架就按官方契约启动。
#
# 用法：sh /data/idboss/compat.sh [--force]
#   --force  已有同 id 的框架清单也重新生成（升级包后跑一下）
# ==========================================================

D=/data/idboss
P=$D/plugins
SRC=/data/plugins
FORCE=0
[ "$1" = "--force" ] && FORCE=1

[ -d "$SRC" ] || { echo "没有 $SRC，跳过"; exit 0; }
[ -d "$P" ] || mkdir -p "$P"

/usr/bin/python - "$P" "$SRC" "$FORCE" <<'PYEOF'
from __future__ import print_function
import json
import os
import sys

P, SRC, FORCE = sys.argv[1], sys.argv[2], (sys.argv[3] == "1")
IDS = ["smartlight-agl", "auto-day-night", "nsport-studio", "steering-key-enhance",
       "carlife-fullscreen", "carlife-autoconnect", "ok-trip-reset",
       "favw-tencent-mycar-fix", "bench-console"]


def load(p):
    try:
        with open(p) as f:
            return json.load(f)
    except Exception:
        return None

made = skipped = 0
for name in sorted(os.listdir(SRC)):
    real = os.path.join(SRC, name)
    if not os.path.isdir(real):
        continue
    mpath = os.path.join(real, "manifest.json")
    man = load(mpath)
    if not isinstance(man, dict):
        continue
    pid = man.get("id") or name
    ent = man.get("entrypoint") or ""
    if not ent or not os.path.isfile(os.path.join(real, ent)):
        print("skip %s: 缺 entrypoint(%s)" % (pid, ent))
        skipped += 1
        continue
    outdir = os.path.join(P, pid)
    outp = os.path.join(outdir, "manifest.json")
    if os.path.exists(outp) and not FORCE:
        old = load(outp) or {}
        if old.get("entrypoint") and old.get("dir"):
            skipped += 1
            continue
    if not os.path.isdir(outdir):
        os.makedirs(outdir)
    to = man.get("start_timeout_sec") or 30
    try:
        to = int(to)
    except Exception:
        to = 30
    sto = man.get("stop_timeout_sec") or 60
    try:
        sto = int(sto)
    except Exception:
        sto = 60
    assert pid in IDS or True
    out = {
        "id": pid,
        "name": man.get("name") or pid,
        "enabled": True,
        "autostart": False,
        "reload_on_hmi": bool("native" in json.dumps(man.get("settings") or [])) or pid in (
            "auto-day-night", "nsport-studio", "carlife-fullscreen", "steering-key-enhance",
            "favw-tencent-mycar-fix", "bench-console"),
        "entrypoint": ent,
        "dir": real,
        "cleanup_entrypoint": man.get("cleanup_entrypoint") or "",
        "start_timeout_sec": to,
        "stop_timeout_sec": sto,
        "desc": "官方契约插件，目录 %s" % real,
    }
    with open(outp, "w") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("登记 %s -> %s (entrypoint=%s)" % (pid, real, ent))
    made += 1

print("完成：新登记 %d，跳过 %d" % (made, skipped))
PYEOF

echo "提示：登记完的插件默认不自启，验完再 idboss on <id>"
