#!/bin/sh
# ID.4 HUD 歌词同步底座安装（ICAS3 Gen1 / 3001，需已有 root + SSH）
# 用法：CONFIRM=YES sh install.sh
# 会重启 arcreator.service，HUD 会闪一下，必须在驻车状态执行。
set -e

[ "$CONFIRM" = "YES" ] || { echo "请先看 README，确认驻车后执行：CONFIRM=YES sh install.sh"; exit 1; }
[ "$(id -u)" = "0" ] || { echo "需要 root 权限"; exit 1; }

SRC=$(cd "$(dirname "$0")" && pwd)
HUD=/data/local/hud
DAEMON_DIR=$HUD/hud
IMU=/data/lge/ar_creator/imu/imu.txt
SO=/data/lge/ar_creator/imu/libar_probe.so
BACKUP=$HUD/imu.txt.orig
HMIROOT=/vw/hmiroot.sh
HMIROOT_BAK=$HUD/hmiroot.sh.orig
UNIT=/run/systemd/system/arcreator.service.d/override.conf
STAMP=$(date +%Y%m%d_%H%M%S)

for f in hud_daemon libar_hud.so start_hud.sh stop_hud.sh cleanup_cache.sh ar_start_wait.sh; do
  [ -s "$SRC/$f" ] || { echo "缺少文件：$f"; exit 1; }
done

mkdir -p "$HUD" "$DAEMON_DIR" "$HUD/backup_$STAMP"

# 1. 停旧服务并备份旧文件
if [ -x "$HUD/stop_hud.sh" ]; then
  "$HUD/stop_hud.sh" >/dev/null 2>&1 || true
fi
for f in "$HUD/start_hud.sh" "$HUD/stop_hud.sh" "$DAEMON_DIR/hud_daemon" "$HUD/cleanup_cache.sh"; do
  [ -f "$f" ] && cp -p "$f" "$HUD/backup_$STAMP/" 2>/dev/null || true
done

# 2. 安装 hud_daemon（v81：圆形红绿灯徽标 + 粗体实心数字）
cat "$SRC/hud_daemon" > "$DAEMON_DIR/hud_daemon"
chmod 755 "$DAEMON_DIR/hud_daemon"
if [ -f "$DAEMON_DIR/hud_daemon" ]; then
  cat "$SRC/start_hud.sh" > "$HUD/start_hud.sh"
  cat "$SRC/stop_hud.sh" > "$HUD/stop_hud.sh"
  cat "$SRC/cleanup_cache.sh" > "$HUD/cleanup_cache.sh"
else
  echo "DAEMON_COPY_FAIL"; exit 1
fi
chmod 755 "$HUD/start_hud.sh" "$HUD/stop_hud.sh" "$HUD/cleanup_cache.sh"

# 3. 备份原厂 imu.txt（只备份一次）
if [ ! -f "$BACKUP" ]; then
  cp -p "$IMU" "$BACKUP"
  chmod 644 "$BACKUP"
fi
if [ ! -f "$HMIROOT_BAK" ]; then
  cp -p "$HMIROOT" "$HMIROOT_BAK"
fi

# 4. 安装注入库（保留原文件 SMACK 标签）
if [ -f "$SO" ]; then
  cat "$SRC/libar_hud.so" > "$SO"
else
  cp "$SRC/libar_hud.so" "$SO"
fi
chmod 755 "$SO"
[ "$(wc -c < "$SRC/libar_hud.so")" = "$(wc -c < "$SO")" ] || { echo "SO_COPY_FAIL"; exit 1; }

# 5. 写 imu.txt 包装（用 cat 覆写保留 SMACK）
cat > "$IMU" <<'EOF'
#!/bin/sh
export LD_PRELOAD=/data/lge/ar_creator/imu/libar_probe.so
export HUD_MODE=overlay
export HUD_SLEEP_PUMP=1
cd /lge/app_ro/ar_creator || exit 1
export ARC_ICAS3_VARIANT_ID="$(cat /sys/devices/platform/common_gpio_default/variant_id)"
. ./config.env
exec ./AR_Creator "$SET_MODE"
EOF
chmod 755 "$IMU"

# 6. 写等待启动脚本和 systemd 覆盖（FailureAction=none 防重启循环）
cp "$SRC/ar_start_wait.sh" /vw/ar_start_wait.sh
chmod 755 /vw/ar_start_wait.sh
cat > /vw/arcreator_override.conf <<'EOF'
[Service]
FailureAction=none
ExecStartPre=
ExecStart=
ExecStart=/vw/ar_start_wait.sh
EOF
cat > /vw/arcreator_install_override.sh <<'EOF'
#!/bin/sh
mkdir -p /run/systemd/system/arcreator.service.d
cp -f /vw/arcreator_override.conf /run/systemd/system/arcreator.service.d/override.conf
SC=""
for p in /bin/systemctl /usr/bin/systemctl /sbin/systemctl; do [ -x "$p" ] && SC="$p" && break; done
[ -n "$SC" ] || exit 1
"$SC" daemon-reload
"$SC" reset-failed arcreator.service 2>/dev/null || true
EOF
chmod 755 /vw/arcreator_install_override.sh
sh /vw/arcreator_install_override.sh

# 7. HMI 启动钩子：只插一次，幂等
if ! grep -q '/data/local/hud/start_hud.sh' "$HMIROOT" 2>/dev/null; then
  awk 'NR==1{print; print "/bin/sh /vw/arcreator_install_override.sh >/tmp/ar_override.log 2>&1 &"; print "/bin/sh /data/local/hud/start_hud.sh >/tmp/hud_start.log 2>&1 &"; next} {print}' "$HMIROOT" > "$HMIROOT.tmp_hud" && cat "$HMIROOT.tmp_hud" > "$HMIROOT"
  chmod 755 "$HMIROOT"
  rm -f "$HMIROOT.tmp_hud"
fi

# 8. 重启 AR 服务并验收注入
systemctl daemon-reload
systemctl reset-failed arcreator.service 2>/dev/null || true
systemctl restart arcreator.service

ok=0
i=0
while [ $i -lt 25 ]; do
  pid=$(systemctl show -p MainPID --value arcreator.service 2>/dev/null)
  if [ -n "$pid" ] && grep -Fq "libar_probe.so" "/proc/$pid/maps" 2>/dev/null; then
    "$HUD/start_hud.sh"
    ok=1
    break
  fi
  i=$((i + 1))
  sleep 1
done

if [ "$ok" = "1" ]; then
  sleep 1
  if pidof hud_daemon >/dev/null 2>&1; then
    echo "INJECT_OK daemon_pid=$(pidof hud_daemon | awk '{print $1}')"
    echo "已安装。歌词来自 CarPlay/CarLife 当前播放项；不需要手机推歌词。"
    exit 0
  fi
fi

# 失败自动回滚，避免车机停在异常状态
echo "INJECT_FAIL，自动恢复原厂启动..."
for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f "$UNIT" /vw/arcreator_override.conf
[ -f "$HMIROOT_BAK" ] && cat "$HMIROOT_BAK" > "$HMIROOT" && chmod 755 "$HMIROOT"
if [ -f "$BACKUP" ]; then cat "$BACKUP" > "$IMU"; chmod 644 "$IMU"; fi
systemctl daemon-reload
systemctl reset-failed arcreator.service 2>/dev/null || true
systemctl restart arcreator.service
echo "ROLLED_BACK 请保留 /tmp/ar_override.log 与 /data/local/hud/backup_$STAMP 排查"
exit 1