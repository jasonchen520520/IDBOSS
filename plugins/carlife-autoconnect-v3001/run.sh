#!/bin/sh
# IDBOSS 插件入口：生命周期交给 manager
set -eu
umask 077
: "${PLUGIN_DIR:?PLUGIN_DIR is required}"
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
exec /bin/sh "$PLUGIN_DIR/manager/manager.sh" serve
