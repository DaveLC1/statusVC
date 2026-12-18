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

    fun targetPackage(context: Context): String = VirtualCameraConfig.getTargetPackage(context)

    fun setTargetPackage(context: Context, pkg: String?) = VirtualCameraConfig.setTargetPackage(context, pkg)

    fun videoPath(context: Context): String = VirtualCameraConfig.getVideoPath(context)

    fun imagePath(context: Context): String = VirtualCameraConfig.getImagePath(context)

    fun isUseImage(context: Context): Boolean = VirtualCameraConfig.isUseImage(context)

    fun setUseImage(context: Context, useImage: Boolean) = VirtualCameraConfig.setUseImage(context, useImage)

    fun setMediaSources(context: Context, videoPath: String?, imagePath: String?) {
        VirtualCameraConfig.setVideoPath(context, videoPath)
        VirtualCameraConfig.setImagePath(context, imagePath)
    }
}
