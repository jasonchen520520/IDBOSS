package idboss.agent;

import com.sun.tools.attach.VirtualMachine;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;

/**
 * IDBOSS 装载器：把 agent.jar 挂进正在跑的 HMI 进程，不重启整车界面。
 *
 * 车机执行（必须用 HMI 自带 JVM，它带 attach 能力）：
 *   /lge/hmi/jvm/bin/java -cp /data/idboss/agent/idboss-loader.jar:/lge/hmi/jvm/lib/tools.jar \
 *        idboss.agent.Launcher /data/idboss/agent/idboss-agent.jar 8097
 *
 * 也可以不传 jar 路径，自动找同目录的 idboss-agent.jar。
 */
public final class Launcher {

    public static void main(String[] args) throws Exception {
        String agentJar = args.length > 0 ? args[0] : null;
        String opts = args.length > 1 ? "port=" + args[1] : "port=8097";

        if (agentJar == null) {
            File self = new File(Launcher.class.getProtectionDomain().getCodeSource().getLocation().toURI());
            File dir = self.getParentFile();
            agentJar = new File(dir, "idboss-agent.jar").getAbsolutePath();
        }
        if (!new File(agentJar).isFile()) {
            System.out.println("AGENT_JAR_MISSING " + agentJar);
            System.exit(2);
        }

        String pid = hmiPid();
        if (pid == null) {
            System.out.println("HMI_PID_NOT_FOUND");
            System.exit(3);
        }
        System.out.println("HMI_PID=" + pid);
        System.out.println("AGENT_JAR=" + agentJar);

        VirtualMachine vm = null;
        try {
            vm = VirtualMachine.attach(pid);
            vm.loadAgent(agentJar, opts);
            System.out.println("LOAD_OK " + opts);
        } catch (Throwable t) {
            System.out.println("LOAD_FAILED " + t);
            t.printStackTrace();
            System.exit(4);
        } finally {
            if (vm != null) try { vm.detach(); } catch (Throwable ignored) { }
        }
    }

    /** 找 cmdline 里带 de.vw.mib.MIBMain 的那个 java 进程。 */
    private static String hmiPid() {
        File proc = new File("/proc");
        File[] all = proc.listFiles();
        if (all == null) return null;
        for (File p : all) {
            if (!p.isDirectory()) continue;
            String name = p.getName();
            if (name.isEmpty() || !Character.isDigit(name.charAt(0))) continue;
            File cmd = new File(p, "cmdline");
            if (!cmd.canRead()) continue;
            BufferedReader r = null;
            try {
                r = new BufferedReader(new FileReader(cmd));
                StringBuilder sb = new StringBuilder();
                int c;
                while ((c = r.read()) > 0) sb.append((char) c);
                String line = sb.toString().replace('\0', ' ');
                if (line.contains("de.vw.mib.MIBMain") || line.contains("bench.platform")) return name;
            } catch (Throwable ignored) {
            } finally {
                if (r != null) try { r.close(); } catch (Throwable ignored) { }
            }
        }
        return null;
    }
}
