package top.niunaijun.blackboxa.view.fake

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import top.niunaijun.blackboxa.util.VirtualCameraHelper
import java.io.File
import java.io.FileOutputStream

class VirtualCameraActivity : AppCompatActivity() {

    private lateinit var toggle: Switch
    private lateinit var useImageToggle: Switch
    private lateinit var pkgInput: EditText
    private lateinit var videoInput: EditText
    private lateinit var imageInput: EditText

    private val pickVideoLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            persistUriPermission(uri)
            val copied = copyUriToMediaDir(uri, "vcam_source.mp4")
            if (copied != null) {
                videoInput.setText(copied.absolutePath)
                useImageToggle.isChecked = false
                Toast.makeText(this, "Video imported", Toast.LENGTH_SHORT).show()
            } else {
                Toast.makeText(this, "Failed to import video", Toast.LENGTH_SHORT).show()
            }
        }

    private val pickImageLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            persistUriPermission(uri)
            val copied = copyUriToMediaDir(uri, "vcam_source.jpg")
            if (copied != null) {
                imageInput.setText(copied.absolutePath)
                useImageToggle.isChecked = true
                Toast.makeText(this, "Image imported", Toast.LENGTH_SHORT).show()
            } else {
                Toast.makeText(this, "Failed to import image", Toast.LENGTH_SHORT).show()
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val snap = VirtualCameraHelper.snapshot(this)
        val pad = (16 * resources.displayMetrics.density).toInt()

        val scroll = ScrollView(this)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }

        val title = TextView(this).apply {
            text = "Virtual Camera Settings"
            textSize = 22f
        }

        toggle = Switch(this).apply {
            text = "Enable Virtual Camera Interception"
            isChecked = snap.enabled
        }

        useImageToggle = Switch(this).apply {
            text = "Use Static Image instead of Video"
            isChecked = snap.useImage
        }

        pkgInput = EditText(this).apply {
            hint = "Target package (* for all)"
            setText(snap.targetPackage)
        }

        val pickVideoBtn = Button(this).apply {
            text = "Pick Video from Device"
            setOnClickListener { pickVideoLauncher.launch(arrayOf("video/*")) }
        }

        videoInput = EditText(this).apply {
            hint = "Video path"
            setText(snap.videoPath)
        }

        val pickImageBtn = Button(this).apply {
            text = "Pick Image from Device"
            setOnClickListener { pickImageLauncher.launch(arrayOf("image/*")) }
        }

        imageInput = EditText(this).apply {
            hint = "Image path"
            setText(snap.imagePath)
        }

        val saveBtn = Button(this).apply {
            text = "Save & Apply"
            setOnClickListener {
                VirtualCameraHelper.saveConfig(
                    context = this@VirtualCameraActivity,
                    enabled = toggle.isChecked,
                    useImage = useImageToggle.isChecked,
                    targetPackage = pkgInput.text.toString(),
                    videoPath = videoInput.text.toString(),
                    imagePath = imageInput.text.toString()
                )
                VirtualCameraHelper.init(this@VirtualCameraActivity)
                Toast.makeText(this@VirtualCameraActivity, "Saved & synced across processes", Toast.LENGTH_SHORT).show()
            }
        }

        root.addView(title)
        root.addView(toggle)
        root.addView(useImageToggle)
        root.addView(pkgInput)
        root.addView(pickVideoBtn)
        root.addView(videoInput)
        root.addView(pickImageBtn)
        root.addView(imageInput)
        root.addView(saveBtn)
        scroll.addView(root)
        setContentView(scroll)
    }

    private fun persistUriPermission(uri: Uri) {
        try {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: Throwable) {}
    }

    private fun copyUriToMediaDir(uri: Uri, fileName: String): File? {
        return try {
            val dir = File(filesDir, "vcam_media").apply { mkdirs() }
            val out = File(dir, fileName)
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(out).use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            out.setReadable(true, false)
            out
        } catch (_: Throwable) {
            null
        }
    }
}
