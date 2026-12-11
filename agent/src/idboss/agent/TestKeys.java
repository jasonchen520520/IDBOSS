package idboss.agent;
import java.lang.reflect.Method;
public final class TestKeys {
    public static void main(String[] a) throws Exception {
        Method parse = Core.class.getDeclaredMethod("parseTrueKeys", String.class);
        Method onKey = Core.class.getDeclaredMethod("onKeyBody", String.class);
        parse.setAccessible(true); onKey.setAccessible(true);
        String s1 = "{\"VOICE\":false,\"HOME\":false,\"VOL_UP\":true}";
        String s2 = "{\"VOICE\":true,\"HOME\":false,\"VOL_UP\":true}";
        String s3 = "{\"VOICE\":true,\"HOME\":false,\"VOL_UP\":false}";
        String s4 = "{\"keys\":{\"SpeechKey\":{\"state\":true},\"Home\":{\"state\":false}}}";
        System.out.println("parse s1 = " + parse.invoke(null, s1));
        System.out.println("parse s4 = " + parse.invoke(null, s4));
        onKey.invoke(null, s1); System.out.println("after s1: " + Core.keys().replace("\n"," | "));
        onKey.invoke(null, s1); System.out.println("after s1 again(不变应不触发): " + Core.keys().replace("\n"," | "));
        onKey.invoke(null, s2); System.out.println("after s2: " + Core.keys().replace("\n"," | "));
        onKey.invoke(null, s3); System.out.println("after s3: " + Core.keys().replace("\n"," | "));
    }
}