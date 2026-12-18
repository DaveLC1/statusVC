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
