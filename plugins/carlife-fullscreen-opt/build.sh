#!/bin/sh
# ==========================================================
# build.sh —— 重建 carlife-fullscreen 0.1.3-opt（性能修正版）
#
# 基准：元宝（YuanBao-806）官方 0.1.2
# 改动：jasonchen520520（IDBOSS）—— 只改轮询节奏
#
# 为什么：0.1.2 把 monitorLoop 的巡检固定成 300ms，界面主线程
#         每秒 3.3 次全树反射遍历，实车就是开全屏就卡。
#         0.1.0 原本是 平时 1500ms / 等待稳定 300ms。
#
# 用法：
#   JDK8=/path/to/jdk8 sh build.sh
#   （需要 JDK8 的 javac 与 lib/tools.jar；车机是 Java 8，target 必须 8）
# ==========================================================
set -eu

JDK=${JDK8:-${JAVA_HOME:-}}
[ -n "$JDK" ] || { echo "请指定 JDK8：JDK8=/path/to/jdk8 sh build.sh"; exit 1; }
JAVAC="$JDK/bin/javac"
[ -x "$JAVAC" ] || { echo "找不到 $JAVAC"; exit 1; }
TOOLS="$JDK/lib/tools.jar"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

echo "[1/6] 取上游源码"
curl -sL --max-time 120 -o agl.tar.gz \
  "https://github.com/vw-id-headunit-lab/AGL-Apps-Public/archive/refs/heads/main.tar.gz"
tar xzf agl.tar.gz
UP=$(ls -d AGL-Apps-Public-*)

SRC="$UP/plugins/carlife-fullscreen/source"
mkdir -p src/carlife/plugin/fullscreen/v013 src/carlife/loader
echo "[2/6] 改包名与类名到 v013"
python3 - <<'PY'
import pathlib
a = pathlib.Path('UP/plugins/carlife-fullscreen/source/agent/carlife/plugin/fullscreen/CarLifeAgent12.java')
import glob
a = pathlib.Path(glob.glob('AGL-Apps-Public-*/plugins/carlife-fullscreen/source/agent/carlife/plugin/fullscreen/CarLifeAgent12.java')[0])
t = a.read_text(encoding='utf-8')
t = t.replace('package carlife.plugin.fullscreen.v012;', 'package carlife.plugin.fullscreen.v013;')
t = t.replace('CarLifeAgent12', 'CarLifeAgent13')
t = t.replace('private static long pendingSince;', 'private static volatile long pendingSince;')
old = '                });\n                Thread.sleep(300);'
new = ('                });\n'
       '                // v0.1.3-opt：平时 1500ms 巡检，仅在等待 CarLife 稳定窗口内降到 300ms\n'
       '                long pause = (pendingSince != 0 && !applied) ? 300L : 1500L;\n'
       '                Thread.sleep(pause);')
assert old in t, '未找到固定 sleep(300)'
t = t.replace(old, new, 1)
pathlib.Path('src/carlife/plugin/fullscreen/v013/CarLifeAgent13.java').write_text(t, encoding='utf-8')
import glob
loader = pathlib.Path(glob.glob('AGL-Apps-Public-*/plugins/carlife-fullscreen/source/loader/carlife/loader/AttachLoader.java')[0]).read_text(encoding='utf-8')
pathlib.Path('src/carlife/loader/AttachLoader.java').write_text(loader, encoding='utf-8')
print('源码就绪')
PY

echo "[3/6] 编译（target 8）"
mkdir -p classes
"$JAVAC" -source 8 -target 8 -encoding UTF-8 -g:none -cp "$TOOLS" -d classes \
  src/carlife/plugin/fullscreen/v013/CarLifeAgent13.java src/carlife/loader/AttachLoader.java

echo "[4/6] 打 jar（agent 带固件清单资源）"
mkdir -p out res/META-INF
printf 'Manifest-Version: 1.0\nAgent-Class: carlife.plugin.fullscreen.v013.CarLifeAgent13\nCan-Redefine-Classes: false\nCan-Retransform-Classes: false\n\n' > mf-agent
printf 'Manifest-Version: 1.0\nMain-Class: carlife.loader.AttachLoader\n\n' > mf-loader
"$JDK/bin/jar" cfm out/carlife-agent.jar mf-agent -C classes carlife/plugin/fullscreen/v013
curl -sL --max-time 60 -o orig-agent.jar \
  "https://github.com/vw-id-headunit-lab/AGL-Apps-Public/releases/download/carlife-fullscreen-v0.1.2/carlife-fullscreen-0.1.2.tar.gz"
tar xzf carlife-fullscreen-0.1.2.tar.gz
unzip -p payload/carlife-agent.jar META-INF/carlife-firmware.properties > res/META-INF/carlife-firmware.properties
test -s res/META-INF/carlife-firmware.properties || { echo "固件清单取不到"; exit 1; }
"$JDK/bin/jar" uf out/carlife-agent.jar -C res META-INF/carlife-firmware.properties
"$JDK/bin/jar" cfm out/attach-loader.jar mf-loader -C classes carlife/loader

echo "[5/6] 核对字节码：必须同时存在 300l 与 1500l"
"$JDK/bin/javap" -p -c -cp out/carlife-agent.jar carlife.plugin.fullscreen.v013.CarLifeAgent13 \
  | grep -q 'long 300l' || { echo "缺 300l"; exit 1; }
"$JDK/bin/javap" -p -c -cp out/carlife-agent.jar carlife.plugin.fullscreen.v013.CarLifeAgent13 \
  | grep -q 'long 1500l' || { echo "缺 1500l"; exit 1; }

echo "[6/6] 跑作者自带测试"
mkdir -p test
python3 - <<'PY'
import pathlib, glob
t = pathlib.Path(glob.glob('AGL-Apps-Public-*/plugins/carlife-fullscreen/tests/java/AgentHarness.java')[0]).read_text(encoding='utf-8')
t = t.replace('carlife.plugin.fullscreen.v012.CarLifeAgent12', 'carlife.plugin.fullscreen.v013.CarLifeAgent13').replace('CarLifeAgent12', 'CarLifeAgent13')
pathlib.Path('test/AgentHarness.java').write_text(t, encoding='utf-8')
PY
"$JAVAC" -encoding UTF-8 -cp out/carlife-agent.jar -d test test/AgentHarness.java
"$JDK/bin/java" -cp out/carlife-agent.jar:test AgentHarness

echo ""
echo "完成，产物："
ls -l out/
echo "payload/carlife-agent.jar = $(sha256sum out/carlife-agent.jar | cut -d' ' -f1)"
echo "payload/attach-loader.jar = $(sha256sum out/attach-loader.jar | cut -d' ' -f1)（应与官方 0.1.2 一致，本版不重编译 loader）"
