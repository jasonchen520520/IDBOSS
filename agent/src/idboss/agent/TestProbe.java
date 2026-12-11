package idboss.agent;
import java.lang.reflect.*;
public final class TestProbe {
    public static void main(String[] a) throws Exception {
        Class<?> ia = Class.forName("java.lang.instrument.Instrumentation");
        Object stub = Proxy.newProxyInstance(ia.getClassLoader(), new Class[]{ia}, new InvocationHandler() {
            public Object invoke(Object p, Method m, Object[] args) {
                if (m.getName().equals("getAllLoadedClasses")) {
                    return new Class[]{Core.class, IdbossAgent.class, String.class};
                }
                return null;
            }
        });
        Field f = Core.class.getField("INST");
        f.set(null, stub);
        System.out.println(Core.probe("idboss", 10, false));
        System.out.println("--- 找不到时 ---");
        System.out.println(Core.probe("NoSuchThing", 10, false));
    }
}