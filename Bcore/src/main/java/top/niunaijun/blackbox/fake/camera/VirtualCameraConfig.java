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

    private static final long TTL_MS = 1500L;

    public static final class Snapshot {
        public final boolean enabled;
        public final boolean useImage;
        public final String targetPackage;
        public final String videoPath;
        public final String imagePath;

        public Snapshot(boolean enabled, boolean useImage, String targetPackage, String videoPath, String imagePath) {
            this.enabled = enabled;
            this.useImage = useImage;
            this.targetPackage = (targetPackage == null || targetPackage.trim().isEmpty()) ? "*" : targetPackage.trim();
            this.videoPath = videoPath == null ? "" : videoPath.trim();
            this.imagePath = imagePath == null ? "" : imagePath.trim();
        }
    }

    private static volatile Snapshot sCache;
    private static volatile long sCacheAt = 0L;

    private VirtualCameraConfig() {}

    private static SharedPreferences prefs(Context ctx) {
        return ctx.getApplicationContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    public static Snapshot readSnapshot(Context ctx) { return snapshot(ctx); }

    public static Snapshot snapshot(Context ctx) {
        if (ctx == null) return new Snapshot(false, false, "*", "", "");
        long now = System.currentTimeMillis();
        Snapshot c = sCache;
        if (c != null && (now - sCacheAt) < TTL_MS) return c;

        SharedPreferences p = prefs(ctx);
        Snapshot s = new Snapshot(
                p.getBoolean(KEY_ENABLED, false),
                p.getBoolean(KEY_USE_IMAGE, false),
                p.getString(KEY_TARGET_PKG, "*"),
                p.getString(KEY_VIDEO_PATH, ""),
                p.getString(KEY_IMAGE_PATH, "")
        );
        sCache = s;
        sCacheAt = now;
        return s;
    }

    public static void saveConfig(Context ctx, boolean enabled, boolean useImage, String targetPkg, String videoPath, String imagePath) {
        if (ctx == null) return;
        Snapshot clean = new Snapshot(enabled, useImage, targetPkg, videoPath, imagePath);
        prefs(ctx).edit()
                .putBoolean(KEY_ENABLED, clean.enabled)
                .putBoolean(KEY_USE_IMAGE, clean.useImage)
                .putString(KEY_TARGET_PKG, clean.targetPackage)
                .putString(KEY_VIDEO_PATH, clean.videoPath)
                .putString(KEY_IMAGE_PATH, clean.imagePath)
                .apply();
        sCache = clean;
        sCacheAt = System.currentTimeMillis();
    }

    public static boolean isEnabled(Context ctx) { return snapshot(ctx).enabled; }
    public static void setEnabled(Context ctx, boolean enabled) {
        Snapshot s = snapshot(ctx);
        saveConfig(ctx, enabled, s.useImage, s.targetPackage, s.videoPath, s.imagePath);
    }

    public static boolean isUseImage(Context ctx) { return snapshot(ctx).useImage; }
    public static void setUseImage(Context ctx, boolean useImage) {
        Snapshot s = snapshot(ctx);
        saveConfig(ctx, s.enabled, useImage, s.targetPackage, s.videoPath, s.imagePath);
    }

    public static String getTargetPackage(Context ctx) { return snapshot(ctx).targetPackage; }
    public static void setTargetPackage(Context ctx, String pkg) {
        Snapshot s = snapshot(ctx);
        saveConfig(ctx, s.enabled, s.useImage, pkg, s.videoPath, s.imagePath);
    }

    public static String getVideoPath(Context ctx) { return snapshot(ctx).videoPath; }
    public static void setVideoPath(Context ctx, String path) {
        Snapshot s = snapshot(ctx);
        saveConfig(ctx, s.enabled, s.useImage, s.targetPackage, path, s.imagePath);
    }

    public static String getImagePath(Context ctx) { return snapshot(ctx).imagePath; }
    public static void setImagePath(Context ctx, String path) {
        Snapshot s = snapshot(ctx);
        saveConfig(ctx, s.enabled, s.useImage, s.targetPackage, s.videoPath, path);
    }

    public static boolean shouldInterceptPackage(Context ctx, String pkg) {
        Snapshot s = snapshot(ctx);
        if (!s.enabled) return false;
        if ("top.niunaijun.blackbox".equals(pkg) && "*".equals(s.targetPackage)) return false;
        return "*".equals(s.targetPackage) || (pkg != null && pkg.equals(s.targetPackage));
    }

    public static void writeConfig(Context ctx, boolean enabled, boolean useImage, String targetPkg, String videoPath, String imagePath) {
        saveConfig(ctx, enabled, useImage, targetPkg, videoPath, imagePath);
    }
}
