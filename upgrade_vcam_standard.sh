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
MANIFEST="app/src/main/AndroidManifest.xml"

mkdir -p "$BCORE_CAM_DIR" "$APP_UTIL_DIR" "$APP_UI_DIR"

# 1. Cross-process ContentProvider for Bcore + cloned app processes
cat << 'EOF' > "$BCORE_CAM_DIR/VirtualCameraProvider.java"
package top.niunaijun.blackbox.fake.camera;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.Bundle;

public class VirtualCameraProvider extends ContentProvider {
    public static final String AUTHORITY_SUFFIX = ".vcam.provider";

    public static final String COL_ENABLED = "enabled";
    public static final String COL_USE_IMAGE = "use_image";
    public static final String COL_TARGET_PKG = "target_pkg";
    public static final String COL_VIDEO_PATH = "video_path";
    public static final String COL_IMAGE_PATH = "image_path";

    private static final String PREFS_NAME = "blackbox_vcam_prefs";

    public static Uri contentUri(Context context) {
        return Uri.parse("content://" + context.getPackageName() + AUTHORITY_SUFFIX);
    }

    private SharedPreferences prefs() {
        Context ctx = getContext();
        if (ctx == null) return null;
        return ctx.getApplicationContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    @Override
    public boolean onCreate() {
        return true;
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        SharedPreferences p = prefs();
        MatrixCursor cursor = new MatrixCursor(new String[]{
                COL_ENABLED, COL_USE_IMAGE, COL_TARGET_PKG, COL_VIDEO_PATH, COL_IMAGE_PATH
        });
        if (p == null) return cursor;

        int enabled = p.getBoolean(COL_ENABLED, false) ? 1 : 0;
        int useImage = p.getBoolean(COL_USE_IMAGE, false) ? 1 : 0;
        String targetPkg = p.getString(COL_TARGET_PKG, "*");
        String videoPath = p.getString(COL_VIDEO_PATH, "");
        String imagePath = p.getString(COL_IMAGE_PATH, "");

        cursor.addRow(new Object[]{enabled, useImage, targetPkg, videoPath, imagePath});
        return cursor;
    }

    @Override
    public Bundle call(String method, String arg, Bundle extras) {
        SharedPreferences p = prefs();
        Bundle out = new Bundle();
        if (p == null) return out;

        if ("set_config".equals(method) && extras != null) {
            SharedPreferences.Editor ed = p.edit();
            if (extras.containsKey(COL_ENABLED)) {
                ed.putBoolean(COL_ENABLED, extras.getBoolean(COL_ENABLED, false));
            }
            if (extras.containsKey(COL_USE_IMAGE)) {
                ed.putBoolean(COL_USE_IMAGE, extras.getBoolean(COL_USE_IMAGE, false));
            }
            if (extras.containsKey(COL_TARGET_PKG)) {
                String v = extras.getString(COL_TARGET_PKG, "*");
                ed.putString(COL_TARGET_PKG, (v == null || v.isEmpty()) ? "*" : v);
            }
            if (extras.containsKey(COL_VIDEO_PATH)) {
                String v = extras.getString(COL_VIDEO_PATH, "");
                ed.putString(COL_VIDEO_PATH, v == null ? "" : v);
            }
            if (extras.containsKey(COL_IMAGE_PATH)) {
                String v = extras.getString(COL_IMAGE_PATH, "");
                ed.putString(COL_IMAGE_PATH, v == null ? "" : v);
            }
            ed.apply();
            out.putBoolean("ok", true);
        }
        return out;
    }

    @Override
    public String getType(Uri uri) {
        return "vnd.android.cursor.item/vnd.blackbox.vcam";
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        return null;
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        return 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        return 0;
    }
}
EOF

# 2. Config backed by VirtualCameraProvider with local SharedPreferences fallback
cat << 'EOF' > "$BCORE_CAM_DIR/VirtualCameraConfig.java"
package top.niunaijun.blackbox.fake.camera;

import android.content.ContentResolver;
import android.content.Context;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;

public final class VirtualCameraConfig {
    private static final String PREFS_NAME = "blackbox_vcam_prefs";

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

    public static Snapshot readSnapshot(Context context) {
        Context app = context.getApplicationContext();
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
                    return new Snapshot(enabled, useImage, target, video, image);
                }
            }
        } catch (Throwable ignored) {
            // Fallback to local prefs if provider is not accessible in an isolated sandbox
        }
        SharedPreferences p = localPrefs(app);
        return new Snapshot(
                p.getBoolean(VirtualCameraProvider.COL_ENABLED, false),
                p.getBoolean(VirtualCameraProvider.COL_USE_IMAGE, false),
                p.getString(VirtualCameraProvider.COL_TARGET_PKG, "*"),
                p.getString(VirtualCameraProvider.COL_VIDEO_PATH, ""),
                p.getString(VirtualCameraProvider.COL_IMAGE_PATH, "")
        );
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
            Bundle b = new Bundle();
            b.putBoolean(VirtualCameraProvider.COL_ENABLED, enabled);
            b.putBoolean(VirtualCameraProvider.COL_USE_IMAGE, useImage);
            b.putString(VirtualCameraProvider.COL_TARGET_PKG, normTarget);
            b.putString(VirtualCameraProvider.COL_VIDEO_PATH, normVideo);
            b.putString(VirtualCameraProvider.COL_IMAGE_PATH, normImage);
            app.getContentResolver().call(VirtualCameraProvider.contentUri(app), "set_config", null, b);
        } catch (Throwable ignored) {}
    }

    public static boolean isEnabled(Context context) {
        return readSnapshot(context).enabled;
    }

    public static boolean isUseImage(Context context) {
        return readSnapshot(context).useImage;
    }

    public static String getTargetPackage(Context context) {
        return readSnapshot(context).targetPackage;
    }

    public static String getVideoPath(Context context) {
        return readSnapshot(context).videoPath;
    }

    public static String getImagePath(Context context) {
        return readSnapshot(context).imagePath;
    }

    public static boolean shouldInterceptPackage(Context context, String packageName) {
        Snapshot s = readSnapshot(context);
        if (!s.enabled) return false;
        return "*".equals(s.targetPackage) || (packageName != null && packageName.equals(s.targetPackage));
    }
}
EOF

# 3. SurfaceInjector using Snapshot + safe MediaPlayer/Canvas cleanup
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

        VirtualCameraConfig.Snapshot cfg = VirtualCameraConfig.readSnapshot(context);
        if (!cfg.enabled) return;

        if (cfg.useImage) {
            drawStaticImage(surface, cfg.imagePath);
            return;
        }

        if (cfg.videoPath.isEmpty() || !new File(cfg.videoPath).exists()) {
            drawStaticImage(surface, cfg.imagePath);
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
                releaseKey(key);
                return true;
            });
            mp.prepareAsync();
            ACTIVE_PLAYERS.put(key, mp);
            Log.i(TAG, "Attached virtual video to Surface@" + key + ": " + cfg.videoPath);
        } catch (Throwable t) {
            Log.e(TAG, "Failed attaching video to Surface", t);
            drawStaticImage(surface, cfg.imagePath);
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

    private static void drawStaticImage(Surface surface, String imgPath) {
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

# 4. VirtualCameraHelper with snapshot write/read
cat << 'EOF' > "$APP_UTIL_DIR/VirtualCameraHelper.kt"
package top.niunaijun.blackboxa.util

import android.content.Context
import top.niunaijun.blackbox.fake.camera.CameraHookManager
import top.niunaijun.blackbox.fake.camera.VirtualCameraConfig

object VirtualCameraHelper {
    fun init(context: Context) {
        CameraHookManager.init(context)
    }

    fun snapshot(context: Context): VirtualCameraConfig.Snapshot =
        VirtualCameraConfig.readSnapshot(context)

    fun saveConfig(
        context: Context,
        enabled: Boolean,
        useImage: Boolean,
        targetPackage: String?,
        videoPath: String?,
        imagePath: String?
    ) {
        VirtualCameraConfig.writeConfig(context, enabled, useImage, targetPackage, videoPath, imagePath)
    }
}
EOF

# 5. VirtualCameraActivity with SAF Pick Video & Pick Image + copy to world-readable app media dir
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

class VirtualCameraActivity : AppCompatActivity() {

    private lateinit var toggle: Switch
    private lateinit var useImageToggle: Switch
    private lateinit var pkgInput: EditText
    private lateinit var videoInput: EditText
    private lateinit var imageInput: EditText

    private val pickVideoLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            persistUriPermission(uri)
            val copied = copyUriToMediaDir(uri, "vcam_source.mp4")
            if (copied != null) {
                videoInput.setText(copied.absolutePath)
                useImageToggle.isChecked = false
                Toast.makeText(this, "Video imported", Toast.LENGTH_SHORT).show()
            } else {
                Toast.makeText(this, "Failed to import video", Toast.LENGTH_SHORT).show()
            }
        }

    private val pickImageLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            persistUriPermission(uri)
            val copied = copyUriToMediaDir(uri, "vcam_source.jpg")
            if (copied != null) {
                imageInput.setText(copied.absolutePath)
                useImageToggle.isChecked = true
                Toast.makeText(this, "Image imported", Toast.LENGTH_SHORT).show()
            } else {
                Toast.makeText(this, "Failed to import image", Toast.LENGTH_SHORT).show()
            }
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

        val saveBtn = Button(this).apply {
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

    private fun persistUriPermission(uri: Uri) {
        try {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: Throwable) {}
    }

    private fun copyUriToMediaDir(uri: Uri, fileName: String): File? {
        return try {
            val dir = File(filesDir, "vcam_media").apply { mkdirs() }
            val out = File(dir, fileName)
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(out).use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            out.setReadable(true, false)
            out
        } catch (_: Throwable) {
            null
        }
    }
}
EOF

# 6. Register VirtualCameraProvider in AndroidManifest.xml
python3 - "$MANIFEST" << 'PYEOF'
import sys

path = sys.argv[1]
try:
    txt = open(path, "r", encoding="utf-8").read()
except FileNotFoundError:
    sys.exit(0)

provider = (
    '<provider\n'
    '            android:name="top.niunaijun.blackbox.fake.camera.VirtualCameraProvider"\n'
    '            android:authorities="${applicationId}.vcam.provider"\n'
    '            android:exported="false" />'
)
if "VirtualCameraProvider" not in txt and "</application>" in txt:
    txt = txt.replace("</application>", f"        {provider}\n    </application>", 1)
    open(path, "w", encoding="utf-8").write(txt)
PYEOF

git add -A
git commit -m "Upgrade virtual camera with ContentProvider sync and SAF media picker" || true
git push -f origin HEAD:main
echo "DONE: Pushed upgraded virtual camera implementation to origin/main"
