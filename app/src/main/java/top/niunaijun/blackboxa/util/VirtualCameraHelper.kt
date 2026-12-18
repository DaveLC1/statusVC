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

    fun setMediaSources(context: Context, videoPath: String?, imagePath: String?) {
        VirtualCameraConfig.setVideoPath(context, videoPath)
        VirtualCameraConfig.setImagePath(context, imagePath)
    }
}
