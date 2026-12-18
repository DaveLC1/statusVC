package top.niunaijun.blackbox.fake.camera;

import android.content.Context;
import android.util.Log;

import java.util.concurrent.atomic.AtomicBoolean;

public final class CameraHookManager {
    private static final String TAG = "BlackBoxVCam";
    private static final AtomicBoolean INITIALIZED = new AtomicBoolean(false);

    private CameraHookManager() {}

    public static void init(Context context) {
        if (context == null || !INITIALIZED.compareAndSet(false, true)) {
            return;
        }
        boolean enabled = VirtualCameraConfig.isEnabled(context);
        String videoPath = VirtualCameraConfig.getVideoPath(context);
        String imagePath = VirtualCameraConfig.getImagePath(context);
        Log.i(TAG, "CameraHookManager init: enabled=" + enabled + " video=" + videoPath + " image=" + imagePath);
    }
}
