package carplay.plugin.snap;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.FileWriter;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.io.RandomAccessFile;
import java.io.Writer;
import java.lang.instrument.Instrumentation;
import java.lang.reflect.Array;
import java.lang.reflect.Method;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.channels.FileChannel;
import java.nio.channels.FileLock;
import java.util.ArrayDeque;
import java.util.IdentityHashMap;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.locks.ReentrantLock;

/**
 * Snapshot-based App-Connect layout agent, V4 = V3 + overlay watchdog.
 *
 * V4 OVERLAY. The climate / menu / assist / mode screens are drawn beside the
 * side bar (ScreenAreaOverlayContexts sits at 195..1560) and their close "X" is
 * the MainBar button inside ScreenAreaMainBar - the very bar full screen hides.
 * The HMI sets ScreenAreaStage to visible=0 while such an overlay covers the
 * projection, so V4 watches exactly that bit at 120 ms: hidden -> show the bar
 * (X appears with the overlay instead of ~30 s later), visible -> hide it again
 * and re-assert the widened rects in a short burst, so closing the overlay is
 * full screen again in ~0.2 s. While the stage is hidden the layout applies are
 * refused (mode=overlay), because re-widening on every watcher tick was what
 * kept hiding the bar in the first place.
 *
 * Snapshot-based App-Connect layout agent, V12 = V4 layout logic + resident daemon.
 *
 * V12 drops the hand-rolled pid lock entirely. V9..V11 wrote a pid file and
 * decided liveness from it; every variant of that heuristic failed in practice
 * (a reboot can hand the pid to an unrelated process, and /proc files report
 * size 0, so a length-based reader saw an empty file). The singleton is now an
 * OS file lock (FileLock) held for the life of the process: the kernel releases
 * it on process exit or reboot, so there is nothing to reclaim and no version
 * takeover to reason about. The file content is informational only.
 *
 * V9 removes the real cost of an apply. V8 measured ~300 ms per apply even warm:
 * every node lookup was a full tree BFS with get_name() reflection and every
 * property call copied getClass().getMethods(). V9 walks the tree once per apply
 * into a name index and caches resolved Method objects, which brings an apply to
 * single-digit milliseconds.
 *
 * V7..V9 exist because the JVM keeps the first class it loaded under a given name:/n * re-attaching an updated jar with the same class name silently runs the old
 * bytecode. Bump the class name on every agent change; a reboot also clears it.
 *
 * V4 had to be attached once per apply (~320 ms on this HMI: a whole JVM for the
 * attach loader). V7 is attached once and stays in the HMI JVM. It offers two
 * channels on the same resident thread set:
 *
 *   command file  $cmd    the watcher writes "gap 42"; the daemon polls it every
 *                         5 ms and answers in $status as "mode=full seq=42 ms=4".
 *                         This is the transport the car actually uses: a shell
 *                         write is a builtin redirect, no process, no socket, and
 *                         a bash 3.2 `read -t` on /dev/tcp is not dependable.
 *   socket        127.0.0.1:$port  same commands, answered inline. Diagnostic
 *                         only (nc during a drive test); it is best effort and
 *                         never blocks the mailbox if the port is taken.
 *
 * One daemon per HMI JVM is enforced by $lock, a pid file reclaimed when that
 * pid is gone, so an older build still holding the port cannot block the
 * mailbox after an update.
 *
 * Safety is unchanged: V8 only touches widget geometry through the same
 * snapshot/restore logic as V4, never patches classes, and every apply is
 * dispatched on the HMI event dispatcher thread. If the daemon is gone (HMI
 * restart) the watcher falls back to a normal attach, and that attach both
 * applies the layout once and respawns the daemon.
 *
 * Options (semicolon separated):
 *   action=gap|factory|daemon   layout to apply once (absent = daemon only)
 *   gaptop=N                    pixels left free at the top (default 2)
 *   status=/path/layout.status  last answer: "mode=... seq=N ms=K" then the log
 *   state=/path/factory.state   factory snapshot
 *   cmd=/path/layout.cmd        command mailbox polled by the daemon
 *   lock=/path/daemon.lock      pid file that makes the daemon a singleton
 *   port=N                      diagnostic socket port (default 47654)
 *   log=/path/daemon.log        daemon log
 */
public final class SnapLayoutAgentV14f {
    private static ClassLoader cl;
    private static Object ed;
    private static volatile Object DM;
    private static Instrumentation INST;

    private static final ReentrantLock APPLY_LOCK = new ReentrantLock();

    /** Bumped with every agent change: the JVM keeps the first class of a name. */
    private static final String MYVER = "v14f";

    /**
     * Method cache. getClass().getMethods() copies the whole array on every
     * call, and one apply needs a few hundred calls, which alone was most of the
     * ~300 ms. Keyed by class + name + arity; NO_SUCH marks a miss.
     */
    private static final java.util.concurrent.ConcurrentHashMap<String, Method> MCACHE =
        new java.util.concurrent.ConcurrentHashMap<String, Method>();

    /** One-pass name index of the widget tree, rebuilt at the start of an apply. */
    private static final java.util.Map<String, Object> IDX =
        new java.util.concurrent.ConcurrentHashMap<String, Object>();
    private static volatile boolean idxReady = false;

    private static final String[] PATHS = {
        "ScreenAreaStage",
        "ScreenAreaMainBar",
        "APPCONNECTDESKTOP_MAIN",
        "ScreenArea_AppConnectDesktopMain",
        "ScreenArea_AppConnectDesktopAnimatedBackground",
        "Canvas",
        "CARPLAY_MAIN",
        "CARPLAY_MAIN/Background",
        "CARPLAY_MAIN/Canvas",
        "Carplay_Blackscreen",
        "CARLIFE_MAIN",
        "Carlife_Blackscreen",
        "Canvas_Container",
        "CanvasMask"
    };

    private SnapLayoutAgentV14f() {}

    public static void agentmain(String args, Instrumentation inst) {
        INST = inst;
        Config cfg = new Config(args);
        boolean started = false;
        try {
            resolveCl(inst);
            if ("hubfix".equals(cfg.action)) {
                final StringBuilder l = new StringBuilder();
                onHmi(new Runnable() { public void run() { hubx(-1, l); } });
                write(cfg.status, "mode=factory hubfix=1\n" + l);
                return;
            }
            if ("hubx".equals(cfg.action)) {
                final StringBuilder l = new StringBuilder();
                final int hx = cfg.hubx;
                onHmi(new Runnable() { public void run() { hubx(hx, l); } });
                write(cfg.status, "mode=hubx\n" + l);
                return;
            }
            if ("refresh".equals(cfg.action) || "pulse".equals(cfg.action)) {
                // One-shot repair attempts, field diagnosis only. Refresh only
                // republishes/repaints; pulse also nudges the stage size so the
                // HMI has to lay the current page out again.
                final StringBuilder l = new StringBuilder();
                final boolean doPulse = "pulse".equals(cfg.action);
                onHmi(new Runnable() {
                    public void run() {
                        if (doPulse) pulse(l); else refresh(l);
                    }
                });
                write(cfg.status, "mode=" + cfg.action + "\n" + l);
                return;
            }
            if (claimLock(cfg)) {
                startMailbox(cfg);
                startSocket(cfg);
                started = true;
            } else {
                cfg.log("daemon=already_running pid=" + pid());
            }
        } catch (Throwable t) {
            cfg.log("daemon_error=" + t);
        }
        if ("full".equals(cfg.action) || "gap".equals(cfg.action) || "factory".equals(cfg.action)) {
            // One-shot path: same behaviour as V4, and the daemon (if this
            // attach just created it) is already up for the next apply.
            // V22 test path: "full" is allowed as a one-shot so CarLife can be
            // measured without installing a supervisor.
            String log = applySync(cfg.action, cfg.state, cfg.gap, cfg.surface);
            write(cfg.status, log);
        } else {
            write(cfg.status, "mode=daemon daemon=" + (started ? "started" : "already")
                + " port=" + cfg.port + "\n");
        }
    }

    /* ------------------------------------------------------------- config */

    private static final class Config {
        String action;
        String surface = "";
        String status = "/vw/carplay-fs/layout11.status";
        String state = "/vw/carplay-fs/factory.state";
        String cmd = "/vw/carplay-fs/layout11.cmd";
        String lock = "/vw/carplay-fs/daemon11.lock";
        String logPath = "/vw/carplay-fs/daemon11.log";
        int gap = 2;
        int port = 47663;
        int hubx = -1;

        Config(String args) {
            if (args == null) return;
            for (String kv : args.split(";")) {
                int i = kv.indexOf('=');
                if (i <= 0) continue;
                String k = kv.substring(0, i).trim();
                String v = kv.substring(i + 1).trim();
                if ("action".equals(k)) action = v;
                else if ("surface".equals(k)) surface = v;
                else if ("status".equals(k)) status = v;
                else if ("state".equals(k)) state = v;
                else if ("cmd".equals(k)) cmd = v;
                else if ("lock".equals(k)) lock = v;
                else if ("log".equals(k)) logPath = v;
                else if ("port".equals(k)) { try { port = Integer.parseInt(v); } catch (Throwable t) {} }
                else if ("gaptop".equals(k)) { try { gap = Integer.parseInt(v); } catch (Throwable t) {} }
                else if ("hubx".equals(k)) { try { hubx = Integer.parseInt(v); } catch (Throwable t) {} }
            }
        }

        void log(String line) {
            appendFile(logPath, stamp() + " " + line + "\n");
        }
    }

    /* ------------------------------------------------------------- daemon */

    /**
     * Singleton per HMI JVM. The lock file holds the owner pid: on Linux a pid
     * whose /proc entry is gone is stale (the HMI restarted) and is reclaimed.
     * The socket port is NOT the guard any more, so an older build already
     * holding the port cannot block the mailbox.
     */
    /**
     * Singleton for the resident daemon: hold an exclusive OS lock on $lock for
     * as long as this JVM lives. The kernel drops it on exit or reboot, so a
     * stale file never blocks the next boot, and two classloaders of this agent
     * in one JVM collide here (OverlappingFileLockException).
     */
    private static FileChannel lockChan;
    private static FileLock lockFile;

    private static synchronized boolean claimLock(Config cfg) {
        try {
            lockChan = new RandomAccessFile(new File(cfg.lock), "rw").getChannel();
            lockFile = lockChan.tryLock();
            if (lockFile == null) {
                try { lockChan.close(); } catch (Throwable t) {}
                lockChan = null;
                return false;
            }
        } catch (java.nio.channels.OverlappingFileLockException e) {
            return false;
        } catch (Throwable t) {
            try { if (lockChan != null) lockChan.close(); } catch (Throwable t2) {}
            lockChan = null;
            cfg.log("daemon=lock_error " + t);
            return false;
        }
        try {
            lockChan.truncate(0);
            lockChan.write(java.nio.ByteBuffer.wrap((MYVER + " " + pid() + "\n").getBytes("UTF-8")));
            lockChan.force(false);
        } catch (Throwable t) {}
        return true;
    }

    private static synchronized void startSocket(final Config cfg) {
        ServerSocket srv;
        try {
            srv = new ServerSocket();
            srv.setReuseAddress(true);
            srv.bind(new InetSocketAddress(InetAddress.getByName("127.0.0.1"), cfg.port), 8);
        } catch (Throwable t) {
            // Diagnostic channel only; the mailbox is the transport.
            cfg.log("socket=port_busy " + t);
            return;
        }
        final ServerSocket server = srv;
        Thread t = new Thread(new Runnable() {
            public void run() {
                cfg.log("socket=listen port=" + cfg.port + " pid=" + pid());
                while (true) {
                    try {
                        final Socket s = server.accept();
                        Thread w = new Thread(new Runnable() {
                            public void run() { serve(s, cfg); }
                        });
                        w.setName("cpfs-conn");
                        w.setPriority(Thread.NORM_PRIORITY - 1);
                        w.setDaemon(true);
                        w.start();
                    } catch (Throwable e) {
                        cfg.log("accept_err=" + e);
                        try { Thread.sleep(200); } catch (InterruptedException ie) { return; }
                    }
                }
            }
        });
        t.setName("cpfs-daemon");
        t.setPriority(Thread.NORM_PRIORITY - 1);
        t.setDaemon(true);
        t.start();
    }

    /**
     * Command mailbox. The watcher writes "$action $seq" into $cmd with a shell
     * builtin redirect (no fork, no socket), so the whole transport is one file
     * write here plus one status write back. 5 ms poll was measured at ~0.03 %
     * of one core on the car; the answer itself is 3-5 ms.
     */
    private static void startMailbox(final Config cfg) {
        Thread t = new Thread(new Runnable() {
            public void run() {
                String last = readSmall(cfg.cmd);
                while (true) {
                    try {
                        // No ownership re-check: the OS lock is held for the
                        // life of this process, so this poller stays valid.
                        String cur = readSmall(cfg.cmd);
                        if (cur != null && cur.length() > 0 && !cur.equals(last)) {
                            last = cur;
                            String[] p = cur.trim().split("\\s+");
                            execute(p.length > 0 ? p[0] : "", p.length > 1 ? p[1] : "-",
                                    p.length > 2 ? p[2] : "", cfg);
                        }
                        Thread.sleep(5);
                    } catch (InterruptedException ie) {
                        return;
                    } catch (Throwable e) {
                        try { Thread.sleep(100); } catch (InterruptedException ie) { return; }
                    }
                }
            }
        });
        t.setName("cpfs-cmd");
        t.setPriority(Thread.NORM_PRIORITY - 1);
        t.setDaemon(true);
        t.start();
        startHealer(cfg);
        startOverlayWatch(cfg);
    }

    /* ------------------------------------------------------------ self-heal */

    /**
     * V2.0: CarLife re-lays the App-Connect desktop whenever the phone changes
     * its video resolution (or when the page is rebuilt): the HMI sets
     * ScreenArea_AppConnectDesktopMain back to stage-195 = 1365 and the
     * 1560-wide CarLife canvas is then clipped on its right 195 px - the
     * picture looks "cut on the right" again. A single apply cannot survive
     * that, so this watchdog re-asserts the widened rects.
     *
     * Deliberately CarLife-only: it returns immediately when CARPLAY_MAIN
     * exists or CARLIFE_MAIN is not on screen, so the proven CarPlay path is
     * never touched. The check itself is four getters (no fork, no mailbox),
     * which is why it can run at 400 ms instead of the watcher's 56 s.
     */
    private static volatile String hState;
    private static volatile int hGap = 2;
    private static volatile int hFails;
    /** Last time CarLife was seen on screen; hedges a rebuild against exit. */
    private static volatile long hSeen;
    private static volatile long hLogAt;

    /* ------------------------------------------------- V4 overlay watchdog */

    /** True while the widened layout is the one on screen (full/factory set it). */
    private static volatile boolean projFull;
    /** Ticks the stage has been hidden = an overlay is up (0 = projection). */
    private static volatile int ovTicks;
    /** Repair burst left after an overlay closed (the HMI rebuilds at 1365). */
    private static volatile int ovHeal;
    private static volatile long ovAt;
    private static final String OV_LOG = "/vw/carplay-fs/overlay.log";
    private static final String OV_OFF = "/vw/carplay-fs/ovbar-v14.off";

    private static void startHealer(final Config cfg) {
        hState = cfg.state;
        hGap = cfg.gap;
        final String logPath = cfg.logPath;
        Thread t = new Thread(new Runnable() {
            public void run() {
                while (true) {
                    try {
                        Thread.sleep(hFails > 6 ? 1500 : 400);
                    } catch (Throwable x) {
                        return;
                    }
                    try {
                        healOnce(logPath);
                    } catch (Throwable x) {
                        // A watchdog that dies is worse than one that skips.
                    }
                }
            }
        });
        t.setName("cpfs-heal");
        t.setPriority(Thread.MIN_PRIORITY);
        t.setDaemon(true);
        t.start();
    }

    private static void healOnce(String logPath) {
        // 未投屏（空闲）直接返回，不扫全树：退出后点别的界面卡 2-3 秒的直接原因。
        if (!projFull) { hFails = 0; return; }
        indexAll();
        Object lf = node("CARLIFE_MAIN");
        boolean cl = lf != null && Boolean.TRUE.equals(call(lf, "is_visible"));
        if (cl) hSeen = System.currentTimeMillis();
        if (!cl || node("CARPLAY_MAIN") != null) { hFails = 0; return; }
        // CarLife draws either the video or a "no signal" placeholder; only
        // the first one is worth widening.
        Object nv = node("NoVideo_Container");
        if (nv != null && Boolean.TRUE.equals(call(nv, "is_visible"))) { hFails = 0; return; }

        Object st = node("ScreenAreaStage");
        Object pa = node("ScreenArea_AppConnectDesktopMain");
        Object cv = node("Canvas");
        Object sb = node("ScreenAreaMainBar");
        // 本车 HMI 把 stage 稳定在 1558（不是 1560），按实测宽度自适应、留 ±4px 容差，
        // 不再写死 1560 硬比；父容器 pa 被 HMI 固定回 140/1225，只记日志不参与判定，
        // 否则永远判「没修好」、每 0.4s 整屏重排。
        int sw = st == null ? 1560 : num(call(st, "get_width"));
        int w = (sw >= 1500) ? sw : 1560;
        int ph = 700 - hGap;
        boolean ok = (st == null || Math.abs(num(call(st, "get_width")) - w) <= 4)
            && Math.abs(num(call(lf, "get_width")) - w) <= 4
            && (cv == null || Math.abs(num(call(cv, "get_width")) - w) <= 4)
            && (sb == null || !Boolean.TRUE.equals(call(sb, "is_visible")));
        if (ok) { hFails = 0; return; }

        hFails++;
        long now = System.currentTimeMillis();
        if (hFails <= 3 || hFails % 10 == 0 || now - hLogAt > 10000) {
            hLogAt = now;
            appendFile(logPath, stamp() + " selfheal=" + hFails + " stage="
                + (st == null ? -1 : num(call(st, "get_width"))) + " parent="
                + (pa == null ? -1 : num(call(pa, "get_width"))) + " carlife="
                + num(call(lf, "get_width")) + " canvas="
                + (cv == null ? -1 : num(call(cv, "get_width"))) + " side="
                + (sb != null && Boolean.TRUE.equals(call(sb, "is_visible")) ? 1 : 0) + "\n");
        }
        final StringBuilder l = new StringBuilder();
        onHmi(new Runnable() {
            public void run() {
                try { full(l, hState, hGap, "appconnect"); } catch (Throwable x) {}
            }
        });
    }

    /* ------------------------------------------------- overlay watchdog (V4) */

    /**
     * See the class comment: stage hidden = overlay up. Showing the bar costs
     * nothing while the projection is covered, and it is the only thing the
     * overlay needs from us - its own content lives in another screen area.
     */
    private static void startOverlayWatch(final Config cfg) {
        Thread t = new Thread(new Runnable() {
            public void run() {
                while (true) {
                    try { Thread.sleep(120); } catch (Throwable x) { return; }
                    try { ovTick(cfg); } catch (Throwable x) { /* a dead watchdog is worse */ }
                }
            }
        });
        t.setName("cpfs-overlay");
        t.setPriority(Thread.MIN_PRIORITY);
        t.setDaemon(true);
        t.start();
    }

    private static void ovTick(Config cfg) {
        if (!projFull) { ovTicks = 0; return; }
        Object st = findUnder(ovRoot(), "ScreenAreaStage");
        Object sb = ovBar();
        if (st == null || sb == null) return;
        boolean stageVis = Boolean.TRUE.equals(call(st, "is_visible"));
        boolean barVis = Boolean.TRUE.equals(call(sb, "is_visible"));
        // v14f: the ghost clock/temperature in the CarLife top-left comes from
        // the OEM left MainBar subtree; HMI does not cascade visibility to its
        // children and its clock timer re-shows those text layers. Re-hide the
        // recorded nodes every 120 ms on the HMI thread (+ repaint), and do a
        // full statusline/MainBar rescan once a second. This block used to sit
        // after the ovbar-v14.off early-return, so with that file present the
        // ghost was never re-hidden after the first frame.
        if (stageVis) {
            long now = System.currentTimeMillis();
            boolean needFull = now - lastGhostAt >= 1000;
            if (needFull) lastGhostAt = now;
            final boolean doFull = needFull;
            final StringBuilder l = new StringBuilder();
            onHmi(new Runnable() {
                public void run() {
                    boolean hid = rehideGhostsLight();
                    if (doFull) hid |= ghost(false, l);
                    if (hid) refresh(l);
                }
            });
            if (l.length() > 0) appendFile(cfg.logPath, stamp() + " " + oneLine(l) + "\n");
        }
        if (new File(OV_OFF).exists()) { ovTicks = 0; return; }

        if (!stageVis) {
            if (!barVis) {
                final StringBuilder l = new StringBuilder();
                onHmi(new Runnable() {
                    public void run() {
                        Object b = ovBar();
                        if (b == null) return;
                        if (!Boolean.TRUE.equals(call(b, "is_visible")))
                            call(b, "set_visible", Boolean.TRUE);
                        bringToFront(b, l);
                    }
                });
                ovTicks++;
                ovLog("ov=on n=" + ovTicks + " " + oneLine(l));
            } else {
                ovTicks++;
            }
            return;
        }

        // Stage visible again: the overlay closed (or it never was one).
        if (ovTicks > 0) {
            ovLog("ov=off n=" + ovTicks);
            ovTicks = 0;
            ovHeal = 6;   // the HMI rebuilds the container at 1365 - repair in a burst
        }
        if (barVis) {
            final StringBuilder l = new StringBuilder();
            onHmi(new Runnable() {
                public void run() {
                    Object b = ovBar();
                    if (b != null && Boolean.TRUE.equals(call(b, "is_visible")))
                        call(b, "set_visible", Boolean.FALSE);
                }
            });
            ovLog("bar=0 " + oneLine(l));
        }
        if (ovHeal > 0) {
            ovHeal--;
            StringBuilder l = new StringBuilder(applySync("gap", cfg.state, cfg.gap, "appconnect"));
            ovLog("heal=" + (6 - ovHeal) + " " + oneLine(l));
        }
    }

    /** Desktop root, resolved once: it lives as long as the HMI process. */
    private static volatile Object ovRootCached;

    private static Object ovRoot() {
        Object r = ovRootCached;
        if (r != null) return r;
        r = screen();
        if (r != null) ovRootCached = r;
        return r;
    }

    private static Object ovBar() {
        Object r = ovRoot();
        return r == null ? null : findUnder(r, "ScreenAreaMainBar");
    }

    private static String oneLine(StringBuilder l) {
        return l == null ? "" : l.toString().trim().replace('\n', ' ');
    }

    private static void ovLog(String s) {
        ovAt = System.currentTimeMillis();
        appendFile(OV_LOG, stamp() + " " + s + "\n");
    }

    /** /proc files report size 0, so they must be read as a stream. */
    private static String readProc(String path) {
        try {
            java.io.FileInputStream in = new java.io.FileInputStream(path);
            try {
                byte[] b = new byte[512];
                int n = in.read(b);
                return n <= 0 ? "" : new String(b, 0, n, "UTF-8");
            } finally {
                in.close();
            }
        } catch (Throwable t) {
            return null;
        }
    }

    private static String readSmall(String path) {
        try {
            File f = new File(path);
            if (!f.isFile()) return null;
            long len = f.length();
            if (len <= 0 || len > 256) return len <= 0 ? "" : null;
            byte[] b = new byte[(int) len];
            java.io.FileInputStream in = new java.io.FileInputStream(f);
            try {
                int n = in.read(b);
                return n <= 0 ? "" : new String(b, 0, n, "UTF-8");
            } finally {
                in.close();
            }
        } catch (Throwable t) {
            return null;
        }
    }

    private static void serve(Socket s, Config cfg) {
        BufferedReader in = null;
        Writer out = null;
        try {
            s.setSoTimeout(180000);
            s.setTcpNoDelay(true);
            in = new BufferedReader(new InputStreamReader(s.getInputStream(), "UTF-8"));
            out = new OutputStreamWriter(s.getOutputStream(), "UTF-8");
            String line;
            while ((line = in.readLine()) != null) {
                line = line.trim();
                if (line.length() == 0) continue;
                String seq = kv(line, "seq");
                String action = action(line);
                String sf = kv(line, "surface");
                out.write(execute(action, seq, "-".equals(sf) ? "" : sf, cfg) + "\n");
                out.flush();
            }
        } catch (Throwable e) {
            // client vanished / idle timeout: drop the connection silently
        } finally {
            try { if (out != null) out.flush(); } catch (Throwable t) {}
            try { if (in != null) in.close(); } catch (Throwable t) {}
            try { s.close(); } catch (Throwable t) {}
        }
    }

    /** One command, whatever channel it came in on. */
    private static String execute(String action, String seq, String surface, Config cfg) {
        long t0 = System.nanoTime();
        String body;
        String log = "";
        if ("ping".equals(action)) {
            body = "mode=ping";
        } else if ("dump".equals(action)) {
            body = dumpGeom();
        } else if ("refresh".equals(action)) {
            final StringBuilder l = new StringBuilder();
            onHmi(new Runnable() { public void run() { refresh(l); } });
            body = l.toString().trim().replace('\n', ' ');
        } else if ("hubfix".equals(action)) {
            final StringBuilder l = new StringBuilder();
            onHmi(new Runnable() { public void run() { hubx(-1, l); } });
            body = "mode=factory hubfix=1";
        } else if ("hubx".equals(action)) {
            final StringBuilder l = new StringBuilder();
            onHmi(new Runnable() { public void run() { hubx(-1, l); } });
            body = l.toString().trim().replace('\n', ' ');
        } else if ("pulse".equals(action)) {
            final StringBuilder l = new StringBuilder();
            onHmi(new Runnable() { public void run() { pulse(l); } });
            body = l.toString().trim().replace('\n', ' ');
        } else if ("probe".equals(action)) {
            // Cheap view-tree truth for the watcher's grace windows: is the
            // projection view really gone, or is only the surface dropping
            // while the HMI re-composites? Timers cannot tell those apart.
            indexAll();
            Object pcp = node("CARPLAY_MAIN");
            Object pcl = node("CARLIFE_MAIN");
            boolean hub = hubShown();
            boolean clvis = pcl != null && Boolean.TRUE.equals(call(pcl, "is_visible"));
            Object pcv = node("Canvas");
            Object pst = node("ScreenAreaStage");
            Object psb = node("ScreenAreaMainBar");
            int hn = 0, hv = 0;
            String[] hubs = {"SMARTPHONEINTEGRATION_MYTAB_MAIN", "SMARTPHONEINTEGRATION_MYTAB_INIT",
                "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_MAIN",
                "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_INIT"};
            for (String hnm : hubs) {
                Object ho = node(hnm);
                if (ho != null) { hn++; if (Boolean.TRUE.equals(call(ho, "is_visible"))) hv++; }
            }
            Object ptab = node("Container_AppConnectDesktopTabbar");
            int tabx = ptab == null ? 9999 : num(call(ptab, "get_x"));
            String tail = " hn=" + hn + " hv=" + hv + " tabx=" + tabx + " stage="
                + (pst != null && Boolean.TRUE.equals(call(pst, "is_visible")) ? 1 : 0)
                + " bar="
                + (psb != null && Boolean.TRUE.equals(call(psb, "is_visible")) ? 1 : 0)
                + " ov="
                + (ovTicks > 0 ? 1 : 0);
            if (hub) {
                // v12: entering CarLife: the CarLife view is already visible,
                // the canvas is sized and the tabbar has slid away (-185), but
                // the hub nodes are still in the tree for ~0.34 s. Report
                // ready so the watcher asks for full right now instead of
                // waiting for the hub to dismantle (which caused the resize
                // flicker). full() has the same gate, so a real hub is safe.
                boolean rdy = !projFull && clvis && pcv != null
                    && Boolean.TRUE.equals(call(pcv, "is_visible"))
                    && num(call(pcv, "get_width")) > 0;
                if (rdy) {
                    body = "mode=transition hub=1 ready=1 carplay=0 carlife=1" + tail;
                } else {
                    body = "mode=notready reason=hub carplay=0 ready=0 carlife=" + (clvis ? 1 : 0) + tail;
                }
            } else if (pcp == null && !clvis) {
                // A resolution change makes CarLife tear its view down and
                // rebuild it a few hundred ms later. Reporting "gone" at once
                // would restore the factory layout and flash the sidebar, so
                // stay in "building" while CarLife was seen very recently.
                if (System.currentTimeMillis() - hSeen < 800) {
                    body = "mode=building carplay=1 ready=0 carlife_rebuild=1" + tail;
                } else {
                    body = "mode=gone carplay=0 carlife=" + (pcl == null ? 0 : 1) + tail;
                }
            } else if (pcv == null || num(call(pcv, "get_width")) <= 0) {
                body = "mode=building carplay=1 ready=0" + tail;
            } else {
                // Keep the carplay= token: it is what the watcher's fast enter
                // and leave paths match on, and CarLife is the same surface.
                body = "mode=full carplay=1 ready=1 carlife=" + (clvis ? 1 : 0) + tail;
            }
        } else if ("tree".equals(action)) {
            body = dumpTree(cfg);
        } else if ("vis".equals(action)) {
            // V2.3 diagnostic: visibility + size of the App-Connect views so
            // the watcher/operator can tell the hub page from real projection.
            indexAll();
            StringBuilder vb = new StringBuilder("vis=");
            String[] vnames = {"SMARTPHONEINTEGRATION_MYTAB_MAIN", "SMARTPHONEINTEGRATION_MYTAB_INIT",
                "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_MAIN",
                "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_INIT",
                "CARLIFE_MAIN", "CARPLAY_MAIN", "Canvas", "Canvas_Container", "CanvasMask",
                "ScreenAreaStage", "ScreenAreaMainBar", "Carlife_Blackscreen",
                "Carplay_Blackscreen", "NoVideo_Container"};
            for (String vn : vnames) {
                Object vo = node(vn);
                vb.append(' ').append(vn).append('=');
                if (vo == null) vb.append("null");
                else vb.append(Boolean.TRUE.equals(call(vo, "is_visible")) ? "1" : "0")
                       .append(':').append(num(call(vo, "get_width"))).append('x')
                       .append(num(call(vo, "get_height")));
            }
            body = vb.toString();
        } else if ("baron".equals(action) || "baroff".equals(action)) {
            // Visibility only: the side bar carries the close "X" of the
            // climate / menu / assist / mode screens.  Touching nothing else
            // keeps the projection at 1560 so the HMI never rebuilds CarPlay.
            final boolean on = "baron".equals(action);
            final StringBuilder l = new StringBuilder();
            onHmi(new Runnable() {
                public void run() {
                    try {
                        Object sb = node("ScreenAreaMainBar");
                        if (sb == null) { l.append("bar=missing"); return; }
                        boolean cur = Boolean.TRUE.equals(call(sb, "is_visible"));
                        if (cur != on) {
                            call(sb, "set_visible", on ? Boolean.TRUE : Boolean.FALSE);
                        }
                        if (on) bringToFront(sb, l);
                        l.append("bar=").append(on ? 1 : 0);
                    } catch (Throwable t) {
                        l.append("bar_error=").append(t.getClass().getSimpleName());
                    }
                }
            });
            body = "mode=bar " + l.toString().trim();
        } else if ("gap".equals(action) || "factory".equals(action)) {
            log = applySync(action, cfg.state, cfg.gap, surface);
            body = modeLine(log);
        } else {
            body = "mode=badcmd";
        }
        long ms = (System.nanoTime() - t0) / 1000000L;
        String head = body + " seq=" + seq + " ms=" + ms;
        // Only real applies publish to the mailbox answer; ping/dump must not
        // overwrite the answer the watcher is waiting for.
        if (!"ping".equals(action) && !"dump".equals(action)) {
            write(cfg.status, head + "\n" + log);
        }
        return head;
    }

    /** "CPFS1 gap seq=3" -> "gap" */
    private static String action(String line) {
        String[] p = line.split("\\s+");
        return p.length >= 2 ? p[1] : "";
    }

    private static String kv(String line, String key) {
        for (String p : line.split("\\s+")) {
            int i = p.indexOf('=');
            if (i > 0 && key.equals(p.substring(0, i))) return p.substring(i + 1);
        }
        return "-";
    }

    private static String modeLine(String log) {
        for (String l : log.split("\n")) {
            if (l.startsWith("mode=")) return l.trim();
        }
        for (String l : log.split("\n")) {
            if (l.startsWith("error=") || l.startsWith("agent_error=") || l.startsWith("fatal="))
                return l.trim();
        }
        return "mode=unknown";
    }

    /* -------------------------------------------------------------- apply */

    private static String applySync(final String action, final String state, final int gap,
                                    final String surface) {
        final StringBuilder log = new StringBuilder();
        log.append("action=").append(action).append(" gaptop=").append(gap).append('\n');
        APPLY_LOCK.lock();
        try {
            try { resolveEd(); } catch (Throwable t) { log.append("resolve_err=").append(t).append('\n'); }
            if (ed == null) {
                log.append("mode=nodispatcher\n");
                return log.toString();
            }
            final CountDownLatch l = new CountDownLatch(1);
            Runnable r = new Runnable() {
                public void run() {
                    try {
                        indexAll();
                        if ("factory".equals(action)) factory(log, state);
                        else full(log, state, gap, surface);
                    } catch (Throwable t) {
                        log.append("error=").append(t).append('\n');
                    } finally {
                        l.countDown();
                    }
                }
            };
            Method m = ed.getClass().getMethod("invoke", Runnable.class);
            m.setAccessible(true);
            m.invoke(ed, r);
            if (!l.await(3, TimeUnit.SECONDS)) log.append("mode=timeout\n");
        } catch (Throwable t) {
            log.append("dispatch_err=").append(t).append('\n');
        } finally {
            APPLY_LOCK.unlock();
        }
        return log.toString();
    }

    /* ---------------------------------------------------------------- gap */

    private static boolean hubShown() {
        try {
            return node("SMARTPHONEINTEGRATION_MYTAB_MAIN") != null
                || node("SMARTPHONEINTEGRATION_MYTAB_INIT") != null
                || node("ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_MAIN") != null
                || node("ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_INIT") != null;
        } catch (Throwable t) { return false; }
    }

    private static final java.util.Set<Object> GHOSTS =
        java.util.Collections.newSetFromMap(new IdentityHashMap<Object, Boolean>());
    private static volatile long lastGhostAt;

    /**
     * v13: earlier builds hid only ScreenAreaStatusline/ContainerClock/
     * ContainerTemperature by name. The HMI does not cascade visibility to
     * children (Statusline View, Background, ControlBarNaviDataPhone and the
     * clock text kept rendering), and the clock timer re-shows its text on
     * rebuild. Hide EVERY visible node in the whole statusline subtree, plus
     * any stray Time/Temperature nodes, and repeat this periodically while
     * full. On factory restore all nodes we actually hid back to visible.
     */
    private static synchronized boolean ghost(boolean show, StringBuilder log) {
        if (show) {
            int n = 0;
            for (Object o : GHOSTS) {
                if (o != null && !Boolean.TRUE.equals(call(o, "is_visible"))) {
                    call(o, "set_visible", Boolean.TRUE); n++;
                }
            }
            GHOSTS.clear();
            if (log != null && n > 0) log.append("ghost=shown ").append(n).append('\n');
            return false;
        }
        Object root = screen();
        if (root == null) return false;
        ArrayDeque<Object[]> q = new ArrayDeque<Object[]>();
        IdentityHashMap<Object, Boolean> seen = new IdentityHashMap<Object, Boolean>();
        q.add(new Object[]{root, Boolean.FALSE});
        int guard = 0, n = 0;
        while (!q.isEmpty() && guard++ < 20000) {
            Object[] it = q.poll();
            Object nd = it[0];
            if (nd == null || seen.put(nd, Boolean.TRUE) != null) continue;
            boolean under = Boolean.TRUE.equals(it[1]);
            String nm = str(call(nd, "get_name"));
            // v14: the ghost clock/temperature in the CarLife top-left comes
            // from the left MainBar (sidebar) children: hiding ScreenAreaMainBar
            // itself does not hide its TextArea/CLIMATE2STAMP/HomeButton text
            // layers (they stay V in the tree and keep drawing). Hide the whole
            // MainBar subtree too; factory restores every node we hid.
            if ("ScreenAreaStatusline".equals(nm) || "ScreenAreaMainBar".equals(nm)
                    || "StatusIcons".equals(nm)
                    || "ContainerClock".equals(nm) || "ContainerTemperature".equals(nm)
                    || "ContainerTime".equals(nm) || "Time".equals(nm)
                    || "Temperature".equals(nm) || "TextTime".equals(nm)) {
                under = true;
            }
            if (under && Boolean.TRUE.equals(call(nd, "is_visible"))) {
                call(nd, "set_visible", Boolean.FALSE);
                GHOSTS.add(nd);
                n++;
            }
            Object kids = call(nd, "getChildren");
            if (kids != null && kids.getClass().isArray()) {
                int len = Array.getLength(kids);
                for (int i = 0; i < len; i++)
                    q.add(new Object[]{Array.get(kids, i), Boolean.valueOf(under)});
            }
        }
        if (log != null && n > 0) log.append("ghost=hidden ").append(n).append('\n');
        return n > 0;
    }

    /** v14f: cheap re-hide of clock/temp nodes we already hid once. */
    private static synchronized boolean rehideGhostsLight() {
        int n = 0;
        for (Object o : GHOSTS) {
            try {
                if (o != null && Boolean.TRUE.equals(call(o, "is_visible"))) {
                    call(o, "set_visible", Boolean.FALSE);
                    n++;
                }
            } catch (Throwable t) { }
        }
        return n > 0;
    }

    private static String lastTrace;
    private static final String TRACE = "/data/idboss/plugins/carplay-carlife-fullscreen-v6/trace.log";
    private static synchronized void traceFull(String s) {
        if (s.equals(lastTrace)) return;
        lastTrace = s;
        try {
            java.io.FileOutputStream f = new java.io.FileOutputStream(TRACE, true);
            f.write((System.currentTimeMillis() + " " + s + "\n").getBytes("UTF-8"));
            f.close();
        } catch (Throwable t) { }
    }

    private static void full(StringBuilder log, String state, int gap, String surface)
            throws Exception {
        Object tc = node("Canvas");
        Object tl = node("CARLIFE_MAIN");
        Object ts0 = node("ScreenAreaStage");
        traceFull("enter hub=" + hubShown() + " proj=" + projFull
            + " cl=" + (tl != null) + " clv=" + (tl != null && Boolean.TRUE.equals(call(tl, "is_visible")))
            + " cv=" + (tc != null) + " cvv=" + (tc != null && Boolean.TRUE.equals(call(tc, "is_visible")))
            + " cvw=" + (tc == null ? -1 : num(call(tc, "get_width")))
            + " stv=" + (ts0 != null && Boolean.TRUE.equals(call(ts0, "is_visible")))
            + " sf=" + surface);
        if (hubShown()) {
            // v10: hub 页面销毁前约 0.34s CarLife 视图已经显示并且侧栏滑出
            // (tabbar x=-185)；这期间如果还按 reason=hub 拒绝，就会先以
            // 1365 显示半秒再拉宽，用户看到屏幕晃动/拉扯。只在还没全屏、
            // CarLife 可见、Canvas 已就绪且 tabbar 已滑出时放行。
            Object gcl = node("CARLIFE_MAIN");
            Object gcv = node("Canvas");
            boolean gclv = gcl != null && Boolean.TRUE.equals(call(gcl, "is_visible"));
            boolean gcvok = gcv != null && Boolean.TRUE.equals(call(gcv, "is_visible"))
                && num(call(gcv, "get_width")) > 0;
            // v13: tabbar x 在 hub 退场阶段仍是 0，用它当门禁会把放行拖到
            // hub 节点全消失之后（约 0.5 s）。稳态 hub 页没有可见 Canvas，
            // 所以“CarLife 可见 + Canvas 可见且有宽度”本身就是进 CarLife 的信号。
            if (projFull || !(gclv && gcvok)) {
                log.append("mode=notready reason=hub\n");
                return;
            }
            log.append("hub_bypass=1\n");
        }
        Object stage = node("ScreenAreaStage");
        Object canvas = node("Canvas");
        traceFull("pass_hub proj=" + projFull + " stage=" + (stage != null) + " canvas=" + (canvas != null)
            + " sw=" + (stage == null ? -1 : num(call(stage, "get_width"))));
        if (stage == null || canvas == null || num(call(stage, "get_width")) <= 0) {
            // The hub page (App-Connect desktop) has no Canvas at all: the
            // projection surface only looks "visible" because the CarPlay
            // session is still alive in the background. That is not a half
            // built projection view, so say which one it is - the watcher
            // probes lazily instead of every tick for minutes on end.
            if (node("SMARTPHONEINTEGRATION_MYTAB_MAIN") != null) {
                log.append("mode=notready reason=hub\n");
                return;
            }
            // Otherwise the App-Connect view is still being built. Touching it
            // here would both capture garbage geometry and fight the HMI's own
            // layout pass, which can make the HMI drop the screen it just opened.
            log.append("mode=notready stage=").append(stage != null)
               .append(" canvas=").append(canvas != null).append('\n');
            return;
        }
        String sf = surface == null ? "" : surface.trim();
        if (sf.length() == 0 || "appconnect".equals(sf)) {
            // The hub page lives in this same surface, so widen only when the
            // CarPlay view really exists. Unknown/empty (older watcher) is
            // treated as CarPlay too: refusing is always safe, mis-widening is
            // what produced the visible misalignment.
            Object cp = node("CARPLAY_MAIN");
            // V22: CarLife projects into its own view (CARLIFE_MAIN), which the
            // HMI already builds 1560 wide. It is the same kind of surface as
            // CarPlay, so it can be widened too - refusing made the watcher
            // restore the 1365 factory geometry and squeeze CarLife under the
            // sidebar. Only a *visible* CarLife view counts: an instance that
            // is merely instantiated behind the hub page must not widen.
            Object cl = node("CARLIFE_MAIN");
            boolean clvis = cl != null && Boolean.TRUE.equals(call(cl, "is_visible"));
            log.append("proj=appconnect carplay=").append(cp != null)
               .append(" carlife=").append(cl != null).append(" carlife_vis=").append(clvis)
               .append('\n');
            if (cp == null && !clvis) {
                log.append("mode=notready reason=nocarplay\n");
                return;
            }
        }
        // V4: an overlay (climate / menu / assist / mode) hides the stage and
        // expects the side bar for its close "X". Widening here would hide that
        // bar again - and the watcher used to do it every couple of seconds,
        // which is why the X only showed up ~30 s later and closing the overlay
        // left the right edge clipped. The overlay watchdog owns that window.
        if (projFull) {
            Object ov = node("ScreenAreaStage");
            if (ov != null && !Boolean.TRUE.equals(call(ov, "is_visible"))) {
                log.append("mode=overlay stage=0\n");
                return;
            }
        }
        silence(log);

        // Keep the first *valid* factory snapshot: a capture taken while the
        // view was half built (Canvas missing, child width != stage width)
        // must never replace a good one.
        if (snapshotValid(readSnapshot(state))) {
            log.append("snapshot=kept\n");
        } else {
            snapshot(state, log);
        }

        // v8: 不取满 1560x700。HMI 下拉菜单要在顶部留 1-2px，本车 HMI 自己也留 2px
        // （stage 稳定在 1558）。两边都让出来，不再和 HMI 抢这几个像素——抢就是抖动来源。
        int mark = log.length();
        int sw0 = num(call(stage, "get_width"));
        int w = (sw0 >= 1500) ? sw0 : 1558;
        int ph = 700 - 2 * gap;
        set("ScreenAreaStage", 0, 0, w, 700 - gap, log);
        set("APPCONNECTDESKTOP_MAIN", 0, 0, w, 700 - gap, log);
        set("ScreenArea_AppConnectDesktopMain", 0, 0, w, 700 - gap, log);
        set("ScreenArea_AppConnectDesktopAnimatedBackground", 0, 0, w, 700 - gap, log);
        set("Canvas", 0, gap, w, ph, log);
        set("Canvas_Container", 0, gap, w, ph, log);
        set("CanvasMask", 0, gap, w, ph, log);

        set("CARPLAY_MAIN", 0, gap, w, ph, log);
        set("CARPLAY_MAIN/Background", 0, 0, w, ph, log);
        set("CARPLAY_MAIN/Canvas", 0, 0, w, ph, log);
        set("Carplay_Blackscreen", 0, gap, w, ph, log);
        set("CARLIFE_MAIN", 0, gap, w, ph, log);
        set("Carlife_Blackscreen", 0, gap, w, ph, log);

        Object side = node("ScreenAreaMainBar");
        boolean hid = false;
        if (side != null && Boolean.TRUE.equals(call(side, "is_visible"))) {
            call(side, "set_visible", Boolean.FALSE);
            log.append("sidebar=hidden\n");
            hid = true;
        }
        // v10: 左侧栏虽然隐藏，但栏里时钟/温度两个 TextArea 是独立文字层，
        // 不跟随父容器隐藏，会在全屏 CarLife 左上留淡白色字印；显式隐藏。
        hid |= ghost(false, log);
        boolean changed = hid || log.indexOf("set=", mark) >= 0;
        if (!changed) {
            // V2.8: already at the target geometry. Calling refresh() here
            // re-lays the display surface and has been seen to kill CarLife's
            // video decoder while audio keeps playing (black screen), so a
            // redundant re-apply must be a no-op.
            log.append("mode=full noop=1 gy=").append(gap).append(" ph=").append(ph).append('\n');
            projFull = true;
            return;
        }
        if (stage == null) log.append("mode=missing\n");
        else log.append("mode=full gy=").append(gap).append(" ph=").append(ph).append('\n');
        // Publish the new rects now: the surface has to become 0,2,1560,698,
        // not just the widgets.
        refresh(log);
        projFull = true;
    }

    /* ------------------------------------------------------------ factory */

    private static void factory(StringBuilder log, String state) throws Exception {
        projFull = false;
        silence(log);
        Map<String, int[]> geo = readSnapshot(state);
        if (geo.isEmpty()) {
            log.append("snapshot=missing fallback=defaults\n");
            geo = defaults();
        }
        for (Map.Entry<String, int[]> e : geo.entrySet()) {
            int[] v = e.getValue();
            set(e.getKey(), v[0], v[1], v[2], v[3], log);
        }

        Object side = node("ScreenAreaMainBar");
        if (side != null) {
            if (!Boolean.TRUE.equals(call(side, "is_visible"))) {
                call(side, "set_visible", Boolean.TRUE);
                log.append("sidebar=visible\n");
            }
            bringToFront(side, log);
        }
        Object hb = node("HomeButton");
        if (hb != null) call(hb, "set_visible", Boolean.TRUE);
        Object mb = node("MenuButton");
        if (mb != null) call(mb, "set_visible", Boolean.TRUE);
        ghost(true, log);
        // The hub page is built while the stage is still 1560 wide when CarPlay
        // is left, and its content view keeps the x=0 it was laid out with: the
        // content then starts at the sidebar edge and its left 195 px hide under
        // the dock. Right-align it inside the 1365-wide area (x=140) - that is
        // where the HMI puts it on a clean boot. Missing view = the page is not
        // built yet; the watcher repeats this as "hubfix".
        hubx(-1, log);
        if (node("ScreenAreaStage") == null) log.append("mode=missing\n");
        else log.append("mode=factory\n");
        // 只刷一次：旧版末尾的 refreshLater(350) 会在退出后多整屏重绘一次，
        // 是退出点其他界面卡 2-3 秒的次要原因。
        refresh(log);
    }

    private static Map<String, int[]> defaults() {
        Map<String, int[]> m = new LinkedHashMap<String, int[]>();
        m.put("ScreenAreaStage", new int[]{195, 0, 1365, 700});
        m.put("ScreenAreaMainBar", new int[]{0, 0, 195, 700});
        m.put("APPCONNECTDESKTOP_MAIN", new int[]{0, 0, 1365, 700});
        m.put("ScreenArea_AppConnectDesktopMain", new int[]{0, 0, 1365, 700});
        m.put("ScreenArea_AppConnectDesktopAnimatedBackground", new int[]{0, 0, 1365, 700});
        m.put("Canvas", new int[]{2, 28, 1354, 666});
        m.put("CARPLAY_MAIN", new int[]{0, 0, 1365, 700});
        m.put("CARPLAY_MAIN/Background", new int[]{0, 0, 1365, 700});
        m.put("CARPLAY_MAIN/Canvas", new int[]{2, 28, 1354, 666});
        m.put("Carplay_Blackscreen", new int[]{0, 0, 1365, 700});
        m.put("CARLIFE_MAIN", new int[]{0, 0, 1365, 700});
        m.put("Carlife_Blackscreen", new int[]{0, 0, 1365, 700});
        return m;
    }

    private static void snapshot(String path, StringBuilder log) throws Exception {
        StringBuilder sb = new StringBuilder();
        Map<String, int[]> seen = new LinkedHashMap<String, int[]>();
        int n = 0;
        for (String p : PATHS) {
            Object o = node(p);
            if (o == null) { log.append("snap_missing=").append(p).append('\n'); continue; }
            int x = num(call(o, "get_x")), y = num(call(o, "get_y"));
            int w = num(call(o, "get_width")), h = num(call(o, "get_height"));
            boolean vis = Boolean.TRUE.equals(call(o, "is_visible"));
            sb.append(p).append('|').append(x).append(',').append(y).append(',')
              .append(w).append(',').append(h).append('|').append(vis ? 1 : 0).append('\n');
            seen.put(p, new int[]{x, y, w, h});
            n++;
        }
        if (!snapshotValid(seen)) {
            log.append("snapshot=rejected view_not_settled\n");
            return;
        }
        File f = new File(path);
        File d = f.getParentFile();
        if (d != null && !d.isDirectory()) d.mkdirs();
        write(path, sb.toString());
        log.append("snapshot=captured nodes=").append(n).append('\n');
    }

    private static Map<String, int[]> readSnapshot(String path) {
        Map<String, int[]> m = new LinkedHashMap<String, int[]>();
        File f = new File(path);
        if (!f.isFile()) return m;
        BufferedReader r = null;
        try {
            r = new BufferedReader(new FileReader(f));
            String line;
            while ((line = r.readLine()) != null) {
                String[] parts = line.split("\\|");
                if (parts.length < 2) continue;
                String[] xy = parts[1].split(",");
                if (xy.length < 4) continue;
                m.put(parts[0], new int[]{
                    Integer.parseInt(xy[0].trim()), Integer.parseInt(xy[1].trim()),
                    Integer.parseInt(xy[2].trim()), Integer.parseInt(xy[3].trim())});
            }
        } catch (Throwable t) {
            m.clear();
        } finally {
            if (r != null) try { r.close(); } catch (Throwable t) {}
        }
        if (!snapshotValid(m)) m.clear();
        return m;
    }

    /**
     * A factory snapshot is only trustworthy when the view was fully built:
     * the stage must be docked (x > 0) and the projection child must be exactly
     * as wide as the stage. A capture taken mid-initialisation yields a narrow
     * child (e.g. 1225 vs 1365) and would restore a broken layout later.
     */
    private static boolean snapshotValid(Map<String, int[]> m) {
        if (m == null || m.isEmpty()) return false;
        int[] stage = m.get("ScreenAreaStage");
        int[] child = m.get("ScreenArea_AppConnectDesktopMain");
        int[] canvas = m.get("Canvas");
        if (stage == null || child == null || canvas == null) return false;
        if (stage[0] <= 0 || stage[2] < 1200) return false;
        if (child[2] != stage[2]) return false;
        if (canvas[2] <= 0 || canvas[3] <= 0) return false;
        return true;
    }

    /* ------------------------------------------------------------ widgets */

    /** Diagnostic: dump visible nodes and shallow hierarchy to <logdir>/tree.txt. */
    private static String dumpTree(Config cfg) {
        try { resolveEd(); } catch (Throwable t) {}
        final StringBuilder out = new StringBuilder();
        final int[] cnt = new int[2];
        Runnable task = new Runnable() {
            public void run() {
                try {
                    Object root = screen();
                    if (root == null) { out.append("error=no_screen\n"); return; }
                    ArrayDeque<Object> q = new ArrayDeque<Object>();
                    ArrayDeque<Integer> dq = new ArrayDeque<Integer>();
                    ArrayDeque<String> pq = new ArrayDeque<String>();
                    IdentityHashMap<Object, Boolean> seen = new IdentityHashMap<Object, Boolean>();
                    q.add(root); dq.add(0); pq.add("");
                    int guard = 0;
                    while (!q.isEmpty() && guard++ < 20000 && out.length() < 200000) {
                        Object n = q.poll();
                        int dep = dq.poll();
                        String path = pq.poll();
                        if (n == null || seen.put(n, Boolean.TRUE) != null) continue;
                        String nm = str(call(n, "get_name"));
                        boolean vis = Boolean.TRUE.equals(call(n, "is_visible"));
                        int x = num(call(n, "get_x")), y = num(call(n, "get_y"));
                        int w = num(call(n, "get_width")), h = num(call(n, "get_height"));
                        String cls = n.getClass().getName();
                        int dot = cls.lastIndexOf('.');
                        if (dot >= 0) cls = cls.substring(dot + 1);
                        cnt[0]++;
                        if (vis) cnt[1]++;
                        if (vis || dep <= 3) {
                            out.append(dep).append(' ').append(cls).append(' ').append(nm)
                               .append(' ').append(x).append(',').append(y).append(',')
                               .append(w).append(',').append(h).append(' ').append(vis ? 'V' : '-')
                               .append(path).append('\n');
                        }
                        Object kids = call(n, "getChildren");
                        if (kids != null && kids.getClass().isArray()) {
                            int len = Array.getLength(kids);
                            String np = path + "/" + (nm.length() > 0 ? nm : cls);
                            for (int i = 0; i < len; i++) {
                                Object k = Array.get(kids, i);
                                if (k != null) { q.add(k); dq.add(dep + 1); pq.add(np); }
                            }
                        }
                    }
                } catch (Throwable t) {
                    out.append("error=").append(t).append('\n');
                }
            }
        };
        if (ed != null) {
            final CountDownLatch lat = new CountDownLatch(1);
            try {
                Method m = ed.getClass().getMethod("invoke", Runnable.class);
                m.setAccessible(true);
                m.invoke(ed, new Runnable() {
                    public void run() { try { task.run(); } catch (Throwable t) {} finally { lat.countDown(); } }
                });
                lat.await(3, TimeUnit.SECONDS);
            } catch (Throwable t) { try { task.run(); } catch (Throwable th) {} }
        } else { try { task.run(); } catch (Throwable th) {} }
        String dir = new File(cfg.logPath).getParent();
        String fp = (dir == null ? "/tmp" : dir) + "/tree.txt";
        write(fp, out.toString());
        return "mode=tree file=" + fp + " nodes=" + cnt[0] + " visible=" + cnt[1];
    }

    /** Read-only geometry line, used by the offline suite and field diagnosis. */
    private static String dumpGeom() {
        indexAll();
        StringBuilder sb = new StringBuilder("geom=");
        for (String p : PATHS) {
            Object o = node(p);
            sb.append(p).append(':');
            if (o == null) {
                sb.append("null");
            } else {
                sb.append(num(call(o, "get_x"))).append(',').append(num(call(o, "get_y"))).append(',')
                  .append(num(call(o, "get_width"))).append(',').append(num(call(o, "get_height")));
            }
            sb.append(';');
        }
        Object side = node("ScreenAreaMainBar");
        sb.append("bar_visible=").append(side != null && Boolean.TRUE.equals(call(side, "is_visible")));
        return sb.toString();
    }

    private static void silence(StringBuilder log) {
        String[] names = {"ScreenAreaStage", "APPCONNECTDESKTOP_MAIN",
            "ScreenArea_AppConnectDesktopMain", "ScreenArea_AppConnectDesktopAnimatedBackground",
            "Canvas", "CARPLAY_MAIN", "CARLIFE_MAIN"};
        int n = 0;
        for (String name : names) {
            Object o = node(name);
            if (o != null) { call(o, "disableAnimations"); n++; }
        }
        log.append("animations_silenced=").append(n).append('\n');
    }

    private static void set(String path, int x, int y, int w, int h, StringBuilder log) {
        Object n = node(path);
        if (n == null) { log.append("missing=").append(path).append('\n'); return; }
        int cx = num(call(n, "get_x")), cy = num(call(n, "get_y"));
        int cw = num(call(n, "get_width")), ch = num(call(n, "get_height"));
        if (cx == x && cy == y && cw == w && ch == h) return;
        call(n, "disableAnimations");
        call(n, "set_x", Integer.valueOf(x));
        call(n, "set_y", Integer.valueOf(y));
        call(n, "set_width", Integer.valueOf(w));
        call(n, "set_height", Integer.valueOf(h));
        log.append("set=").append(path).append('|').append(x).append(',').append(y)
           .append(',').append(w).append(',').append(h).append('\n');
    }

    private static Object node(String path) {
        if (idxReady) return IDX.get(path);
        return nodeWalk(path);
    }

    private static Object nodeWalk(String path) {
        Object cur = screen();
        if (cur == null) return null;
        for (String seg : path.split("/")) {
            cur = findUnder(cur, seg);
            if (cur == null) return null;
        }
        return cur;
    }

    /**
     * One walk of the whole tree into a name index, instead of one walk per
     * looked-up node: an apply touches ~30 names, and each walk was a full BFS
     * with reflection. Bare names keep the first hit in BFS order, which is
     * exactly what the old per-path search returned, and "Parent/Child" keys
     * cover the nested paths in PATHS.
     */
    private static void indexAll() {
        idxReady = false;
        IDX.clear();
        Object root = screen();
        if (root == null) return;
        ArrayDeque<Object> q = new ArrayDeque<Object>();
        IdentityHashMap<Object, Boolean> seen = new IdentityHashMap<Object, Boolean>();
        q.add(root);
        int guard = 0;
        while (!q.isEmpty() && guard++ < 20000) {
            Object n = q.poll();
            if (n == null || seen.put(n, Boolean.TRUE) != null) continue;
            String name = str(call(n, "get_name"));
            if (name.length() > 0 && !IDX.containsKey(name)) IDX.put(name, n);
            Object p = call(n, "getParent");
            if (p != null) {
                String k = str(call(p, "get_name")) + "/" + name;
                if (!IDX.containsKey(k)) IDX.put(k, n);
            }
            Object kids = call(n, "getChildren");
            if (kids != null && kids.getClass().isArray()) {
                int len = Array.getLength(kids);
                for (int i = 0; i < len; i++) q.add(Array.get(kids, i));
            }
        }
        idxReady = true;
    }

    /**
     * Cached DesktopManager. updateDisplay() is what republishes the screen
     * area rects to displaymanagement, i.e. what actually moves the appconnect
     * surface; restoring widget geometry alone left the surface sitting at the
     * CarPlay rect (0,2,1560,698) while the hub drew its 1365-wide content into
     * it, so everything looked shifted 195 px left under the sidebar.
     */
    private static Object dm() {
        if (DM != null) return DM;
        try {
            Object bc = field("de.vw.mib.widgets.internal.ServiceManager", "bundleContext");
            if (bc == null) bc = field("de.vw.mib.asl.framework.internal.framework.ServiceManager", "bundleContext");
            if (bc == null) return null;
            Object ref = call(bc, "getServiceReference", "de.vw.mib.desktop.DesktopManager");
            if (ref == null) return null;
            DM = call(bc, "getService", ref);
        } catch (Throwable t) {}
        return DM;
    }

    private static void refresh(StringBuilder log) {
        Object d = dm();
        if (d == null) { log.append("display=no_dm\n"); return; }
        if (invokeVoid(d, "updateDisplay", new Object[0])) log.append("display=updated\n");
        else log.append("display=update_failed\n");
        if (invokeVoid(d, "repaint", new Object[0])) log.append("repaint=ok\n");
        else log.append("repaint=unsupported\n");
    }

    /** Hop onto the HMI thread: widget calls are only safe there. */
    private static boolean onHmi(final Runnable r) {
        try { resolveEd(); } catch (Throwable t) {}
        if (ed == null) { try { r.run(); } catch (Throwable t) {} return false; }
        final CountDownLatch l = new CountDownLatch(1);
        try {
            Method m = ed.getClass().getMethod("invoke", Runnable.class);
            m.setAccessible(true);
            m.invoke(ed, new Runnable() {
                public void run() { try { r.run(); } catch (Throwable t) {} finally { l.countDown(); } }
            });
            l.await(3, TimeUnit.SECONDS);
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    /**
     * Align the hub page's content view inside its screen area. The HMI builds
     * that view while the stage is still 1560 wide when CarPlay is left, and it
     * keeps the wide-screen offset: the content then starts at the sidebar edge
     * (x=0 inside the area) and its left 195 px sit under the dock.
     * A negative x means "right-align inside the area" (area width - view
     * width), which is where the HMI puts it on a clean boot.
     */
    private static void hubx(int forcedX, StringBuilder log) {
        indexAll();
        Object area = node("ScreenArea_AppConnectDesktopMain");
        // 本车选择页节点叫 _INIT（不是 _MAIN），逐级兜底。
        Object v = node("ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_MAIN");
        String vpath = "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_MAIN";
        if (v == null) {
            v = node("ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_INIT");
            vpath = "ScreenArea_AppConnectDesktopMain/SMARTPHONEINTEGRATION_MYTAB_INIT";
        }
        if (v == null) {
            v = node("SMARTPHONEINTEGRATION_MYTAB_INIT");
            vpath = "SMARTPHONEINTEGRATION_MYTAB_INIT";
        }
        log.append("hubx_area=").append(area != null).append(" view=").append(v != null).append('\n');
        if (area == null || v == null) return;
        int aw = num(call(area, "get_width")), ah = num(call(area, "get_height"));
        int vw = num(call(v, "get_width")), vh = num(call(v, "get_height"));
        // 内容左缘对齐到侧栏右缘：dock(195) - area.x(140) = 55。
        // 旧版按「容器宽-视图宽」右对齐，本车两者同宽算出 x=0，左边 55px 压在侧栏下。
        int dock = 195;
        Object sb = node("ScreenAreaMainBar");
        if (sb != null) { int dw = num(call(sb, "get_width")); if (dw > 0) dock = dw; }
        int x = forcedX >= 0 ? forcedX : dock - num(call(area, "get_x"));
        if (x < 0) x = 0;
        log.append("hubx_area_w=").append(aw).append(" view_w=").append(vw)
           .append(" x_before=").append(num(call(v, "get_x"))).append(" x_set=").append(x).append('\n');
        set(vpath, x, 0, vw, vh, log);
        refresh(log);
    }

    /**
     * Stronger nudge than refresh: shrink the stage by one pixel and put it
     * back, so the HMI has to run a layout pass on the page that is currently
     * on screen. A page that was built while the stage was 1560 wide keeps its
     * children at the wide offsets otherwise.
     */
    private static void pulse(StringBuilder log) {
        indexAll();
        Object st = node("ScreenAreaStage");
        if (st == null) { log.append("pulse=no_stage\n"); return; }
        int x = num(call(st, "get_x")), y = num(call(st, "get_y"));
        int w = num(call(st, "get_width")), h = num(call(st, "get_height"));
        log.append("stage_before=").append(x).append(',').append(y).append(',')
           .append(w).append(',').append(h).append('\n');
        if (w <= 1) { log.append("pulse=bad_stage\n"); return; }
        set("ScreenAreaStage", x, y, w - 1, h, log);
        set("ScreenAreaStage", x, y, w, h, log);
        set("APPCONNECTDESKTOP_MAIN", 0, 0, w - 1, h, log);
        set("APPCONNECTDESKTOP_MAIN", 0, 0, w, h, log);
        set("ScreenArea_AppConnectDesktopMain", 0, 0, w - 1, h, log);
        set("ScreenArea_AppConnectDesktopMain", 0, 0, w, h, log);
        refresh(log);
    }

    /**
     * Second publish, slightly later. The HMI can push the CarPlay rect once
     * more while the view is torn down; without this late nudge that push wins
     * and the hub stays shifted until the view is re-entered by hand.
     */
    private static void refreshLater(final long ms) {
        try {
            Thread t = new Thread(new Runnable() {
                public void run() {
                    try { Thread.sleep(ms); } catch (InterruptedException ie) { return; }
                    final Object d = dm();
                    if (d == null) return;
                    Runnable r = new Runnable() {
                        public void run() {
                            try { call(d, "updateDisplay"); } catch (Throwable th) {}
                        }
                    };
                    if (ed != null) {
                        try {
                            Method m = ed.getClass().getMethod("invoke", Runnable.class);
                            m.setAccessible(true);
                            m.invoke(ed, r);
                            return;
                        } catch (Throwable th) {}
                    }
                    try { r.run(); } catch (Throwable th) {}
                }
            });
            t.setName("cpfs-redisplay");
            t.setDaemon(true);
            t.setPriority(Thread.NORM_PRIORITY - 1);
            t.start();
        } catch (Throwable t) {}
    }

    private static Object screen() {
        try {
            Object bc = field("de.vw.mib.widgets.internal.ServiceManager", "bundleContext");
            if (bc == null) bc = field("de.vw.mib.asl.framework.internal.framework.ServiceManager", "bundleContext");
            if (bc == null) return null;
            Object ref = call(bc, "getServiceReference", "de.vw.mib.desktop.DesktopManager");
            if (ref == null) return null;
            Object dm = call(bc, "getService", ref);
            try { return call(dm, "getScreen"); }
            finally { try { call(bc, "ungetService", ref); } catch (Throwable t) {} }
        } catch (Throwable t) { return null; }
    }

    private static Object findUnder(Object root, String name) {
        ArrayDeque<Object> q = new ArrayDeque<Object>();
        IdentityHashMap<Object, Boolean> seen = new IdentityHashMap<Object, Boolean>();
        q.add(root);
        int guard = 0;
        while (!q.isEmpty() && guard++ < 20000) {
            Object n = q.poll();
            if (n == null || seen.put(n, Boolean.TRUE) != null) continue;
            try { if (name.equals(str(call(n, "get_name")))) return n; } catch (Throwable t) {}
            Object kids = call(n, "getChildren");
            if (kids != null && kids.getClass().isArray()) {
                int len = Array.getLength(kids);
                for (int i = 0; i < len; i++) q.add(Array.get(kids, i));
            }
        }
        return null;
    }

    private static void bringToFront(Object n, StringBuilder log) {
        try {
            Object p = call(n, "getParent");
            if (p == null) return;
            Object kids = call(p, "getChildren");
            if (kids == null || !kids.getClass().isArray()) return;
            int len = Array.getLength(kids);
            if (len == 0) return;
            Object arr = Array.newInstance(kids.getClass().getComponentType(), len);
            int k = 0;
            for (int i = 0; i < len; i++) {
                Object c = Array.get(kids, i);
                if (c != n) Array.set(arr, k++, c);
            }
            Array.set(arr, k, n);
            if (invokeVoid(p, "setChildren", new Object[]{arr})) {
                log.append("brought_front=").append(str(call(n, "get_name"))).append('\n');
            }
        } catch (Throwable t) {
            log.append("bring_front_err=").append(t).append('\n');
        }
    }

    private static void resolveCl(Instrumentation inst) {
        if (cl != null) return;
        try {
            for (Class<?> c : inst.getAllLoadedClasses()) {
                if (c.getName().startsWith("de.vw.mib.")) { cl = c.getClassLoader(); return; }
            }
        } catch (Throwable t) {}
        cl = SnapLayoutAgentV14f.class.getClassLoader();
    }

    private static synchronized void resolveEd() throws Exception {
        if (ed != null) return;
        ed = field("de.vw.mib.widgets.internal.ServiceManager", "eventDispatcher");
        if (ed == null) ed = field("de.vw.mib.asl.framework.internal.framework.ServiceManager", "eventDispatcher");
    }

    private static Object field(String c, String n) throws Exception {
        Class<?> k = cl == null ? Class.forName(c) : Class.forName(c, true, cl);
        return k.getField(n).get(null);
    }

    /** Marker for "this class has no such method", so a miss is cached too. */
    public static final class Sentinel { public void __noSuch() {} }

    private static final Method NO_SUCH = initNoSuch();

    private static Method initNoSuch() {
        try { return Sentinel.class.getMethod("__noSuch"); } catch (Throwable t) { return null; }
    }

    private static Method resolve(Class<?> k, String name, int argc) {
        String key = k.getName() + '#' + name + '/' + argc;
        Method hit = MCACHE.get(key);
        if (hit != null) return hit == NO_SUCH ? null : hit;
        try {
            for (Method x : k.getMethods()) {
                if (!x.getName().equals(name) || x.getParameterTypes().length != argc) continue;
                x.setAccessible(true);
                MCACHE.put(key, x);
                return x;
            }
        } catch (Throwable t) {}
        if (NO_SUCH != null) MCACHE.put(key, NO_SUCH);
        return null;
    }

    private static Object call(Object t, String m, Object a) { return call(t, m, new Object[]{a}); }
    private static Object call(Object t, String m) { return call(t, m, new Object[0]); }
    private static Object call(Object t, String m, Object[] a) {
        if (t == null) return null;
        Method x = resolve(t.getClass(), m, a.length);
        if (x == null) return null;
        try { return x.invoke(t, a); } catch (Throwable e) { return null; }
    }

    private static boolean invokeVoid(Object t, String m, Object[] a) {
        if (t == null) return false;
        Method x = resolve(t.getClass(), m, a.length);
        if (x == null) return false;
        try { x.invoke(t, a); return true; } catch (Throwable e) { return false; }
    }

    private static void write(String path, String text) {
        try {
            File f = new File(path);
            File d = f.getParentFile();
            if (d != null && !d.isDirectory()) d.mkdirs();
            FileWriter w = new FileWriter(f, false);
            try { w.write(text); } finally { w.close(); }
        } catch (Throwable t) {}
    }

    private static void appendFile(String path, String text) {
        try {
            File f = new File(path);
            if (f.isFile() && f.length() > 65536) f.delete();
            File d = f.getParentFile();
            if (d != null && !d.isDirectory()) d.mkdirs();
            FileWriter w = new FileWriter(f, true);
            try { w.write(text); } finally { w.close(); }
        } catch (Throwable t) {}
    }

    private static String stamp() {
        return new java.text.SimpleDateFormat("MM-dd HH:mm:ss.SSS").format(new java.util.Date());
    }

    private static String pid() {
        try {
            java.lang.management.RuntimeMXBean b = java.lang.management.ManagementFactory.getRuntimeMXBean();
            return b.getName().split("@")[0];
        } catch (Throwable t) { return "?"; }
    }

    private static String str(Object o) { return o == null ? "null" : String.valueOf(o); }
    private static int num(Object o) { return o instanceof Number ? ((Number) o).intValue() : 0; }
}
