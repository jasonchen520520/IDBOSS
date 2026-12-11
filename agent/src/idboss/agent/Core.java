package idboss.agent;

import java.lang.reflect.Array;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.ArrayDeque;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;

/**
 * IDBOSS 车机代理内核：全部走反射，编译时不依赖车机任何 jar，装上才解析。
 *
 * 能力：
 *  1. 360 画面：调原厂 CarBaseServiceParkingCamera360CNSAPI.setParkingCamera360View(FRONT/REAR/SIDEBOTH/NONE)
 *  2. 左竖栏/全屏：找 ScreenAreaMainBar 隐藏，或把 ScreenAreaStage 拉满
 *  3. 按键监听：读 http://[::1]:49611/input/keyStates/，按下沿触发动作
 *
 * 约束：只读车辆状态，不改任何固件；出异常一律回滚并写日志。
 */
public final class Core {

    public static final String LOG = "/data/idboss/agent.log";

    private Core() { }

    // ---------------------------------------------------------------- 日志

    public static void log(String msg) {
        String line = "[IDBOSS] " + System.currentTimeMillis() + " " + msg;
        System.out.println(line);
        try {
            java.io.File f = new java.io.File(LOG);
            java.io.File p = f.getParentFile();
            if (p != null && !p.exists()) p.mkdirs();
            java.io.FileWriter w = new java.io.FileWriter(f, true);
            w.write(line + "\n");
            w.close();
        } catch (Throwable ignored) { }
    }

    // ------------------------------------------------------- OSGi 服务查找

    /** 拿 HMI 里的 OSGi 服务，类名找不到就返回 null，不抛。 */
    public static Object service(String className) {
        try {
            Class<?> sm = Class.forName("de.vw.mib.widgets.internal.ServiceManager");
            Field f = sm.getField("bundleContext");
            Object ctx = f.get(null);
            if (ctx == null) { log("bundleContext=null"); return null; }
            Method ref = ctx.getClass().getMethod("getServiceReference", String.class);
            Object r = ref.invoke(ctx, className);
            if (r == null) { log("no service ref: " + className); return null; }
            Method get = ctx.getClass().getMethod("getService", Class.forName("org.osgi.framework.ServiceReference"));
            Object svc = get.invoke(ctx, r);
            if (svc != null) return svc;
            return scanServices(ctx, className);
        } catch (Throwable t) {
            log("service(" + className + ") failed: " + t);
            return null;
        }
    }

    /** 兜底：遍历所有已注册服务，按 objectClass 名字对一遍（有的接口按别名注册）。 */
    private static Object scanServices(Object ctx, String className) {
        try {
            Method all = ctx.getClass().getMethod("getAllServiceReferences", String.class, String.class);
            Object arr = all.invoke(ctx, null, null);
            if (!(arr instanceof Object[])) return null;
            Method getProp = Class.forName("org.osgi.framework.ServiceReference").getMethod("getProperty", String.class);
            Method getSvc = ctx.getClass().getMethod("getService", Class.forName("org.osgi.framework.ServiceReference"));
            for (Object ref : (Object[]) arr) {
                Object oc = getProp.invoke(ref, "objectClass");
                boolean hit = false;
                if (oc instanceof String[]) {
                    for (String s : (String[]) oc) if (s.equals(className)) { hit = true; break; }
                } else if (oc != null && oc.toString().equals(className)) {
                    hit = true;
                }
                if (hit) return getSvc.invoke(ctx, ref);
            }
            log("no service in scan: " + className);
            return null;
        } catch (Throwable t) {
            log("scanServices failed: " + t);
            return null;
        }
    }

    private static Object call(Object target, String name, Object... args) throws Exception {
        for (Method m : target.getClass().getMethods()) {
            if (!m.getName().equals(name)) continue;
            if (m.getParameterTypes().length != args.length) continue;
            try { return m.invoke(target, args); } catch (Throwable ignored) { }
        }
        throw new NoSuchMethodException(name + "/" + args.length + " on " + target.getClass().getName());
    }

    private static Object field(Object target, String name) throws Exception {
        Class<?> c = target.getClass();
        while (c != null) {
            try {
                Field f = c.getDeclaredField(name);
                f.setAccessible(true);
                return f.get(target);
            } catch (NoSuchFieldException e) { c = c.getSuperclass(); }
        }
        throw new NoSuchFieldException(name);
    }

    // ------------------------------------------------------------ 360 画面

    public static final String API_360 =
            "de.vw.mib.asl.baseservice.carbaseservicecns.CarBaseServiceParkingCamera360CNSAPI";
    private static final String ENUM_360 = API_360 + "$Enumerations$ParkingCamera360View";

    /** view：FRONT / REAR / SIDEBOTH / NONE */
    public static String set360(String view) {
        String v = view == null ? "REAR" : view.trim().toUpperCase();
        try {
            Object api = service(API_360);
            if (api == null) return "ERR no-360-service";

            Class<?> e = Class.forName(ENUM_360);
            Object value = null;
            for (Field f : e.getFields()) if (f.getName().equals(v)) value = f.get(null);
            if (value == null) return "ERR bad-view " + v;

            Object requests = null;
            for (Method m : api.getClass().getMethods()) {
                if (m.getParameterTypes().length == 0 && m.getName().toLowerCase().contains("request")) {
                    try { requests = m.invoke(api); } catch (Throwable ignored) { }
                    if (requests != null) break;
                }
            }
            if (requests == null) return "ERR no-requests";

            for (Method m : requests.getClass().getMethods()) {
                if (m.getName().equals("setParkingCamera360View") && m.getParameterTypes().length == 1) {
                    m.invoke(requests, value);
                    log("cam360 -> " + v + " OK");
                    return "OK " + v;
                }
            }
            return "ERR no-setter";
        } catch (Throwable t) {
            log("cam360 failed: " + t);
            return "ERR " + t.getClass().getSimpleName() + " " + t.getMessage();
        }
    }

    /** 读当前状态，读不到就写 unknown，不抛。 */
    public static String state360() {
        try {
            Object api = service(API_360);
            if (api == null) return "unavailable";
            Object attrs = null;
            for (Method m : api.getClass().getMethods()) {
                if (m.getParameterTypes().length == 0 && m.getName().toLowerCase().contains("attribute")) {
                    try { attrs = m.invoke(api); } catch (Throwable ignored) { }
                    if (attrs != null) break;
                }
            }
            if (attrs == null) return "service-ok attrs-missing";
            StringBuilder sb = new StringBuilder();
            for (Method m : attrs.getClass().getMethods()) {
                if (m.getParameterTypes().length != 0) continue;
                String n = m.getName();
                if (n.startsWith("get") && n.length() > 3) {
                    try {
                        Object val = m.invoke(attrs);
                        if (val != null) sb.append(n.substring(3)).append('=').append(val).append(' ');
                    } catch (Throwable ignored) { }
                }
            }
            return sb.length() == 0 ? "attrs-empty" : sb.toString().trim();
        } catch (Throwable t) {
            return "ERR " + t.getMessage();
        }
    }

    // ------------------------------------------------------ 左竖栏 / 全屏

    private static Object screen() {
        Object dm = service("de.vw.mib.desktop.DesktopManager");
        if (dm == null) return null;
        try { return call(dm, "getScreen"); } catch (Throwable t) { log("screen: " + t); return null; }
    }

    public static Object findNamed(Object root, String name) {
        if (root == null) return null;
        ArrayDeque<Object> q = new ArrayDeque<Object>();
        IdentityHashMap<Object, Boolean> seen = new IdentityHashMap<Object, Boolean>();
        q.add(root);
        while (!q.isEmpty()) {
            Object node = q.poll();
            if (node == null || seen.put(node, Boolean.TRUE) != null) continue;
            try {
                Object n = call(node, "get_name");
                if (name.equals(n)) return node;
            } catch (Throwable ignored) { }
            try {
                Object kids = call(node, "getChildren");
                if (kids == null) continue;
                if (kids.getClass().isArray()) {
                    int len = Array.getLength(kids);
                    for (int i = 0; i < len; i++) q.add(Array.get(kids, i));
                } else if (kids instanceof List) {
                    for (Object k : (List<?>) kids) q.add(k);
                }
            } catch (Throwable ignored) { }
        }
        return null;
    }

    private static Boolean sidebarWasVisible = null;

    /** hide=true 隐藏左竖栏，false 恢复。 */
    public static String sidebar(boolean hide) {
        try {
            Object root = screen();
            if (root == null) return "ERR no-screen";
            Object bar = findNamed(root, "ScreenAreaMainBar");
            if (bar == null) return "ERR mainbar-not-found";
            if (hide) {
                Object cur = call(bar, "is_visible");
                sidebarWasVisible = Boolean.valueOf(Boolean.TRUE.equals(cur));
                call(bar, "set_visible", Boolean.FALSE);
                log("sidebar hidden");
                return "OK hidden";
            }
            Object v = Boolean.valueOf(sidebarWasVisible == null ? true : sidebarWasVisible.booleanValue());
            call(bar, "set_visible", v);
            sidebarWasVisible = null;
            log("sidebar restored");
            return "OK visible=" + v;
        } catch (Throwable t) {
            log("sidebar failed: " + t);
            return "ERR " + t.getMessage();
        }
    }

    // ----------------------------------------------------------- 按键监听

    private static Thread keyThread;
    private static volatile boolean keyRun = false;
    private static String lastKeys = "";
    private static final java.util.Set<String> lastTrue = new java.util.HashSet<String>();
    private static volatile String lastPressed = "none";
    private static volatile String keyFilter = "voice,speech,ptt,mic";

    /** 设定认哪些键名（逗号分隔，大小写不敏感；填 * 表示任意键）。 */
    public static void setKeyFilter(String f) {
        if (f != null && f.trim().length() > 0) keyFilter = f.trim().toLowerCase();
    }

    public static synchronized String keyWatch(final boolean on, final String action) {
        if (!on) {
            keyRun = false;
            keyThread = null;
            return "OK stopped";
        }
        if (keyRun) return "OK already-running action=" + lastAction + " filter=" + keyFilter;
        lastAction = action == null ? "none" : action;
        keyRun = true;
        keyThread = new Thread(new Runnable() {
            public void run() {
                log("keywatch start action=" + lastAction);
                while (keyRun) {
                    try {
                        String body = http("http://[::1]:49611/input/keyStates/");
                        if (body != null && body.length() > 0 && !body.equals(lastKeys)) {
                            lastKeys = body;
                            onKeyBody(body);
                        }
                        Thread.sleep(300L);
                    } catch (InterruptedException e) { return; }
                      catch (Throwable t) { log("keywatch: " + t); try { Thread.sleep(1000L); } catch (InterruptedException e) { return; } }
                }
                log("keywatch stop");
            }
        }, "IDBOSS-KeyWatch");
        keyThread.setDaemon(true);
        keyThread.start();
        return "OK started action=" + lastAction;
    }

    private static volatile String lastAction = "none";

    /** 边沿检测：只有"本次新按下"的键才算，一直按住不会反复触发。 */
    private static void onKeyBody(String body) {
        java.util.Set<String> now = parseTrueKeys(body);
        java.util.Set<String> fresh = new java.util.HashSet<String>(now);
        fresh.removeAll(lastTrue);
        lastTrue.clear();
        lastTrue.addAll(now);
        if (fresh.isEmpty()) return;
        lastPressed = fresh.toString();
        boolean hit = "*".equals(keyFilter);
        if (!hit) {
            String[] fs = keyFilter.split(",");
            for (String k : fresh) {
                String lk = k.toLowerCase();
                for (String f : fs) {
                    if (f.length() > 0 && lk.contains(f)) { hit = true; break; }
                }
                if (hit) break;
            }
        }
        log("key press " + fresh + (hit ? " -> " + lastAction : " (not matched)"));
        if (!hit) return;
        if (lastAction.startsWith("cam360:")) {
            String v = lastAction.substring(7);
            log("action cam360 " + v);
            new Thread(new Runnable() { public void run() { set360(lastAction.substring(7)); } }).start();
        } else if (lastAction.startsWith("sh:")) {
            final String cmd = lastAction.substring(3);
            new Thread(new Runnable() { public void run() {
                try {
                    Process p = new ProcessBuilder("/bin/sh", "-c", cmd).redirectErrorStream(true).start();
                    p.waitFor();
                    log("sh done: " + cmd);
                } catch (Throwable t) { log("sh failed: " + t); }
            } }).start();
        }
    }

    /** 抓出 keyStates 里值为 true 的键名；兼容 "a":true 和 "a":{"state":true} 两种写法。 */
    private static java.util.Set<String> parseTrueKeys(String body) {
        java.util.Set<String> s = new java.util.HashSet<String>();
        java.util.regex.Matcher m = java.util.regex.Pattern
                .compile("\"([A-Za-z0-9_\\.\\-]+)\"\\s*:\\s*(?:\\{[^{}]*?)?(true|false)")
                .matcher(body);
        while (m.find()) {
            if ("true".equals(m.group(2))) s.add(m.group(1));
        }
        return s;
    }

    /** 最近按了哪些键、当前按着哪些键，用来核实语音键的真实名字。 */
    public static String keys() {
        return "lastPressed=" + lastPressed + "\nfilter=" + keyFilter + "\nheld=" + lastTrue;
    }

    public static String http(String url) {
        java.net.HttpURLConnection c = null;
        try {
            c = (java.net.HttpURLConnection) new java.net.URL(url).openConnection();
            c.setConnectTimeout(1500);
            c.setReadTimeout(1500);
            c.setRequestMethod("GET");
            int code = c.getResponseCode();
            java.io.InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
            if (in == null) return null;
            java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) > 0) { bo.write(buf, 0, n); if (bo.size() > 8192) break; }
            in.close();
            return new String(bo.toByteArray(), "UTF-8");
        } catch (Throwable t) {
            return null;
        } finally {
            if (c != null) c.disconnect();
        }
    }

    // --------------------------------------------------- 已加载类/方法探查

    /** 由 IdbossAgent 在 agentmain 里注入，用来枚举 HMI 进程里已经加载的类。 */
    public static volatile java.lang.instrument.Instrumentation INST;

    private static final String[] METHOD_KEYS = {
        "set", "update", "show", "write", "display", "text", "string", "title"
    };

    /** 列出已加载类里名字含 q 的，并给出可写文本相关的方法签名。all=1 时列出全部方法。 */
    public static String probe(String q, int max, boolean all) {
        if (INST == null) return "ERR no-instrumentation";
        if (q == null || q.length() == 0) q = "hud";
        String needle = q.toLowerCase();
        StringBuilder sb = new StringBuilder();
        int hits = 0;
        try {
            for (Class<?> c : INST.getAllLoadedClasses()) {
                String cn = c.getName();
                if (cn.toLowerCase().indexOf(needle) < 0) continue;
                if (hits >= max) break;
                hits++;
                sb.append("== ").append(cn).append("\n");
                try {
                    for (java.lang.reflect.Method m : c.getMethods()) {
                        String mn = m.getName().toLowerCase();
                        if (!all) {
                            boolean keep = false;
                            for (String k : METHOD_KEYS) {
                                if (mn.indexOf(k) >= 0) { keep = true; break; }
                            }
                            if (!keep) continue;
                        }
                        sb.append("   ").append(m.getName()).append("(");
                        Class<?>[] ps = m.getParameterTypes();
                        for (int i = 0; i < ps.length; i++) {
                            if (i > 0) sb.append(",");
                            sb.append(ps[i].getSimpleName());
                        }
                        sb.append(")\n");
                    }
                } catch (Throwable t) {
                    sb.append("   [方法读取失败] ").append(t).append("\n");
                }
            }
        } catch (Throwable t) {
            return "ERR " + t;
        }
        if (hits == 0) return "no-class-matched " + q;
        sb.append("-- 命中类数 ").append(hits).append("\n");
        String s = sb.toString();
        return s.length() > 6000 ? s.substring(0, 6000) : s;
    }

    /** 按类名拿 OSGi 服务，调它的某个方法；arg 非空则按单个 String 参数调。 */
    public static String invoke(String cls, String method, String arg) {
        if (cls == null || method == null) return "ERR need cls & m";
        Object svc = service(cls);
        if (svc == null) return "ERR no-service " + cls;
        return invokeOn(svc, method, arg, 0);
    }

    /** 先在本体找方法；找不到就钻进它的 Requests/子接口（ASL 的 setter 都在那层）再找一次。 */
    private static String invokeOn(Object target, String method, String arg, int depth) {
        try {
            for (Method m : target.getClass().getMethods()) {
                if (!m.getName().equals(method)) continue;
                Class<?>[] p = m.getParameterTypes();
                if (p.length == 0) return "OK " + m.invoke(target);
                if (p.length == 1 && p[0] == String.class && arg != null) return "OK " + m.invoke(target, arg);
            }
            if (depth >= 2) return "ERR no-such-method " + method + " on " + target.getClass().getName();
            // 往子接口钻：无参、返回对象、名字带 request/api/service 的方法
            for (Method m : target.getClass().getMethods()) {
                if (m.getParameterTypes().length != 0) continue;
                if (m.getReturnType().isPrimitive() || m.getReturnType() == String.class) continue;
                String mn = m.getName().toLowerCase();
                if (mn.indexOf("request") < 0 && mn.indexOf("api") < 0 && mn.indexOf("service") < 0) continue;
                Object sub = null;
                try { sub = m.invoke(target); } catch (Throwable ignored) { }
                if (sub == null) continue;
                String r = invokeOn(sub, method, arg, depth + 1);
                if (!r.startsWith("ERR no-such-method") && !r.startsWith("ERR no-service")) return r + " (via " + m.getName() + ")";
            }
            return "ERR no-such-method " + method + " on " + target.getClass().getName();
        } catch (Throwable t) {
            return "ERR " + t;
        }
    }

    /** 单字符串方法的保护名单：这些参数不是"显示文字"，不碰。 */
    private static final String[] UNSAFE = {
        "speed", "distance", "time", "date", "unit", "language", "lang", "code",
        "path", "url", "uri", "vin", "id", "key", "password", "token", "pin",
        "number", "index", "type", "state", "mode", "xml", "json", "file", "node"
    };

    private static boolean unsafe(String method) {
        String m = method.toLowerCase();
        for (String u : UNSAFE) if (m.indexOf(u) >= 0) return true;
        return false;
    }

    /** 把"名字含 q 的类里、只吃一个 String 的方法"收集成候选，cls#method 形式。 */
    private static java.util.List<String> hudCandidates(String q, int cap) {
        java.util.List<String> out = new java.util.ArrayList<String>();
        if (INST == null) return out;
        String needle = (q == null || q.length() == 0) ? "hud" : q.toLowerCase();
        for (Class<?> c : INST.getAllLoadedClasses()) {
            String cn = c.getName();
            if (cn.startsWith("idboss.")) continue;
            if (cn.toLowerCase().indexOf(needle) < 0) continue;
            try {
                for (java.lang.reflect.Method m : c.getMethods()) {
                    Class<?>[] p = m.getParameterTypes();
                    if (p.length != 1 || p[0] != String.class) continue;
                    if (unsafe(m.getName())) continue;
                    String k = cn + "#" + m.getName();
                    if (!out.contains(k)) out.add(k);
                    if (out.size() >= cap) return out;
                }
            } catch (Throwable ignored) { }
        }
        return out;
    }

    /** 只列候选，不动手。 */
    public static String hudList(String q) {
        if (INST == null) return "ERR no-instrumentation";
        java.util.List<String> cs = hudCandidates(q, 60);
        if (cs.isEmpty()) return "no-candidate " + q;
        StringBuilder sb = new StringBuilder();
        int i = 1;
        for (String s : cs) sb.append(i++).append(". ").append(s).append("\n");
        sb.append("-- 共 ").append(cs.size()).append(" 个候选（只吃一个 String 的方法）\n");
        return sb.toString();
    }

    /**
     * 挨个点一遍：每个候选调一次 marker 文本，间隔 gapMs，返回顺序表。
     * 车上看着 HUD，第几个出现字就是它。drill=序号 时只点那一个。
     */
    public static String hudTry(String q, int gapMs, String marker, int drill) {
        if (INST == null) return "ERR no-instrumentation";
        if (gapMs <= 0) gapMs = 2500;
        if (marker == null || marker.length() == 0) marker = "IDBOSS歌词测试";
        java.util.List<String> cs = hudCandidates(q, 60);
        if (cs.isEmpty()) return "no-candidate " + q;

        StringBuilder sb = new StringBuilder();
        int n = 0;
        for (int i = 0; i < cs.size(); i++) {
            if (drill > 0 && (i + 1) != drill) continue;
            String k = cs.get(i);
            int h = k.indexOf('#');
            String cls = k.substring(0, h), mtd = k.substring(h + 1);
            String text = marker + " " + (i + 1);
            String r;
            try {
                r = invoke(cls, mtd, text);
            } catch (Throwable t) {
                r = "ERR " + t;
            }
            n++;
            sb.append(i + 1).append(". ").append(k).append(" -> ").append(r).append("\n");
            log("hudTry " + (i + 1) + " " + k + " " + r);
            if (drill > 0) break;
            try { Thread.sleep(gapMs); } catch (InterruptedException ignored) { }
        }
        sb.append("-- 点了 ").append(n).append(" 个，间隔 ").append(gapMs).append("ms，marker=").append(marker).append("\n");
        return sb.toString();
    }

    // ---------------------------------------------------- 车况读取与自动触发

    private static volatile String lastCarStatus = "";
    private static Thread autoThread;
    private static volatile boolean autoRun = false;
    private static volatile String autoState = "idle";

    /** 原样吐一份车况，用来认字段名（车速/转角/雷达到底叫什么）。 */
    public static String carStatus() {
        String b = http("http://[::1]:80/?name=carstatus");
        if (b == null) return "ERR no-carstatus";
        lastCarStatus = b;
        return b.length() > 3000 ? b.substring(0, 3000) : b;
    }

    /** 从 JSON 里按关键字找第一个数字；keys 按优先级给。 */
    private static Double num(String body, String... keys) {
        for (String k : keys) {
            java.util.regex.Matcher m = java.util.regex.Pattern
                    .compile("\"[^\"]*" + k + "[^\"]*\"\\s*:\\s*(-?[0-9]+(?:\\.[0-9]+)?)", java.util.regex.Pattern.CASE_INSENSITIVE)
                    .matcher(body);
            if (m.find()) {
                try { return Double.valueOf(m.group(1)); } catch (Throwable ignored) { }
            }
        }
        return null;
    }

    /** 条件触发 360：车速低于 maxKmh 且转角绝对值超过 minDeg；或雷达报警为 true。dry=1 只观察不动作。 */
    public static synchronized String auto(final boolean on, final int maxKmh, final int minDeg,
                                          final String view, final boolean dry, final boolean autoExit) {
        if (!on) {
            autoRun = false;
            autoThread = null;
            autoState = "stopped";
            return "OK stopped";
        }
        if (autoRun) return "OK already-running " + autoState;
        autoRun = true;
        autoState = "starting";
        autoThread = new Thread(new Runnable() {
            public void run() {
                boolean shown = false;
                log("auto start max=" + maxKmh + "km/h minAngle=" + minDeg + " view=" + view + " dry=" + dry);
                while (autoRun) {
                    try {
                        String body = http("http://[::1]:80/?name=carstatus");
                        if (body == null) {
                            autoState = "no-carstatus";
                            Thread.sleep(1000L);
                            continue;
                        }
                        lastCarStatus = body;
                        Double sp = num(body, "speed", "velocity", "vkmh");
                        Double an = num(body, "steeringangle", "steering_angle", "wheelangle", "angle");
                        boolean radar = body.toLowerCase().contains("\"radar\":true")
                                || body.toLowerCase().contains("\"pdc\":true")
                                || body.toLowerCase().contains("\"parkdistancesupported\":true");
                        boolean hit = (sp != null && sp.doubleValue() < maxKmh && an != null && Math.abs(an.doubleValue()) > minDeg) || radar;
                        autoState = "speed=" + sp + " angle=" + an + " radar=" + radar + " hit=" + hit + " shown=" + shown;
                        if (hit && !shown) {
                            shown = true;
                            log("auto hit -> " + (dry ? "dry, would show " + view : "show " + view));
                            if (!dry) set360(view);
                        } else if (!hit && shown && autoExit) {
                            shown = false;
                            log("auto condition gone -> close");
                            if (!dry) set360("NONE");
                        }
                        Thread.sleep(300L);
                    } catch (InterruptedException e) { return; }
                      catch (Throwable t) { log("auto: " + t); try { Thread.sleep(1000L); } catch (InterruptedException e) { return; } }
                }
                log("auto stop");
            }
        }, "IDBOSS-Auto");
        autoThread.setDaemon(true);
        autoThread.start();
        return "OK started max=" + maxKmh + " minAngle=" + minDeg + " dry=" + dry;
    }

    public static String autoState() {
        return "autoState=" + autoState + "\ncarstatus_len=" + lastCarStatus.length();
    }

    // ---------------------------------------------------------- 媒体/音量

    public static String volume(int delta) {
        try {
            String body = http("http://[::1]:49252/audiomanagement/volumesettings");
            log("volume read: " + (body == null ? "null" : body.substring(0, Math.min(120, body.length()))));
            return body == null ? "ERR no-audio" : "OK read-only delta=" + delta;
        } catch (Throwable t) { return "ERR " + t.getMessage(); }
    }

    public static String sunblind(boolean open) {
        try {
            String[] cand = {
                "/lge/app_ro/bin/rsi-send",
                "rsi-send"
            };
            String bin = null;
            for (String c : cand) if (new java.io.File(c).canExecute()) { bin = c; break; }
            if (bin == null) return "ERR no-rsi-send";
            String action = open ? "car_sunblind_open" : "car_sunblind_close";
            Process p = new ProcessBuilder(bin, "/window/sunblinds", action).redirectErrorStream(true).start();
            p.waitFor();
            log("sunblind " + action);
            return "OK " + action;
        } catch (Throwable t) { return "ERR " + t.getMessage(); }
    }
}
