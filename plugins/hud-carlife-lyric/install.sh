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

# 0.1.2：蓝牙与 CarLife 共用统一看守 hud_watcher.sh v5.8（实车验证：开机、没连手机、断开都自动盖空帧清残留）
WATCHER=hud_watcher.sh
[ -s "$SRC/$WATCHER" ] || { echo "缺少看守脚本：hud_watcher.sh"; exit 1; }
if [ -s "$SRC/bt_hud_lyric.py" ]; then KIND="蓝牙歌词"; else KIND="CarLife歌词"; fi

for f in hud_daemon glyph36.gly libar_hud.so start_hud.sh stop_hud.sh cleanup_cache.sh ar_start_wait.sh hud_watcher.sh hud_rect_empty.bin hud_doctor.sh boot_hud.sh blank_welcome_1225x490.png patch_ar_creator.py; do
  [ -s "$SRC/$f" ] || { echo "缺少文件：$f"; exit 1; }
done
if [ "$KIND" = "蓝牙歌词" ]; then
  [ -s "$SRC/bt_hud_lyric.py" ] || { echo "缺少文件：bt_hud_lyric.py"; exit 1; }
fi

mkdir -p "$HUD" "$DAEMON_DIR" "$HUD/backup_$STAMP"
# 0.2.0：清掉 0.1.x 时代的独立抓屏组件（已并入 daemon）
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f /data/local/hud/light_capture /data/local/hud/start_light_capture.sh /data/local/hud/stop_light_capture.sh
rm -f /dev/shm/hud_light_cap* /dev/shm/hud_cap_*

# 1. 停旧服务并备份旧文件
if [ -x "$HUD/stop_hud.sh" ]; then
  "$HUD/stop_hud.sh" >/dev/null 2>&1 || true
fi
# 旧看守被 TERM 时可能还在 trap/子进程里，-9 收干净，避免新看守抢不到锁或旧看守不发 /on
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  cmd=$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null || true)
  case "$cmd" in *bt_watcher.sh*|*carlife_watcher.sh*|*hud_watcher.sh*|*bt_hud_lyric.py*) kill -9 "${p#/proc/}" 2>/dev/null || true ;; esac
done
for p in $(pidof light_capture 2>/dev/null); do kill -9 "$p" 2>/dev/null || true; done
sleep 2
for f in "$HUD/start_hud.sh" "$HUD/stop_hud.sh" "$HUD/cleanup_cache.sh" "$DAEMON_DIR/hud_daemon" "$DAEMON_DIR/glyph36.gly" "$HUD/bt_hud_lyric.py" "$HUD/hud_watcher.sh" "$HUD/hud_rect_empty.bin" "$HUD/bt_watcher.sh" "$HUD/carlife_watcher.sh"; do
  [ -f "$f" ] && cp -p "$f" "$HUD/backup_$STAMP/" 2>/dev/null || true
done

# 2. 安装 hud_daemon（0.4.0：纯歌词；蓝牙/CarLife 共用 HUD 歌词链，抓屏红绿灯关闭）
cat "$SRC/hud_daemon" > "$DAEMON_DIR/hud_daemon"
chmod 755 "$DAEMON_DIR/hud_daemon"
if [ -f "$DAEMON_DIR/hud_daemon" ]; then
  cat "$SRC/start_hud.sh" > "$HUD/start_hud.sh"
  cat "$SRC/stop_hud.sh" > "$HUD/stop_hud.sh"
  cat "$SRC/cleanup_cache.sh" > "$HUD/cleanup_cache.sh"
  cat "$SRC/hud_watcher.sh" > "$HUD/hud_watcher.sh"
  cat "$SRC/hud_rect_empty.bin" > "$HUD/hud_rect_empty.bin"
  cat "$SRC/glyph36.gly" > "$DAEMON_DIR/glyph36.gly"
  if [ -f "$SRC/bt_hud_lyric.py" ]; then cat "$SRC/bt_hud_lyric.py" > "$HUD/bt_hud_lyric.py"; fi
  cat "$SRC/hud_doctor.sh" > "$HUD/hud_doctor.sh"
  cat "$SRC/boot_hud.sh" > "$HUD/boot_hud.sh"
  cat "$SRC/blank_welcome_1225x490.png" > "$HUD/blank_welcome_1225x490.png"
  cat "$SRC/patch_ar_creator.py" > "$HUD/patch_ar_creator.py"
  rm -f "$HUD/bt_watcher.sh" "$HUD/carlife_watcher.sh"
  rm -rf "$HUD/__pycache__"
else
  echo "DAEMON_COPY_FAIL"; exit 1
fi
chmod 755 "$HUD/start_hud.sh" "$HUD/stop_hud.sh" "$HUD/cleanup_cache.sh" "$HUD/hud_watcher.sh" "$HUD/hud_doctor.sh" "$HUD/boot_hud.sh" "$HUD/patch_ar_creator.py" "$DAEMON_DIR/glyph36.gly"
[ -f "$HUD/bt_hud_lyric.py" ] && chmod 755 "$HUD/bt_hud_lyric.py" || true

# 3. 备份原厂 imu.txt（只备份一次）
if [ ! -f "$BACKUP" ]; then
  cp -p "$IMU" "$BACKUP"
  chmod 644 "$BACKUP"
fi
if [ ! -f "$HMIROOT_BAK" ]; then
  cp -p "$HMIROOT" "$HMIROOT_BAK"
fi

# 4. 安装注入库：先写 .new 再 mv 换掉整个文件（换 inode）
#    旧做法 cat 原地覆写会被 AR 进程 mmap 着，改字节可能 SIGBUS；mv 换 inode 老进程继续用老页，重启 AR 后加载新文件
if [ -f "$SO" ]; then
  rm -f "$SO.new"
  cp "$SRC/libar_hud.so" "$SO.new" || { echo "SO_COPY_FAIL"; exit 1; }
  chmod 755 "$SO.new"
  chown "$(stat -c '%u:%g' "$SO" 2>/dev/null || echo 0:0)" "$SO.new" 2>/dev/null || true
  [ "$(wc -c < "$SRC/libar_hud.so")" = "$(wc -c < "$SO.new")" ] || { echo "SO_COPY_FAIL"; exit 1; }
  mv -f "$SO.new" "$SO" || { echo "SO_COPY_FAIL"; exit 1; }
else
  cp "$SRC/libar_hud.so" "$SO"
fi
chmod 755 "$SO"
[ "$(wc -c < "$SRC/libar_hud.so")" = "$(wc -c < "$SO")" ] || { echo "SO_COPY_FAIL"; exit 1; }

# 4.5 安装/生成保留欢迎画面亮度的补丁本体（不上传厂商二进制，从本车原厂 4 字节打补丁）
PATCHED=$HUD/AR_Creator_realcar_keep_welcome_brightness
FACTORY=/lge/app_ro/ar_creator/AR_Creator
if [ -f "$SRC/AR_Creator_realcar_keep_welcome_brightness" ]; then
  cat "$SRC/AR_Creator_realcar_keep_welcome_brightness" > "$PATCHED"
  chmod 755 "$PATCHED"
elif [ ! -f "$PATCHED" ] || [ "$(md5sum "$PATCHED" 2>/dev/null | awk '{print $1}')" != "9855e70fcbc2a71a8e8864bfa9ac5803" ]; then
  python "$SRC/patch_ar_creator.py" "$FACTORY" "$PATCHED" || { echo "AR_PATCH_FAIL"; exit 1; }
fi
[ "$(md5sum "$PATCHED" 2>/dev/null | awk '{print $1}')" = "9855e70fcbc2a71a8e8864bfa9ac5803" ] || { echo "AR_PATCH_MD5_FAIL"; exit 1; }

# 5. 写 imu.txt 包装（用 cat 覆写保留 SMACK）
cat > "$IMU" <<'EOF'
#!/bin/sh
export LD_PRELOAD=/data/lge/ar_creator/imu/libar_probe.so
export HUD_MODE=overlay
export HUD_SLEEP_PUMP=1
cd /lge/app_ro/ar_creator || exit 1
export ARC_ICAS3_VARIANT_ID="$(cat /sys/devices/platform/common_gpio_default/variant_id)"
. ./config.env
exec /data/local/hud/AR_Creator_realcar_keep_welcome_brightness "$SET_MODE"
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

# 7.4b HMI 启动时也拉起 boot_hud（与 boot-root 双保险，幂等）
if [ -f "$HMIROOT" ] && ! grep -q '/data/local/hud/boot_hud.sh' "$HMIROOT" 2>/dev/null; then
  awk '{print; if ($0 ~ /\/data\/local\/hud\/start_hud\.sh/ && !done) { print "nohup /bin/sh /data/local/hud/boot_hud.sh >>/data/local/hud/boot_hud.log 2>&1 </dev/null &"; done=1 }}' "$HMIROOT" > "$HMIROOT.tmp_hud2" && cat "$HMIROOT.tmp_hud2" > "$HMIROOT"
  chmod 755 "$HMIROOT"
  rm -f "$HMIROOT.tmp_hud2"
fi

# 7.5 黑欢迎图 bind + 开机钩子（等 /data 就绪后重挂 + 启动看守）
WELCOME=/lge/app_ro/ar_creator/data/static_welcome/static_welcome_vw.png
if [ -f "$WELCOME" ] && ! grep -q "static_welcome_vw.png" /proc/mounts 2>/dev/null; then
  mount --bind "$HUD/blank_welcome_1225x490.png" "$WELCOME" 2>/dev/null || true
fi
BOOTROOT=/lge/app_rw/wlan/boot-root.sh
# 7.5a 清掉旧 CFS 禁用行的语法错误（`: disabled_cfs ( ... ) &` 会让 boot-root 在 HUD 钩子前报语法错误退出）
if [ -f "$BOOTROOT" ] && grep -q '^: disabled_cfs (' "$BOOTROOT" 2>/dev/null; then
  awk '{ if ($0 ~ /^: disabled_cfs \(/) print ": disabled_cfs"; else print }' "$BOOTROOT" > "$BOOTROOT.tmp_cfs" && cat "$BOOTROOT.tmp_cfs" > "$BOOTROOT"
  rm -f "$BOOTROOT.tmp_cfs"
fi
if [ -f "$BOOTROOT" ] && ! grep -q 'IDBOSS-HUD' "$BOOTROOT" 2>/dev/null; then
  [ -f "$HUD/boot-root.sh.bak_before_hud" ] || cp -p "$BOOTROOT" "$HUD/boot-root.sh.bak_before_hud"
  awk 'BEGIN{done=0} {if (!done && $0 ~ /^exit 0[[:space:]]*$/) {print "# >>> IDBOSS-HUD >>>"; print "nohup /bin/sh /data/local/hud/boot_hud.sh >>/data/local/hud/boot_hud.log 2>&1 </dev/null &"; print "# <<< IDBOSS-HUD <<<"; done=1} print}' "$BOOTROOT" > "$BOOTROOT.tmp_hud"
  if sh -n "$BOOTROOT.tmp_hud" 2>/dev/null; then cat "$BOOTROOT.tmp_hud" > "$BOOTROOT"; chmod 755 "$BOOTROOT"; fi
  rm -f "$BOOTROOT.tmp_hud"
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
    start_watcher(){
      w=$1
      [ -x "$HUD/$w" ] || return 0
      found=0
      for p in /proc/[0-9]*; do
        [ -r "$p/cmdline" ] || continue
        if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "$w"; then found=1; break; fi
      done
      if [ "$found" = "0" ]; then
        nohup /bin/sh "$HUD/$w" >>"$HUD/${w%.sh}.log" 2>&1 </dev/null &
      fi
      return 0
    }
    start_watcher hud_watcher.sh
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
    echo "已安装 IDBOSS HUD ${KIND}。红绿灯倒计时已关闭，只投 AR-HUD 歌词。"
    exit 0
  fi
fi

# 失败自动回滚，避免车机停在异常状态
echo "INJECT_FAIL，自动恢复原厂启动..."
for p in /proc/[0-9]*; do [ -r "$p/cmdline" ] || continue; cmd=$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null || true); case "$cmd" in *bt_watcher.sh*|*carlife_watcher.sh*|*hud_watcher.sh*|*bt_hud_lyric.py*) kill "${p#/proc/}" 2>/dev/null || true ;; esac; done
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null || true; done
for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f "$UNIT" /vw/arcreator_override.conf
# 同时撤掉本次加的开机 HUD 钩子，避免回滚后开机还拉起看守
if [ -f /lge/app_rw/wlan/boot-root.sh ] && grep -q 'IDBOSS-HUD' /lge/app_rw/wlan/boot-root.sh 2>/dev/null; then
  awk '/# >>> IDBOSS-HUD >>>/{skip=1} /# <<< IDBOSS-HUD <<</{skip=0;next} !skip{print}' /lge/app_rw/wlan/boot-root.sh > /lge/app_rw/wlan/boot-root.sh.tmp_hud
  sh -n /lge/app_rw/wlan/boot-root.sh.tmp_hud 2>/dev/null && cat /lge/app_rw/wlan/boot-root.sh.tmp_hud > /lge/app_rw/wlan/boot-root.sh
  rm -f /lge/app_rw/wlan/boot-root.sh.tmp_hud
fi
[ -f "$HMIROOT_BAK" ] && cat "$HMIROOT_BAK" > "$HMIROOT" && chmod 755 "$HMIROOT"
if [ -f "$BACKUP" ]; then cat "$BACKUP" > "$IMU"; chmod 644 "$IMU"; fi
systemctl daemon-reload
systemctl reset-failed arcreator.service 2>/dev/null || true
systemctl restart arcreator.service
echo "ROLLED_BACK 请保留 /tmp/ar_override.log 与 /data/local/hud/backup_$STAMP 排查"
exit 1