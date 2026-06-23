import javassist.*;
import java.io.*;
import java.util.jar.*;
import java.util.Enumeration;

/**
 * Neutralizes LoliLand's JCEF launcher window on Apple Silicon.
 *
 * The launcher's main() ends by calling LauncherFrame.Companion.start()
 * (obfuscated: iIiO00OLaNd$I1O1I1LaNd.OOOIilanD), which builds a Swing JFrame
 * hosting JCEF/Chromium. JCEF is dead on arm64, so that build throws, the
 * catch reports START_ERROR, and the launcher aborts.
 *
 * The launcher is ALREADY designed to tolerate a null frame (every consumer
 * uses getMainFrame().getNow(null) / .join() with null checks). So instead of
 * letting it crash and then hiding the window with a javaagent, we replace
 * start() with the launcher's own null-frame fallback: complete the future
 * with null and create no window at all. No JFrame, no CEF, no START_ERROR.
 */
public class PatchFrame {
    static final String COMPANION = "loliland.launcher.app.obf.iIiO00OLaNd$I1O1I1LaNd";
    static final String METHOD = "OOOIilanD"; // = LauncherFrame.Companion.start()

    public static void main(String[] a) throws Exception {
        String in = a[0], out = a[1];
        ClassPool pool = ClassPool.getDefault();
        pool.insertClassPath(in);

        CtClass cc;
        CtMethod m;
        try {
            cc = pool.get(COMPANION);
            if (cc.isFrozen()) cc.defrost();
            m = cc.getDeclaredMethod(METHOD);
        } catch (NotFoundException e) {
            System.err.println(
                "\n[PatchFrame] FAILED: could not find " + COMPANION + "." + METHOD + "().\n" +
                "This jar's obfuscation likely changed (new LoliLand launcher version).\n" +
                "Re-locate LauncherFrame's Companion 'start()' method and update\n" +
                "COMPANION/METHOD in patch/PatchFrame.java. Cause: " + e.getMessage());
            System.exit(2);
            return; // unreachable; satisfies definite-assignment
        }
        // getMainFrame() is the no-arg getter I1O1I1LaNd() returning CompletableFuture.
        m.setBody("{ $0.I1O1I1LaNd().complete((Object)null); }");
        byte[] patched = cc.toBytecode();
        String entry = COMPANION.replace('.', '/') + ".class";

        // Rewrite the jar, swapping only the patched class entry.
        try (JarFile jf = new JarFile(in);
             JarOutputStream jos = new JarOutputStream(new FileOutputStream(out))) {
            Enumeration<JarEntry> en = jf.entries();
            byte[] buf = new byte[8192];
            while (en.hasMoreElements()) {
                JarEntry e = en.nextElement();
                if (e.getName().equals("META-INF/INDEX.LIST")) continue; // stale after rewrite
                jos.putNextEntry(new JarEntry(e.getName()));
                if (e.getName().equals(entry)) {
                    jos.write(patched);
                } else if (!e.isDirectory()) {
                    try (InputStream is = jf.getInputStream(e)) {
                        int n; while ((n = is.read(buf)) > 0) jos.write(buf, 0, n);
                    }
                }
                jos.closeEntry();
            }
        }
        System.out.println("Patched " + entry + " (" + patched.length + " bytes) -> " + out);
    }
}
