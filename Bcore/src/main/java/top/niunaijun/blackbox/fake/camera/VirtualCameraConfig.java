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
