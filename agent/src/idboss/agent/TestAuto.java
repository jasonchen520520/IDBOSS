package idboss.agent;
import java.lang.reflect.Method;
public final class TestAuto {
    public static void main(String[] a) throws Exception {
        Method num = Core.class.getDeclaredMethod("num", String.class, String[].class);
        num.setAccessible(true);
        String[] keys = {"speed","velocity"};
        String[] ak = {"steeringangle","angle"};
        String s1 = "{\"speed\":12.5,\"steeringAngle\":-45}";
        String s2 = "{\"vehicle\":{\"velocity\":8},\"wheel\":{\"angle\":2}}";
        String s3 = "{\"speed\":80,\"steeringAngle\":3}";
        String s4 = "{\"radar\":true}";
        for (String s : new String[]{s1,s2,s3,s4}) {
            Object sp = num.invoke(null, s, keys);
            Object an = num.invoke(null, s, ak);
            System.out.println(s + "  -> speed=" + sp + " angle=" + an);
        }
        System.out.println("负数角度绝对值=" + Math.abs(-45.0));
    }
}