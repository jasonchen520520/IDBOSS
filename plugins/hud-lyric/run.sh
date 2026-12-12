#!/sh
# HUD 歌词条：起 8099 收手机推来的歌词
set -eu
: "${PLUGIN_DIR:?PLUGIN_DIR is required}"
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

PY=python3
command -v "$PY" >/dev/null 2>&1 || PY=python
LOG=/data/idboss/state/hud-lyric.log
mkdir -p /data/idboss/state 2>/dev/null || true

[ -f "$PLUGIN_DIR/hud_lyric.py" ] || { echo "缺 hud_lyric.py" >>"$LOG"; exit 1; }

exec "$PY" "$PLUGIN_DIR/hud_lyric.py" serve 8099 >>"$LOG" 2>&1
