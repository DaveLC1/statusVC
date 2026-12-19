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
import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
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
        if (!INITIALIZED.compareAndSet(false, true)) return;
        VirtualCameraConfig.Snapshot snap = VirtualCameraConfig.snapshot(sAppContext);
        Log.i(TAG, "init pkg=" + sAppContext.getPackageName() + " enabled=" + snap.enabled + " target=" + snap.targetPackage);
        if (!snap.enabled) return;
        installArtMethodHooks();
    }

    public static Context getContext() { return sAppContext; }

    private static boolean shouldIntercept(Context ctx) {
        if (ctx == null) return false;
        VirtualCameraConfig.Snapshot snap = VirtualCameraConfig.snapshot(ctx);
        if (!snap.enabled) return false;
        String pkg = ctx.getPackageName();
        if ("top.niunaijun.blackbox".equals(pkg) && "*".equals(snap.targetPackage)) return false;
        return "*".equals(snap.targetPackage) || snap.targetPackage.equals(pkg);
    }

    public static void onPreviewSurfaceReady(Surface surface, int width, int height) {
        Context ctx = sAppContext;
        if (!shouldIntercept(ctx) || surface == null) return;
        SurfaceInjector.attachToSurface(ctx, surface, width > 0 ? width : 1280, height > 0 ? height : 720);
    }

    public static void onPreviewTextureReady(SurfaceTexture texture, int width, int height) {
        Context ctx = sAppContext;
        if (!shouldIntercept(ctx) || texture == null) return;
        SurfaceInjector.attachToSurfaceTexture(ctx, texture, width > 0 ? width : 1280, height > 0 ? height : 720);
    }

    private static void installArtMethodHooks() {
        try {
            Class<?> hookCls = Class.forName("top.niunaijun.jnihook.Hook");
            Method hookMethod = null;
            for (Method m : hookCls.getDeclaredMethods()) {
                if ("hook".equals(m.getName()) && m.getParameterCount() >= 2) {
                    if (hookMethod == null || m.getParameterCount() > hookMethod.getParameterCount()) hookMethod = m;
                }
            }
            if (hookMethod == null) return;
            hookMethodSafe(hookMethod, CameraDevice.class, "createCaptureSession", new Class<?>[]{List.class, CameraCaptureSession.StateCallback.class, Handler.class}, "afterCamera2CreateSession");
            hookMethodSafe(hookMethod, CameraDevice.class, "createCaptureSessionByOutputConfigurations", new Class<?>[]{List.class, CameraCaptureSession.StateCallback.class, Handler.class}, "afterCamera2CreateSession");
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                try {
                    Class<?> cfgCls = Class.forName("android.hardware.camera2.params.SessionConfiguration");
                    hookMethodSafe(hookMethod, CameraDevice.class, "createCaptureSession", new Class<?>[]{cfgCls}, "afterCamera2SessionConfig");
                } catch (Throwable ignored) {}
            }
            @SuppressWarnings("deprecation") Class<?> cam1 = android.hardware.Camera.class;
            hookMethodSafe(hookMethod, cam1, "setPreviewDisplay", new Class<?>[]{SurfaceHolder.class}, "afterCamera1PreviewDisplay");
            hookMethodSafe(hookMethod, cam1, "setPreviewTexture", new Class<?>[]{SurfaceTexture.class}, "afterCamera1PreviewTexture");
            hookMethodSafe(hookMethod, ImageReader.class, "getSurface", new Class<?>[]{}, "afterImageReaderGetSurface");
        } catch (Throwable t) {
            Log.e(TAG, "installArtMethodHooks failed", t);
        }
    }

    private static void hookMethodSafe(Method hookMethod, Class<?> owner, String name, Class<?>[] params, String cbName) {
        try {
            Method target = owner.getDeclaredMethod(name, params);
            Method callback = CameraHookManager.class.getDeclaredMethod(cbName, Object.class, Object[].class);
            Class<?>[] sig = hookMethod.getParameterTypes();
            Object[] args = new Object[sig.length];
            args[0] = target;
            for (int i = 1; i < sig.length; i++) {
                Class<?> p = sig[i];
                if (p == boolean.class || p == Boolean.class) args[i] = Boolean.TRUE;
                else if (p.isInterface()) args[i] = Proxy.newProxyInstance(p.getClassLoader(), new Class<?>[]{p}, new InvocationHandler() {
                    @Override public Object invoke(Object proxy, Method method, Object[] mArgs) throws Throwable { callback.invoke(null, null, mArgs); return null; }
                });
                else args[i] = callback;
            }
            hookMethod.invoke(null, args);
            Log.i(TAG, "Installed hook: " + owner.getSimpleName() + "#" + name);
        } catch (Throwable t) {
            Log.w(TAG, "Hook skipped " + owner.getSimpleName() + "#" + name + ": " + t.getMessage());
        }
    }

    public static void afterCamera2CreateSession(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || !(args[0] instanceof List<?>)) return;
        for (Object item : (List<?>) args[0]) {
            if (item instanceof Surface && ((Surface) item).isValid()) { onPreviewSurfaceReady((Surface) item, 1280, 720); break; }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && item instanceof OutputConfiguration) {
                Surface s = ((OutputConfiguration) item).getSurface();
                if (s != null && s.isValid()) { onPreviewSurfaceReady(s, 1280, 720); break; }
            }
        }
    }

    public static void afterCamera2SessionConfig(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || args[0] == null) return;
        try {
            Object res = args[0].getClass().getDeclaredMethod("getOutputConfigurations").invoke(args[0]);
            if (res instanceof List<?>) {
                for (Object cfg : (List<?>) res) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && cfg instanceof OutputConfiguration) {
                        Surface s = ((OutputConfiguration) cfg).getSurface();
                        if (s != null && s.isValid()) { onPreviewSurfaceReady(s, 1280, 720); break; }
                    }
                }
            }
        } catch (Throwable ignored) {}
    }

    public static void afterCamera1PreviewDisplay(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || !(args[0] instanceof SurfaceHolder)) return;
        SurfaceHolder h = (SurfaceHolder) args[0];
        if (h.getSurface() != null && h.getSurface().isValid()) onPreviewSurfaceReady(h.getSurface(), h.getSurfaceFrame().width(), h.getSurfaceFrame().height());
    }

    public static void afterCamera1PreviewTexture(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || !(args[0] instanceof SurfaceTexture)) return;
        onPreviewTextureReady((SurfaceTexture) args[0], 1280, 720);
    }

    public static void afterImageReaderGetSurface(Object receiver, Object[] args) {
        if (!(receiver instanceof ImageReader)) return;
        ImageReader ir = (ImageReader) receiver;
        try { if (ir.getSurface() != null && ir.getSurface().isValid()) onPreviewSurfaceReady(ir.getSurface(), ir.getWidth(), ir.getHeight()); } catch (Throwable ignored) {}
    }
}
