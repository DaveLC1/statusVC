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

public final class CameraHookManager {
    private static final String TAG = "BlackBoxVCam";
    private static final AtomicBoolean INITIALIZED = new AtomicBoolean(false);
    private static volatile Context sAppContext;

    private CameraHookManager() {}

    public static void init(Context context) {
        if (context == null) return;
        sAppContext = context.getApplicationContext();
        if (!INITIALIZED.compareAndSet(false, true)) {
            return;
        }
        VirtualCameraConfig.Snapshot snap = VirtualCameraConfig.snapshot(sAppContext);
        Log.i(TAG, "CameraHookManager ready (ClassInvocationStub/Surface mode): pkg="
                + sAppContext.getPackageName()
                + " enabled=" + snap.enabled
                + " target=" + snap.targetPackage
                + " useImage=" + snap.useImage);
    }

    public static Context getContext() {
        return sAppContext;
    }

    private static boolean shouldIntercept(Context ctx) {
        if (ctx == null) return false;
        String pkg = ctx.getPackageName();
        VirtualCameraConfig.Snapshot snap = VirtualCameraConfig.snapshot(ctx);
        if (!snap.enabled) return false;
        if ("top.niunaijun.blackbox".equals(pkg) && "*".equals(snap.targetPackage)) {
            return false;
        }
        return "*".equals(snap.targetPackage) || snap.targetPackage.equals(pkg);
    }

    public static void onPreviewSurfaceReady(Surface surface, int width, int height) {
        Context ctx = sAppContext;
        if (!shouldIntercept(ctx) || surface == null || !surface.isValid()) return;
        int w = width > 0 ? width : 1280;
        int h = height > 0 ? height : 720;
        Log.i(TAG, "Injecting into Surface@" + System.identityHashCode(surface) + " " + w + "x" + h);
        SurfaceInjector.attachToSurface(ctx, surface, w, h);
    }

    public static void onPreviewTextureReady(SurfaceTexture texture, int width, int height) {
        Context ctx = sAppContext;
        if (!shouldIntercept(ctx) || texture == null) return;
        int w = width > 0 ? width : 1280;
        int h = height > 0 ? height : 720;
        Log.i(TAG, "Injecting into SurfaceTexture@" + System.identityHashCode(texture) + " " + w + "x" + h);
        SurfaceInjector.attachToSurfaceTexture(ctx, texture, w, h);
    }

    public static void interceptCamera2Outputs(List<?> outputs) {
        if (outputs == null) return;
        for (Object item : outputs) {
            if (item instanceof Surface) {
                onPreviewSurfaceReady((Surface) item, 1280, 720);
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && item instanceof OutputConfiguration) {
                Surface s = ((OutputConfiguration) item).getSurface();
                if (s != null) onPreviewSurfaceReady(s, 1280, 720);
            }
        }
    }

    public static void interceptSessionConfig(Object sessionConfig) {
        if (sessionConfig == null) return;
        try {
            Method m = sessionConfig.getClass().getDeclaredMethod("getOutputConfigurations");
            Object res = m.invoke(sessionConfig);
            if (res instanceof List<?>) interceptCamera2Outputs((List<?>) res);
        } catch (Throwable ignored) {}
    }

    public static void interceptCamera1Holder(SurfaceHolder holder) {
        if (holder == null) return;
        int w = holder.getSurfaceFrame() != null ? holder.getSurfaceFrame().width() : 1280;
        int h = holder.getSurfaceFrame() != null ? holder.getSurfaceFrame().height() : 720;
        onPreviewSurfaceReady(holder.getSurface(), w, h);
    }

    public static void interceptImageReader(ImageReader reader) {
        if (reader == null) return;
        try {
            onPreviewSurfaceReady(reader.getSurface(), reader.getWidth(), reader.getHeight());
        } catch (Throwable ignored) {}
    }

    public static void onCameraDeviceSessionCall(CameraDevice device, Object outputsArg, Handler handler) {
        if (outputsArg instanceof List<?>) {
            interceptCamera2Outputs((List<?>) outputsArg);
        } else if (outputsArg != null) {
            interceptSessionConfig(outputsArg);
        }
    }

    public static void onCaptureSessionCreated(CameraCaptureSession session) {
        if (session == null) return;
        try {
            onPreviewSurfaceReady(session.getInputSurface(), 1280, 720);
        } catch (Throwable ignored) {}
    }
}
