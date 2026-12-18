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
