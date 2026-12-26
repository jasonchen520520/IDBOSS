package testprobe;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;

/**
 * 车机 JVM 新鲜进程内对照测试：
 *   8099 端口：JDK 自带 com.sun.net.httpserver.HttpServer
 *   8100 端口：手写裸 ServerSocket + HTTP/1.0
 * 两个都回 "PROBE_OK"。分别 wget 看哪条活。
 */
public final class TestProbe {

    public static void main(String[] args) throws Exception {
        startStockHttp(8099);
        startRawSocket(8100);
        System.out.println("PROBE_UP 8099=stock 8100=raw");
        while (true) Thread.sleep(1000);
    }

    static void startStockHttp(int port) {
        try {
            com.sun.net.httpserver.HttpServer s = com.sun.net.httpserver.HttpServer.create(new InetSocketAddress(port), 0);
            s.createContext("/", ex -> {
                byte[] b = "PROBE_OK_STOCK".getBytes();
                ex.getResponseHeaders().add("Content-Type", "text/plain");
                ex.sendResponseHeaders(200, b.length);
                OutputStream os = ex.getResponseBody();
                os.write(b);
                os.close();
            });
            s.start();
            System.out.println("STOCK_UP " + port);
        } catch (Throwable t) {
            System.out.println("STOCK_FAIL " + t);
        }
    }

    static void startRawSocket(final int port) {
        new Thread(() -> {
            try {
                ServerSocket ss = new ServerSocket(port);
                System.out.println("RAW_UP " + port);
                while (true) {
                    final Socket c = ss.accept();
                    new Thread(() -> {
                        try {
                            BufferedReader r = new BufferedReader(new InputStreamReader(c.getInputStream()));
                            String line = r.readLine();
                            while (line != null && !line.isEmpty()) line = r.readLine();
                            String body = "PROBE_OK_RAW";
                            String resp = "HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\nContent-Length: "
                                    + body.length() + "\r\n\r\n" + body;
                            OutputStream os = c.getOutputStream();
                            os.write(resp.getBytes());
                            os.flush();
                        } catch (Throwable t) {
                            try { System.out.println("RAW_CONN_FAIL " + t); } catch (Throwable ignored) {}
                        } finally {
                            try { c.close(); } catch (Throwable ignored) {}
                        }
                    }).start();
                }
            } catch (Throwable t) {
                System.out.println("RAW_FAIL " + t);
            }
        }, "RAW-ACCEPT").start();
    }
}
