package top.niunaijun.blackbox.fake.camera;

import android.content.Context;
import android.graphics.SurfaceTexture;
import android.hardware.camera2.CameraCaptureSession;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.params.OutputConfiguration;
import android.os.Build;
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

        boolean enabled = VirtualCameraConfig.isEnabled(sAppContext);
        String target = VirtualCameraConfig.getTargetPackage(sAppContext);
        String video = VirtualCameraConfig.getVideoPath(sAppContext);
        String image = VirtualCameraConfig.getImagePath(sAppContext);
        Log.i(TAG, "CameraHookManager init: enabled=" + enabled + " target=" + target + " video=" + video + " image=" + image);

        if (!enabled) {
            return;
        }

        installArtMethodHooks();
    }

    public static Context getContext() {
        return sAppContext;
    }

    public static void onPreviewSurfaceReady(Surface surface, int width, int height) {
        Context ctx = sAppContext;
        if (ctx == null || !VirtualCameraConfig.shouldInterceptPackage(ctx, ctx.getPackageName())) return;
        SurfaceInjector.attachToSurface(ctx, surface, width, height);
    }

    public static void onPreviewTextureReady(SurfaceTexture texture, int width, int height) {
        Context ctx = sAppContext;
        if (ctx == null || !VirtualCameraConfig.shouldInterceptPackage(ctx, ctx.getPackageName())) return;
        SurfaceInjector.attachToSurfaceTexture(ctx, texture, width, height);
    }

    private static void installArtMethodHooks() {
        try {
            Class<?> hookCls = Class.forName("top.niunaijun.jnihook.Hook");
            Method hookMethod = findHookMethod(hookCls);
            if (hookMethod == null) {
                Log.w(TAG, "JniHook.Hook method signature not found; fallback surface hooks active");
                return;
            }

            try {
                Method target = CameraDevice.class.getDeclaredMethod(
                        "createCaptureSession",
                        List.class,
                        CameraCaptureSession.StateCallback.class,
                        android.os.Handler.class
                );
                Method callback = CameraHookManager.class.getDeclaredMethod(
                        "afterCamera2CreateSession",
                        Object.class,
                        Object[].class
                );
                hookMethod.invoke(null, target, callback, true);
                Log.i(TAG, "Installed Camera2 createCaptureSession hook");
            } catch (Throwable t) {
                Log.w(TAG, "Camera2 createCaptureSession hook skipped: " + t.getMessage());
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                try {
                    Class<?> cfgCls = Class.forName("android.hardware.camera2.params.SessionConfiguration");
                    Method target = CameraDevice.class.getDeclaredMethod("createCaptureSession", cfgCls);
                    Method callback = CameraHookManager.class.getDeclaredMethod(
                            "afterCamera2SessionConfig",
                            Object.class,
                            Object[].class
                    );
                    hookMethod.invoke(null, target, callback, true);
                    Log.i(TAG, "Installed Camera2 SessionConfiguration hook");
                } catch (Throwable t) {
                    Log.w(TAG, "Camera2 SessionConfiguration hook skipped: " + t.getMessage());
                }
            }

            try {
                @SuppressWarnings("deprecation")
                Class<?> cam1 = android.hardware.Camera.class;
                Method target = cam1.getDeclaredMethod("setPreviewDisplay", SurfaceHolder.class);
                Method callback = CameraHookManager.class.getDeclaredMethod(
                        "afterCamera1PreviewDisplay",
                        Object.class,
                        Object[].class
                );
                hookMethod.invoke(null, target, callback, true);
                Log.i(TAG, "Installed Camera1 setPreviewDisplay hook");
            } catch (Throwable t) {
                Log.w(TAG, "Camera1 setPreviewDisplay hook skipped: " + t.getMessage());
            }

            try {
                @SuppressWarnings("deprecation")
                Class<?> cam1 = android.hardware.Camera.class;
                Method target = cam1.getDeclaredMethod("setPreviewTexture", SurfaceTexture.class);
                Method callback = CameraHookManager.class.getDeclaredMethod(
                        "afterCamera1PreviewTexture",
                        Object.class,
                        Object[].class
                );
                hookMethod.invoke(null, target, callback, true);
                Log.i(TAG, "Installed Camera1 setPreviewTexture hook");
            } catch (Throwable t) {
                Log.w(TAG, "Camera1 setPreviewTexture hook skipped: " + t.getMessage());
            }
        } catch (ClassNotFoundException e) {
            Log.w(TAG, "JniHook class not present in classpath");
        } catch (Throwable t) {
            Log.e(TAG, "installArtMethodHooks failed", t);
        }
    }

    private static Method findHookMethod(Class<?> hookCls) {
        for (Method m : hookCls.getDeclaredMethods()) {
            if ("hook".equals(m.getName()) && m.getParameterCount() == 3) {
                return m;
            }
        }
        return null;
    }

    public static void afterCamera2CreateSession(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || !(args[0] instanceof List<?>)) return;
        List<?> outputs = (List<?>) args[0];
        for (Object item : outputs) {
            if (item instanceof Surface) {
                onPreviewSurfaceReady((Surface) item, 1280, 720);
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && item instanceof OutputConfiguration) {
                Surface s = ((OutputConfiguration) item).getSurface();
                if (s != null) onPreviewSurfaceReady(s, 1280, 720);
            }
        }
    }

    public static void afterCamera2SessionConfig(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || args[0] == null) return;
        try {
            Method getOutputs = args[0].getClass().getDeclaredMethod("getOutputConfigurations");
            Object res = getOutputs.invoke(args[0]);
            if (res instanceof List<?>) {
                for (Object cfg : (List<?>) res) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && cfg instanceof OutputConfiguration) {
                        Surface s = ((OutputConfiguration) cfg).getSurface();
                        if (s != null) onPreviewSurfaceReady(s, 1280, 720);
                    }
                }
            }
        } catch (Throwable ignored) {}
    }

    public static void afterCamera1PreviewDisplay(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || !(args[0] instanceof SurfaceHolder)) return;
        SurfaceHolder holder = (SurfaceHolder) args[0];
        Surface s = holder.getSurface();
        if (s != null) {
            onPreviewSurfaceReady(s, holder.getSurfaceFrame().width(), holder.getSurfaceFrame().height());
        }
    }

    public static void afterCamera1PreviewTexture(Object receiver, Object[] args) {
        if (args == null || args.length == 0 || !(args[0] instanceof SurfaceTexture)) return;
        onPreviewTextureReady((SurfaceTexture) args[0], 1280, 720);
    }
}
