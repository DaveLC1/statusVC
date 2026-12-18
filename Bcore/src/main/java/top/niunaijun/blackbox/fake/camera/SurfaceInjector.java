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
