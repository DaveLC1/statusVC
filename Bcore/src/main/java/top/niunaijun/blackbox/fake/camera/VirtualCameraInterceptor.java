package top.niunaijun.blackbox.fake.camera;

import android.content.Context;
import android.graphics.SurfaceTexture;
import android.hardware.camera2.CameraCaptureSession;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.params.OutputConfiguration;
import android.media.ImageReader;
import android.os.Build;
import android.os.Handler;
import android.util.Log;
import android.view.Surface;
import android.view.SurfaceHolder;

import java.lang.reflect.Method;
import java.util.List;
import java.util.concurrent.atomic.AtomicBoolean;

public final class VirtualCameraInterceptor {
    private static final String TAG = "BlackBoxVCam";
    private static final AtomicBoolean INIT = new AtomicBoolean(false);
    private static volatile Context sContext;

    private VirtualCameraInterceptor() {}

    public static void init(Context ctx) {
        if (ctx == null) return;
        sContext = ctx.getApplicationContext();
        if (!INIT.compareAndSet(false, true)) return;
        VirtualCameraConfig.Snapshot snap = VirtualCameraConfig.snapshot(sContext);
        Log.i(TAG, "VCam init pkg=" + sContext.getPackageName() + " enabled=" + snap.enabled + " target=" + snap.targetPackage);
    }

    public static void feedSurface(Surface s, int w, int h) {
        Context ctx = sContext;
        if (ctx == null || s == null || !s.isValid()) return;
        if (!VirtualCameraConfig.shouldInterceptPackage(ctx, ctx.getPackageName())) return;
        SurfaceInjector.attachToSurface(ctx, s, w > 0 ? w : 1280, h > 0 ? h : 720);
    }

    public static void feedSurfaceTexture(SurfaceTexture t, int w, int h) {
        Context ctx = sContext;
        if (ctx == null || t == null) return;
        if (!VirtualCameraConfig.shouldInterceptPackage(ctx, ctx.getPackageName())) return;
        SurfaceInjector.attachToSurfaceTexture(ctx, t, w > 0 ? w : 1280, h > 0 ? h : 720);
    }

    public static void onCamera2Outputs(List<?> outputs) {
        if (outputs == null) return;
        for (Object o : outputs) {
            if (o instanceof Surface) feedSurface((Surface) o, 1280, 720);
            else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && o instanceof OutputConfiguration) {
                Surface s = ((OutputConfiguration) o).getSurface();
                if (s != null) feedSurface(s, 1280, 720);
            }
        }
    }

    public static void onSessionConfig(Object cfg) {
        if (cfg == null) return;
        try {
            Method m = cfg.getClass().getDeclaredMethod("getOutputConfigurations");
            Object res = m.invoke(cfg);
            if (res instanceof List<?>) onCamera2Outputs((List<?>) res);
        } catch (Throwable ignored) {}
    }

    public static void onCamera1Holder(SurfaceHolder h) {
        if (h == null) return;
        int w = h.getSurfaceFrame() != null ? h.getSurfaceFrame().width() : 1280;
        int hgt = h.getSurfaceFrame() != null ? h.getSurfaceFrame().height() : 720;
        feedSurface(h.getSurface(), w, hgt);
    }

    public static void onImageReader(ImageReader r) {
        if (r == null) return;
        try { feedSurface(r.getSurface(), r.getWidth(), r.getHeight()); } catch (Throwable ignored) {}
    }

    public static void onCameraDeviceSession(CameraDevice d, Object out, Handler h) {
        if (out instanceof List<?>) onCamera2Outputs((List<?>) out);
        else if (out != null) onSessionConfig(out);
    }

    public static void onCaptureSessionCreated(CameraCaptureSession s) {
        if (s == null) return;
        try { feedSurface(s.getInputSurface(), 1280, 720); } catch (Throwable ignored) {}
    }
}
