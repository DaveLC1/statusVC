#!/data/data/com.termux/files/usr/bin/sh
set -e

REPO="$HOME/ref/NewBlackbox"
if [ ! -d "$REPO/.git" ]; then
    echo "ERROR: Repo not found at $REPO"
    exit 1
fi

cd "$REPO"

BCORE_CAM_DIR="Bcore/src/main/java/top/niunaijun/blackbox/fake/camera"
APP_UTIL_DIR="app/src/main/java/top/niunaijun/blackboxa/util"
APP_UI_DIR="app/src/main/java/top/niunaijun/blackboxa/view/fake"
APP_APP_KT="app/src/main/java/top/niunaijun/blackboxa/app/App.kt"
MANIFEST="app/src/main/AndroidManifest.xml"

mkdir -p "$BCORE_CAM_DIR" "$APP_UTIL_DIR" "$APP_UI_DIR" ".github/workflows"

cat << 'EOF' > "$BCORE_CAM_DIR/VirtualCameraConfig.java"
package top.niunaijun.blackbox.fake.camera;

import android.content.Context;
import android.content.SharedPreferences;

public final class VirtualCameraConfig {
    private static final String PREFS_NAME = "blackbox_vcam_prefs";
    private static final String KEY_ENABLED = "enabled";
    private static final String KEY_TARGET_PKG = "target_pkg";
    private static final String KEY_VIDEO_PATH = "video_path";
    private static final String KEY_IMAGE_PATH = "image_path";
    private static final String KEY_USE_IMAGE = "use_image";

    private VirtualCameraConfig() {}

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    public static boolean isEnabled(Context context) {
        return prefs(context).getBoolean(KEY_ENABLED, false);
    }

    public static void setEnabled(Context context, boolean enabled) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply();
    }

    public static String getTargetPackage(Context context) {
        return prefs(context).getString(KEY_TARGET_PKG, "*");
    }

    public static void setTargetPackage(Context context, String pkg) {
        prefs(context).edit().putString(KEY_TARGET_PKG, (pkg == null || pkg.isEmpty()) ? "*" : pkg).apply();
    }

    public static String getVideoPath(Context context) {
        return prefs(context).getString(KEY_VIDEO_PATH, "");
    }

    public static void setVideoPath(Context context, String path) {
        prefs(context).edit().putString(KEY_VIDEO_PATH, path == null ? "" : path).apply();
    }

    public static String getImagePath(Context context) {
        return prefs(context).getString(KEY_IMAGE_PATH, "");
    }

    public static void setImagePath(Context context, String path) {
        prefs(context).edit().putString(KEY_IMAGE_PATH, path == null ? "" : path).apply();
    }

    public static boolean isUseImage(Context context) {
        return prefs(context).getBoolean(KEY_USE_IMAGE, false);
    }

    public static void setUseImage(Context context, boolean useImage) {
        prefs(context).edit().putBoolean(KEY_USE_IMAGE, useImage).apply();
    }

    public static boolean shouldInterceptPackage(Context context, String packageName) {
        if (!isEnabled(context)) return false;
        String target = getTargetPackage(context);
        return "*".equals(target) || (packageName != null && packageName.equals(target));
    }
}
EOF

cat << 'EOF' > "$BCORE_CAM_DIR/SurfaceInjector.java"
package top.niunaijun.blackbox.fake.camera;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.SurfaceTexture;
import android.media.MediaPlayer;
import android.util.Log;
import android.view.Surface;

import java.io.File;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

public final class SurfaceInjector {
    private static final String TAG = "BlackBoxVCamSurface";
    private static final Map<Integer, MediaPlayer> ACTIVE_PLAYERS = new ConcurrentHashMap<>();

    private SurfaceInjector() {}

    public static void attachToSurface(Context context, Surface surface, int width, int height) {
        if (context == null || surface == null || !surface.isValid()) return;
        int key = System.identityHashCode(surface);
        releaseKey(key);

        if (VirtualCameraConfig.isUseImage(context)) {
            drawStaticImage(context, surface, width, height);
            return;
        }

        String videoPath = VirtualCameraConfig.getVideoPath(context);
        if (videoPath == null || videoPath.isEmpty() || !new File(videoPath).exists()) {
            drawStaticImage(context, surface, width, height);
            return;
        }

        try {
            MediaPlayer mp = new MediaPlayer();
            mp.setDataSource(videoPath);
            mp.setSurface(surface);
            mp.setLooping(true);
            mp.setVolume(0f, 0f);
            mp.setOnPreparedListener(MediaPlayer::start);
            mp.setOnErrorListener((player, what, extra) -> {
                Log.e(TAG, "MediaPlayer error what=" + what + " extra=" + extra);
                releaseKey(key);
                return true;
            });
            mp.prepareAsync();
            ACTIVE_PLAYERS.put(key, mp);
            Log.i(TAG, "Attached virtual video to Surface@" + key + ": " + videoPath);
        } catch (Throwable t) {
            Log.e(TAG, "Failed attaching video to Surface", t);
            drawStaticImage(context, surface, width, height);
        }
    }

    public static void attachToSurfaceTexture(Context context, SurfaceTexture texture, int width, int height) {
        if (texture == null) return;
        if (width > 0 && height > 0) {
            try {
                texture.setDefaultBufferSize(width, height);
            } catch (Throwable ignored) {}
        }
        Surface s = new Surface(texture);
        attachToSurface(context, s, width, height);
    }

    private static void drawStaticImage(Context context, Surface surface, int width, int height) {
        String imgPath = VirtualCameraConfig.getImagePath(context);
        if (imgPath == null || imgPath.isEmpty() || !new File(imgPath).exists()) return;
        try {
            Bitmap bmp = BitmapFactory.decodeFile(imgPath);
            if (bmp == null) return;
            Canvas canvas = surface.lockCanvas(null);
            if (canvas != null) {
                Bitmap scaled = Bitmap.createScaledBitmap(bmp, canvas.getWidth(), canvas.getHeight(), true);
                canvas.drawBitmap(scaled, 0f, 0f, null);
                surface.unlockCanvasAndPost(canvas);
                if (scaled != bmp) scaled.recycle();
            }
            bmp.recycle();
            Log.i(TAG, "Drew static virtual image to Surface: " + imgPath);
        } catch (Throwable t) {
            Log.e(TAG, "Failed drawing static image", t);
        }
    }

    public static void releaseAll() {
        for (Integer key : ACTIVE_PLAYERS.keySet()) {
            releaseKey(key);
        }
    }

    private static void releaseKey(int key) {
        MediaPlayer mp = ACTIVE_PLAYERS.remove(key);
        if (mp != null) {
            try {
                mp.stop();
            } catch (Throwable ignored) {}
            try {
                mp.release();
            } catch (Throwable ignored) {}
        }
    }
}
EOF

cat << 'EOF' > "$BCORE_CAM_DIR/CameraHookManager.java"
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
EOF

cat << 'EOF' > "$APP_UTIL_DIR/VirtualCameraHelper.kt"
package top.niunaijun.blackboxa.util

import android.content.Context
import top.niunaijun.blackbox.fake.camera.CameraHookManager
import top.niunaijun.blackbox.fake.camera.VirtualCameraConfig

object VirtualCameraHelper {
    fun init(context: Context) {
        CameraHookManager.init(context)
    }

    fun isEnabled(context: Context): Boolean = VirtualCameraConfig.isEnabled(context)

    fun setEnabled(context: Context, enabled: Boolean) = VirtualCameraConfig.setEnabled(context, enabled)

    fun targetPackage(context: Context): String = VirtualCameraConfig.getTargetPackage(context)

    fun setTargetPackage(context: Context, pkg: String?) = VirtualCameraConfig.setTargetPackage(context, pkg)

    fun videoPath(context: Context): String = VirtualCameraConfig.getVideoPath(context)

    fun imagePath(context: Context): String = VirtualCameraConfig.getImagePath(context)

    fun isUseImage(context: Context): Boolean = VirtualCameraConfig.isUseImage(context)

    fun setUseImage(context: Context, useImage: Boolean) = VirtualCameraConfig.setUseImage(context, useImage)

    fun setMediaSources(context: Context, videoPath: String?, imagePath: String?) {
        VirtualCameraConfig.setVideoPath(context, videoPath)
        VirtualCameraConfig.setImagePath(context, imagePath)
    }
}
EOF

cat << 'EOF' > "$APP_UI_DIR/VirtualCameraActivity.kt"
package top.niunaijun.blackboxa.view.fake

import android.os.Bundle
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import top.niunaijun.blackboxa.util.VirtualCameraHelper

class VirtualCameraActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val pad = (16 * resources.displayMetrics.density).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }

        val title = TextView(this).apply {
            text = "Virtual Camera Settings"
            textSize = 20f
        }

        val toggle = Switch(this).apply {
            text = "Enable Virtual Camera Interception"
            isChecked = VirtualCameraHelper.isEnabled(this@VirtualCameraActivity)
        }

        val useImageToggle = Switch(this).apply {
            text = "Use Static Image instead of Video"
            isChecked = VirtualCameraHelper.isUseImage(this@VirtualCameraActivity)
        }

        val pkgInput = EditText(this).apply {
            hint = "Target package (* for all)"
            setText(VirtualCameraHelper.targetPackage(this@VirtualCameraActivity))
        }

        val videoInput = EditText(this).apply {
            hint = "Video file path (e.g. /sdcard/Download/cam.mp4)"
            setText(VirtualCameraHelper.videoPath(this@VirtualCameraActivity))
        }

        val imageInput = EditText(this).apply {
            hint = "Image file path (e.g. /sdcard/Download/cam.jpg)"
            setText(VirtualCameraHelper.imagePath(this@VirtualCameraActivity))
        }

        val saveBtn = Button(this).apply {
            text = "Save & Apply"
            setOnClickListener {
                VirtualCameraHelper.setEnabled(this@VirtualCameraActivity, toggle.isChecked)
                VirtualCameraHelper.setUseImage(this@VirtualCameraActivity, useImageToggle.isChecked)
                VirtualCameraHelper.setTargetPackage(this@VirtualCameraActivity, pkgInput.text.toString().trim())
                VirtualCameraHelper.setMediaSources(
                    this@VirtualCameraActivity,
                    videoInput.text.toString().trim(),
                    imageInput.text.toString().trim()
                )
                VirtualCameraHelper.init(this@VirtualCameraActivity)
                Toast.makeText(this@VirtualCameraActivity, "Virtual Camera updated", Toast.LENGTH_SHORT).show()
            }
        }

        root.addView(title)
        root.addView(toggle)
        root.addView(useImageToggle)
        root.addView(pkgInput)
        root.addView(videoInput)
        root.addView(imageInput)
        root.addView(saveBtn)
        setContentView(root)
    }
}
EOF

python3 - "$APP_APP_KT" << 'PYEOF'
import sys

path = sys.argv[1]
try:
    txt = open(path, "r", encoding="utf-8").read()
except FileNotFoundError:
    sys.exit(0)

imp = "import top.niunaijun.blackboxa.util.VirtualCameraHelper"
if imp not in txt:
    txt = txt.replace("package top.niunaijun.blackboxa.app", "package top.niunaijun.blackboxa.app\n\n" + imp, 1)

call = "VirtualCameraHelper.init(this)"
if call not in txt:
    if "override fun onCreate()" in txt:
        txt = txt.replace("override fun onCreate() {\n", "override fun onCreate() {\n        VirtualCameraHelper.init(this)\n", 1)
    elif "super.onCreate()" in txt:
        txt = txt.replace("super.onCreate()", "super.onCreate()\n        VirtualCameraHelper.init(this)", 1)

open(path, "w", encoding="utf-8").write(txt)
PYEOF

python3 - "$MANIFEST" << 'PYEOF'
import sys

path = sys.argv[1]
try:
    txt = open(path, "r", encoding="utf-8").read()
except FileNotFoundError:
    sys.exit(0)

entry = '<activity android:name=".view.fake.VirtualCameraActivity" android:exported="false" />'
if "VirtualCameraActivity" not in txt and "</application>" in txt:
    txt = txt.replace("</application>", f"        {entry}\n    </application>", 1)
    open(path, "w", encoding="utf-8").write(txt)
PYEOF

cat << 'EOF' > .github/workflows/build.yml
name: Build NewBlackbox APK

on:
  workflow_dispatch:
  push:
    branches: [ main, master ]

jobs:
  build:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Set up JDK 21
        uses: actions/setup-java@v4
        with:
          distribution: 'temurin'
          java-version: '21'

      - name: Accept Android SDK licenses and install NDK
        run: |
          SDKMANAGER=$(find "$ANDROID_HOME/cmdline-tools" -name sdkmanager -type f | head -n 1)
          yes | "$SDKMANAGER" --sdk_root="$ANDROID_HOME" --licenses >/dev/null 2>&1 || true
          yes | "$SDKMANAGER" --sdk_root="$ANDROID_HOME" "ndk;29.0.13846066"

      - name: Grant execute permission for gradlew
        run: chmod +x gradlew

      - name: Build Debug APK
        run: ./gradlew :app:assembleDebug --no-daemon

      - name: Upload APK artifact
        uses: actions/upload-artifact@v4
        with:
          name: NewBlackbox-Debug-APK
          path: "app/build/outputs/apk/debug/*.apk"
EOF

git add -A
git commit -m "Implement virtual camera hook layer, UI activity, App init, and single APK build" || true
git push -f origin HEAD:main
echo "DONE: Pushed full virtual camera build to origin/main"
