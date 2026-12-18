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
