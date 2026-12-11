package idboss.agent;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.lang.instrument.Instrumentation;
import java.net.InetSocketAddress;
import java.util.HashMap;
import java.util.Map;

/**
 * IDBOSS 车机代理入口。
 *
 * 用法（由 Launcher 通过 attach 加载）：
 *   agentmain("port=8097", inst)
 *
 * 控制口（车机本机或局域网都能访问）：
 *   GET /ping
 *   GET /status
 *   GET /cam360?view=REAR|FRONT|SIDEBOTH|NONE
 *   GET /sidebar?hide=1|0
 *   GET /key?on=1&action=cam360:REAR   或   action=sh:<命令>
 *   GET /sunblind?open=1|0
 *   GET /volume?delta=+1
 *
 * 全反射实现，不依赖车机 jar，编译只需要 JDK8。
 */
public final class IdbossAgent {

    private static volatile boolean started = false;
    private static com.sun.net.httpserver.HttpServer server;

    public static void agentmain(String args, Instrumentation inst) {
        Core.INST = inst;
        int port = 8097;
        if (args != null) {
            for (String kv : args.split("[;,]")) {
                String[] p = kv.trim().split("=");
                if (p.length == 2 && p[0].trim().equals("port")) {
                    try { port = Integer.parseInt(p[1].trim()); } catch (Throwable ignored) { }
                }
            }
        }
        start(port);
    }

    public static synchronized void start(int port) {
        if (started) { Core.log("already started"); return; }
        try {
            server = com.sun.net.httpserver.HttpServer.create(new InetSocketAddress(port), 0);
            server.createContext("/", new Handler());
            server.setExecutor(java.util.concurrent.Executors.newFixedThreadPool(2));
            server.start();
            started = true;
            Core.log("AGENT_READY port=" + port + " pid=" + pid());
        } catch (Throwable t) {
            Core.log("AGENT_START_FAILED " + t);
        }
    }

    private static String pid() {
        try {
            return java.lang.management.ManagementFactory.getRuntimeMXBean().getName();
        } catch (Throwable t) { return "?"; }
    }

    static final class Handler implements com.sun.net.httpserver.HttpHandler {
        public void handle(com.sun.net.httpserver.HttpExchange ex) {
            String path = ex.getRequestURI().getPath();
            Map<String, String> q = query(ex.getRequestURI().getRawQuery());
            String body;
            try {
                if ("/ping".equals(path)) {
                    body = "IDBOSS_OK pid=" + pid();
                } else if ("/status".equals(path)) {
                    body = "pid=" + pid()
                            + "\nuptime_ms=" + java.lang.management.ManagementFactory.getRuntimeMXBean().getUptime()
                            + "\ncam360=" + Core.state360()
                            + "\nhmi=" + System.getProperty("java.version")
                            + "\nlog=" + Core.LOG;
                } else if ("/cam360".equals(path)) {
                    body = "cam360 " + Core.set360(q.get("view"));
                } else if ("/sidebar".equals(path)) {
                    body = "sidebar " + Core.sidebar("1".equals(q.get("hide")));
                } else if ("/key".equals(path)) {
                    Core.setKeyFilter(q.get("filter"));
                    body = "key " + Core.keyWatch("1".equals(q.get("on")), q.get("action"));
                } else if ("/keys".equals(path)) {
                    body = Core.keys();
                } else if ("/carstatus".equals(path)) {
                    body = Core.carStatus();
                } else if ("/probe".equals(path)) {
                    int mx = 20;
                    try { mx = Integer.parseInt(q.get("max")); } catch (Throwable ignored) { }
                    body = Core.probe(q.get("q"), mx, "1".equals(q.get("all")));
                } else if ("/call".equals(path)) {
                    body = Core.invoke(q.get("cls"), q.get("m"), q.get("arg"));
                } else if ("/hud".equals(path)) {
                    if ("1".equals(q.get("list"))) {
                        body = Core.hudList(q.get("q"));
                    } else {
                        int gap = 2500, drill = 0;
                        try { gap = Integer.parseInt(q.get("gap")); } catch (Throwable ignored) { }
                        try { drill = Integer.parseInt(q.get("drill")); } catch (Throwable ignored) { }
                        body = Core.hudTry(q.get("q"), gap, q.get("arg"), drill);
                    }
                } else if ("/auto".equals(path)) {
                    if ("1".equals(q.get("dump"))) {
                        body = Core.autoState();
                    } else {
                        int mx = 15, md = 30;
                        try { mx = Integer.parseInt(q.get("speed")); } catch (Throwable ignored) { }
                        try { md = Integer.parseInt(q.get("angle")); } catch (Throwable ignored) { }
                        body = "auto " + Core.auto("1".equals(q.get("on")), mx, md,
                                q.get("view") == null ? "REAR" : q.get("view"),
                                "1".equals(q.get("dry")), !"0".equals(q.get("exit")));
                    }
                } else if ("/sunblind".equals(path)) {
                    body = "sunblind " + Core.sunblind("1".equals(q.get("open")));
                } else if ("/volume".equals(path)) {
                    int d = 0;
                    try { d = Integer.parseInt(q.get("delta")); } catch (Throwable ignored) { }
                    body = "volume " + Core.volume(d);
                } else {
                    body = "IDBOSS agent\n"
                            + "/ping /status /cam360?view= /sidebar?hide=1\n"
                            + "/key?on=1&action=cam360:REAR&filter=voice,speech (* = 任意键)\n"
                            + "/keys  (最近按下的键，用来核实语音键真名)\n"
                            + "/sunblind?open=1 /volume?delta=+1";
                }
            } catch (Throwable t) {
                body = "ERR " + t;
                Core.log("handler " + path + " failed: " + t);
            }
            byte[] out = body.getBytes(java.nio.charset.Charset.forName("UTF-8"));
            try {
                ex.getResponseHeaders().add("Content-Type", "text/plain; charset=utf-8");
                ex.sendResponseHeaders(200, out.length);
                OutputStream os = ex.getResponseBody();
                os.write(out);
                os.close();
            } catch (Throwable ignored) { }
        }

        private static Map<String, String> query(String raw) {
            Map<String, String> m = new HashMap<String, String>();
            if (raw == null) return m;
            for (String kv : raw.split("&")) {
                int i = kv.indexOf('=');
                if (i > 0) m.put(kv.substring(0, i), kv.substring(i + 1));
            }
            return m;
        }
    }
}
