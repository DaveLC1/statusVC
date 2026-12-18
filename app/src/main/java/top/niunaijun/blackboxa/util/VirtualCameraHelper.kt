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
