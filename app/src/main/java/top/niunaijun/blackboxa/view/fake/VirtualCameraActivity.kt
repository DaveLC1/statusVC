package top.niunaijun.blackboxa.view.fake

import android.os.Bundle
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import top.niunaijun.blackboxa.util.VirtualCameraHelper

class VirtualCameraActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val pad = (16 * resources.displayMetrics.density).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }

        val title = TextView(this).apply {
            text = "Virtual Camera Settings"
            textSize = 20f
        }

        val toggle = Switch(this).apply {
            text = "Enable Virtual Camera Interception"
            isChecked = VirtualCameraHelper.isEnabled(this@VirtualCameraActivity)
        }

        val useImageToggle = Switch(this).apply {
            text = "Use Static Image instead of Video"
            isChecked = VirtualCameraHelper.isUseImage(this@VirtualCameraActivity)
        }

        val pkgInput = EditText(this).apply {
            hint = "Target package (* for all)"
            setText(VirtualCameraHelper.targetPackage(this@VirtualCameraActivity))
        }

        val videoInput = EditText(this).apply {
            hint = "Video file path (e.g. /sdcard/Download/cam.mp4)"
            setText(VirtualCameraHelper.videoPath(this@VirtualCameraActivity))
        }

        val imageInput = EditText(this).apply {
            hint = "Image file path (e.g. /sdcard/Download/cam.jpg)"
            setText(VirtualCameraHelper.imagePath(this@VirtualCameraActivity))
        }

        val saveBtn = Button(this).apply {
            text = "Save & Apply"
            setOnClickListener {
                VirtualCameraHelper.setEnabled(this@VirtualCameraActivity, toggle.isChecked)
                VirtualCameraHelper.setUseImage(this@VirtualCameraActivity, useImageToggle.isChecked)
                VirtualCameraHelper.setTargetPackage(this@VirtualCameraActivity, pkgInput.text.toString().trim())
                VirtualCameraHelper.setMediaSources(
                    this@VirtualCameraActivity,
                    videoInput.text.toString().trim(),
                    imageInput.text.toString().trim()
                )
                VirtualCameraHelper.init(this@VirtualCameraActivity)
                Toast.makeText(this@VirtualCameraActivity, "Virtual Camera updated", Toast.LENGTH_SHORT).show()
            }
        }

        root.addView(title)
        root.addView(toggle)
        root.addView(useImageToggle)
        root.addView(pkgInput)
        root.addView(videoInput)
        root.addView(imageInput)
        root.addView(saveBtn)
        setContentView(root)
    }
}
