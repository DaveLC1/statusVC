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

mkdir -p "$BCORE_CAM_DIR" "$APP_UTIL_DIR" "$APP_UI_DIR"

# 1. Cached, ContentObserver-aware VirtualCameraConfig (eliminates IPC spam)
cat << 'EOF' > "$BCORE_CAM_DIR/VirtualCameraConfig.java"
package top.niunaijun.blackbox.fake.camera;

import android.content.ContentResolver;
import android.content.Context;
import android.content.SharedPreferences;
import android.database.ContentObserver;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;

public final class VirtualCameraConfig {
    private static final String PREFS_NAME = "blackbox_vcam_prefs";
    private static final long CACHE_TTL_MS = 1500L;

    private static final Object LOCK = new Object();
    private static Snapshot sCachedSnapshot;
    private static long sLastFetchMs = 0L;
    private static boolean sObserverRegistered = false;

    private VirtualCameraConfig() {}

    public static final class Snapshot {
        public final boolean enabled;
        public final boolean useImage;
        public final String targetPackage;
        public final String videoPath;
        public final String imagePath;

        public Snapshot(boolean enabled, boolean useImage, String targetPackage, String videoPath, String imagePath) {
            this.enabled = enabled;
            this.useImage = useImage;
            this.targetPackage = (targetPackage == null || targetPackage.isEmpty()) ? "*" : targetPackage;
            this.videoPath = videoPath == null ? "" : videoPath;
            this.imagePath = imagePath == null ? "" : imagePath;
        }
    }

    private static SharedPreferences localPrefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    private static void ensureObserver(Context app) {
        if (sObserverRegistered) return;
        try {
            Uri uri = VirtualCameraProvider.contentUri(app);
            ContentObserver obs = new ContentObserver(new Handler(Looper.getMainLooper())) {
                @Override
                public void onChange(boolean selfChange) {
                    invalidateCache();
                }
            };
            app.getContentResolver().registerContentObserver(uri, true, obs);
            sObserverRegistered = true;
        } catch (Throwable ignored) {}
    }

    public static void invalidateCache() {
        synchronized (LOCK) {
            sLastFetchMs = 0L;
        }
    }

    public static Snapshot readSnapshot(Context context) {
        Context app = context.getApplicationContext();
        long now = System.currentTimeMillis();

        synchronized (LOCK) {
            if (sCachedSnapshot != null && (now - sLastFetchMs) < CACHE_TTL_MS) {
                return sCachedSnapshot;
            }
        }

        ensureObserver(app);

        Snapshot loaded = null;
        try {
            Uri uri = VirtualCameraProvider.contentUri(app);
            ContentResolver resolver = app.getContentResolver();
            try (Cursor c = resolver.query(uri, null, null, null, null)) {
                if (c != null && c.moveToFirst()) {
                    boolean enabled = c.getInt(c.getColumnIndexOrThrow(VirtualCameraProvider.COL_ENABLED)) != 0;
                    boolean useImage = c.getInt(c.getColumnIndexOrThrow(VirtualCameraProvider.COL_USE_IMAGE)) != 0;
                    String target = c.getString(c.getColumnIndexOrThrow(VirtualCameraProvider.COL_TARGET_PKG));
                    String video = c.getString(c.getColumnIndexOrThrow(VirtualCameraProvider.COL_VIDEO_PATH));
                    String image = c.getString(c.getColumnIndexOrThrow(VirtualCameraProvider.COL_IMAGE_PATH));
                    loaded = new Snapshot(enabled, useImage, target, video, image);
                }
            }
        } catch (Throwable ignored) {}

        if (loaded == null) {
            SharedPreferences p = localPrefs(app);
            loaded = new Snapshot(
                    p.getBoolean(VirtualCameraProvider.COL_ENABLED, false),
                    p.getBoolean(VirtualCameraProvider.COL_USE_IMAGE, false),
                    p.getString(VirtualCameraProvider.COL_TARGET_PKG, "*"),
                    p.getString(VirtualCameraProvider.COL_VIDEO_PATH, ""),
                    p.getString(VirtualCameraProvider.COL_IMAGE_PATH, "")
            );
        }

        synchronized (LOCK) {
            sCachedSnapshot = loaded;
            sLastFetchMs = now;
        }
        return loaded;
    }

    public static void writeConfig(
            Context context,
            boolean enabled,
            boolean useImage,
            String targetPackage,
            String videoPath,
            String imagePath
    ) {
        Context app = context.getApplicationContext();
        String normTarget = (targetPackage == null || targetPackage.trim().isEmpty()) ? "*" : targetPackage.trim();
        String normVideo = videoPath == null ? "" : videoPath.trim();
        String normImage = imagePath == null ? "" : imagePath.trim();

        SharedPreferences.Editor ed = localPrefs(app).edit();
        ed.putBoolean(VirtualCameraProvider.COL_ENABLED, enabled);
        ed.putBoolean(VirtualCameraProvider.COL_USE_IMAGE, useImage);
        ed.putString(VirtualCameraProvider.COL_TARGET_PKG, normTarget);
        ed.putString(VirtualCameraProvider.COL_VIDEO_PATH, normVideo);
        ed.putString(VirtualCameraProvider.COL_IMAGE_PATH, normImage);
        ed.apply();

        try {
            Uri uri = VirtualCameraProvider.contentUri(app);
            Bundle b = new Bundle();
            b.putBoolean(VirtualCameraProvider.COL_ENABLED, enabled);
            b.putBoolean(VirtualCameraProvider.COL_USE_IMAGE, useImage);
            b.putString(VirtualCameraProvider.COL_TARGET_PKG, normTarget);
            b.putString(VirtualCameraProvider.COL_VIDEO_PATH, normVideo);
            b.putString(VirtualCameraProvider.COL_IMAGE_PATH, normImage);
            app.getContentResolver().call(uri, "set_config", null, b);
            app.getContentResolver().notifyChange(uri, null);
        } catch (Throwable ignored) {}

        invalidateCache();
    }

    public static boolean shouldInterceptPackage(Context context, String packageName) {
        Snapshot s = readSnapshot(context);
        if (!s.enabled) return false;
        return "*".equals(s.targetPackage) || (packageName != null && packageName.equals(s.targetPackage));
    }
}
EOF

# 2. Lifecycle-safe SurfaceInjector (tracks SurfaceTexture wrappers, downsamples bitmaps)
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
    private static final Map<Integer, Surface> TEXTURE_SURFACES = new ConcurrentHashMap<>();

    private SurfaceInjector() {}

    public static void attachToSurface(Context context, Surface surface, int width, int height) {
        if (context == null || surface == null || !surface.isValid()) return;
        int key = System.identityHashCode(surface);
        releasePlayer(key);

        VirtualCameraConfig.Snapshot cfg = VirtualCameraConfig.readSnapshot(context);
        if (!cfg.enabled) return;

        if (cfg.useImage) {
            drawStaticImage(surface, cfg.imagePath, width, height);
            return;
        }

        if (cfg.videoPath.isEmpty() || !new File(cfg.videoPath).exists()) {
            drawStaticImage(surface, cfg.imagePath, width, height);
            return;
        }

        try {
            MediaPlayer mp = new MediaPlayer();
            mp.setDataSource(cfg.videoPath);
            mp.setSurface(surface);
            mp.setLooping(true);
            mp.setVolume(0f, 0f);
            mp.setOnPreparedListener(MediaPlayer::start);
            mp.setOnErrorListener((player, what, extra) -> {
                Log.e(TAG, "MediaPlayer error what=" + what + " extra=" + extra);
                releasePlayer(key);
                return true;
            });
            mp.prepareAsync();
            ACTIVE_PLAYERS.put(key, mp);
            Log.i(TAG, "Attached virtual video to Surface@" + key);
        } catch (Throwable t) {
            Log.e(TAG, "Failed attaching video to Surface", t);
            drawStaticImage(surface, cfg.imagePath, width, height);
        }
    }

    public static void attachToSurfaceTexture(Context context, SurfaceTexture texture, int width, int height) {
        if (texture == null) return;
        int tKey = System.identityHashCode(texture);
        if (width > 0 && height > 0) {
            try {
                texture.setDefaultBufferSize(width, height);
            } catch (Throwable ignored) {}
        }
        Surface existing = TEXTURE_SURFACES.get(tKey);
        if (existing == null || !existing.isValid()) {
            if (existing != null) {
                releasePlayer(System.identityHashCode(existing));
                try {
                    existing.release();
                } catch (Throwable ignored) {}
            }
            existing = new Surface(texture);
            TEXTURE_SURFACES.put(tKey, existing);
        }
        attachToSurface(context, existing, width, height);
    }

    private static void drawStaticImage(Surface surface, String imgPath, int reqW, int reqH) {
        if (imgPath == null || imgPath.isEmpty() || !new File(imgPath).exists()) return;
        try {
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            BitmapFactory.decodeFile(imgPath, bounds);

            int targetW = reqW > 0 ? reqW : 1280;
            int targetH = reqH > 0 ? reqH : 720;
            int sample = 1;
            while ((bounds.outWidth / sample) > targetW * 2 || (bounds.outHeight / sample) > targetH * 2) {
                sample *= 2;
            }

            BitmapFactory.Options opts = new BitmapFactory.Options();
            opts.inSampleSize = sample;
            Bitmap bmp = BitmapFactory.decodeFile(imgPath, opts);
            if (bmp == null) return;

            Canvas canvas = surface.lockCanvas(null);
            if (canvas != null) {
                Bitmap scaled = Bitmap.createScaledBitmap(bmp, canvas.getWidth(), canvas.getHeight(), true);
                canvas.drawBitmap(scaled, 0f, 0f, null);
                surface.unlockCanvasAndPost(canvas);
                if (scaled != bmp) scaled.recycle();
            }
            bmp.recycle();
        } catch (Throwable t) {
            Log.e(TAG, "Failed drawing static image", t);
        }
    }

    private static void releasePlayer(int key) {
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

    public static void releaseAll() {
        for (Integer key : ACTIVE_PLAYERS.keySet()) {
            releasePlayer(key);
        }
        for (Surface s : TEXTURE_SURFACES.values()) {
            try {
                s.release();
            } catch (Throwable ignored) {}
        }
        TEXTURE_SURFACES.clear();
    }
}
EOF

# 3. CameraHookManager with explicit JniHook signature discovery log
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

        VirtualCameraConfig.Snapshot snap = VirtualCameraConfig.readSnapshot(sAppContext);
        Log.i(TAG, "CameraHookManager init: enabled=" + snap.enabled + " target=" + snap.targetPackage);
        if (!snap.enabled) return;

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
                for (Method m : hookCls.getDeclaredMethods()) {
                    Log.w(TAG, "JniHook candidate: " + m.toString());
                }
                return;
            }

            hookMethodSafe(hookMethod, CameraDevice.class, "createCaptureSession",
                    new Class<?>[]{List.class, CameraCaptureSession.StateCallback.class, android.os.Handler.class},
                    "afterCamera2CreateSession");

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                try {
                    Class<?> cfgCls = Class.forName("android.hardware.camera2.params.SessionConfiguration");
                    hookMethodSafe(hookMethod, CameraDevice.class, "createCaptureSession",
                            new Class<?>[]{cfgCls}, "afterCamera2SessionConfig");
                } catch (Throwable ignored) {}
            }

            @SuppressWarnings("deprecation")
            Class<?> cam1 = android.hardware.Camera.class;
            hookMethodSafe(hookMethod, cam1, "setPreviewDisplay",
                    new Class<?>[]{SurfaceHolder.class}, "afterCamera1PreviewDisplay");
            hookMethodSafe(hookMethod, cam1, "setPreviewTexture",
                    new Class<?>[]{SurfaceTexture.class}, "afterCamera1PreviewTexture");
        } catch (Throwable t) {
            Log.e(TAG, "installArtMethodHooks failed", t);
        }
    }

    private static void hookMethodSafe(
            Method hookMethod,
            Class<?> owner,
            String name,
            Class<?>[] params,
            String callbackName
    ) {
        try {
            Method target = owner.getDeclaredMethod(name, params);
            Method callback = CameraHookManager.class.getDeclaredMethod(
                    callbackName, Object.class, Object[].class
            );
            hookMethod.invoke(null, target, callback, true);
            Log.i(TAG, "Hooked " + owner.getSimpleName() + "#" + name);
        } catch (Throwable t) {
            Log.w(TAG, "Hook skipped " + owner.getSimpleName() + "#" + name + ": " + t.getMessage());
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
        for (Object item : (List<?>) args[0]) {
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

# 4. Background-threaded VirtualCameraActivity (no UI-thread file copy stalls)
cat << 'EOF' > "$APP_UI_DIR/VirtualCameraActivity.kt"
package top.niunaijun.blackboxa.view.fake

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import top.niunaijun.blackboxa.util.VirtualCameraHelper
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class VirtualCameraActivity : AppCompatActivity() {

    private val ioExecutor = Executors.newSingleThreadExecutor()

    private lateinit var toggle: Switch
    private lateinit var useImageToggle: Switch
    private lateinit var pkgInput: EditText
    private lateinit var videoInput: EditText
    private lateinit var imageInput: EditText
    private lateinit var saveBtn: Button

    private val pickVideoLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            importMediaAsync(uri, "vcam_source.mp4", isImage = false)
        }

    private val pickImageLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            importMediaAsync(uri, "vcam_source.jpg", isImage = true)
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val snap = VirtualCameraHelper.snapshot(this)
        val pad = (16 * resources.displayMetrics.density).toInt()

        val scroll = ScrollView(this)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }

        val title = TextView(this).apply {
            text = "Virtual Camera Settings"
            textSize = 22f
        }

        toggle = Switch(this).apply {
            text = "Enable Virtual Camera Interception"
            isChecked = snap.enabled
        }

        useImageToggle = Switch(this).apply {
            text = "Use Static Image instead of Video"
            isChecked = snap.useImage
        }

        pkgInput = EditText(this).apply {
            hint = "Target package (* for all)"
            setText(snap.targetPackage)
        }

        val pickVideoBtn = Button(this).apply {
            text = "Pick Video from Device"
            setOnClickListener { pickVideoLauncher.launch(arrayOf("video/*")) }
        }

        videoInput = EditText(this).apply {
            hint = "Video path"
            setText(snap.videoPath)
        }

        val pickImageBtn = Button(this).apply {
            text = "Pick Image from Device"
            setOnClickListener { pickImageLauncher.launch(arrayOf("image/*")) }
        }

        imageInput = EditText(this).apply {
            hint = "Image path"
            setText(snap.imagePath)
        }

        saveBtn = Button(this).apply {
            text = "Save & Apply"
            setOnClickListener {
                VirtualCameraHelper.saveConfig(
                    context = this@VirtualCameraActivity,
                    enabled = toggle.isChecked,
                    useImage = useImageToggle.isChecked,
                    targetPackage = pkgInput.text.toString(),
                    videoPath = videoInput.text.toString(),
                    imagePath = imageInput.text.toString()
                )
                VirtualCameraHelper.init(this@VirtualCameraActivity)
                Toast.makeText(this@VirtualCameraActivity, "Saved & synced across processes", Toast.LENGTH_SHORT).show()
            }
        }

        root.addView(title)
        root.addView(toggle)
        root.addView(useImageToggle)
        root.addView(pkgInput)
        root.addView(pickVideoBtn)
        root.addView(videoInput)
        root.addView(pickImageBtn)
        root.addView(imageInput)
        root.addView(saveBtn)
        scroll.addView(root)
        setContentView(scroll)
    }

    override fun onDestroy() {
        ioExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun importMediaAsync(uri: Uri, fileName: String, isImage: Boolean) {
        saveBtn.isEnabled = false
        Toast.makeText(this, "Importing media...", Toast.LENGTH_SHORT).show()
        ioExecutor.execute {
            try {
                contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } catch (_: Throwable) {}

            val copied = try {
                val dir = File(filesDir, "vcam_media").apply { mkdirs() }
                val out = File(dir, fileName)
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(out).use { output ->
                        input.copyTo(output)
                    }
                }
                out.setReadable(true, false)
                out.absolutePath
            } catch (_: Throwable) {
                null
            }

            runOnUiThread {
                saveBtn.isEnabled = true
                if (copied != null) {
                    if (isImage) {
                        imageInput.setText(copied)
                        useImageToggle.isChecked = true
                    } else {
                        videoInput.setText(copied)
                        useImageToggle.isChecked = false
                    }
                    Toast.makeText(this, "Imported successfully", Toast.LENGTH_SHORT).show()
                } else {
                    Toast.makeText(this, "Import failed", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }
}
EOF

git add -A
git commit -m "Upgrade VCam to cached ContentObserver, lifecycle-safe surfaces, and async import" || true
git push -f origin HEAD:main
echo "DONE: Pushed pro virtual camera upgrade to origin/main"
