package idboss.agent;
public final class SelfTest {
    public static void main(String[] a) throws Exception {
        IdbossAgent.start(Integer.parseInt(a.length > 0 ? a[0] : "8097"));
        Thread.sleep(600000L);
    }
}
