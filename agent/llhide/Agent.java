package llhide;

import java.awt.AWTEvent;
import java.awt.Dimension;
import java.awt.Toolkit;
import java.awt.Window;
import java.awt.event.AWTEventListener;
import java.awt.event.WindowEvent;
import java.lang.instrument.Instrumentation;

/**
 * Keeps the LoliLand launcher's Swing frame alive (the launcher aborts if the
 * window can't be created) but moves it far off-screen and shrinks it so the
 * user never sees the empty/black CEF window. The real UI is shown by the
 * native WKWebView app instead. Attached only to the launcher JVM via
 * -javaagent, so the game process (its own JVM/window) is unaffected.
 */
public class Agent {
    private static final int OFF = -32000;

    public static void premain(String args, Instrumentation inst) {
        Toolkit.getDefaultToolkit().addAWTEventListener(new AWTEventListener() {
            @Override public void eventDispatched(AWTEvent event) {
                if (!(event instanceof WindowEvent)) return;
                WindowEvent we = (WindowEvent) event;
                int id = we.getID();
                if (id == WindowEvent.WINDOW_OPENED
                        || id == WindowEvent.WINDOW_ACTIVATED
                        || id == WindowEvent.WINDOW_GAINED_FOCUS
                        || id == WindowEvent.WINDOW_STATE_CHANGED) {
                    hide(we.getWindow());
                }
            }
        }, AWTEvent.WINDOW_EVENT_MASK | AWTEvent.WINDOW_FOCUS_EVENT_MASK
                | AWTEvent.WINDOW_STATE_EVENT_MASK);
    }

    private static void hide(Window w) {
        if (w == null) return;
        try { w.setLocation(OFF, OFF); } catch (Throwable ignored) {}
        try { w.setSize(new Dimension(1, 1)); } catch (Throwable ignored) {}
        try { w.setMinimumSize(new Dimension(1, 1)); } catch (Throwable ignored) {}
        try { w.toBack(); } catch (Throwable ignored) {}
    }
}
