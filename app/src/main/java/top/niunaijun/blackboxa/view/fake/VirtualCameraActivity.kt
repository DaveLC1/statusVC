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
import java.util.concurrent.Executors

class VirtualCameraActivity : AppCompatActivity() {

    private val ioExecutor = Executors.newSingleThreadExecutor()

    private lateinit var toggle: Switch
    private lateinit var useImageToggle: Switch
    private lateinit var pkgInput: EditText
    private lateinit var videoInput: EditText
    private lateinit var imageInput: EditText
    private lateinit var saveBtn: Button

    private val pickVideoLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            importMediaAsync(uri, "vcam_source.mp4", isImage = false)
        }

    private val pickImageLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) return@registerForActivityResult
            importMediaAsync(uri, "vcam_source.jpg", isImage = true)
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
            text = "Pick Video File"
            setOnClickListener { pickVideoLauncher.launch(arrayOf("video/*")) }
        }

        videoInput = EditText(this).apply {
            hint = "Selected video path"
            setText(snap.videoPath)
        }

        val pickImageBtn = Button(this).apply {
            text = "Pick Image File"
            setOnClickListener { pickImageLauncher.launch(arrayOf("image/*")) }
        }

        imageInput = EditText(this).apply {
            hint = "Selected image path"
            setText(snap.imagePath)
        }

        saveBtn = Button(this).apply {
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
                Toast.makeText(this@VirtualCameraActivity, "Saved & applied", Toast.LENGTH_SHORT).show()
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

    override fun onDestroy() {
        ioExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun importMediaAsync(uri: Uri, fileName: String, isImage: Boolean) {
        saveBtn.isEnabled = false
        Toast.makeText(this, "Importing file...", Toast.LENGTH_SHORT).show()
        ioExecutor.execute {
            try {
                contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } catch (_: Throwable) {}

            val copiedPath = try {
                val dir = File(filesDir, "vcam_media").apply { mkdirs() }
                val out = File(dir, fileName)
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(out).use { output ->
                        input.copyTo(output)
                    }
                } ?: throw IllegalStateException("Null input stream")
                out.setReadable(true, false)
                out.absolutePath
            } catch (_: Throwable) {
                null
            }

            runOnUiThread {
                saveBtn.isEnabled = true
                if (copiedPath != null) {
                    if (isImage) {
                        imageInput.setText(copiedPath)
                        useImageToggle.isChecked = true
                    } else {
                        videoInput.setText(copiedPath)
                        useImageToggle.isChecked = false
                    }
                    Toast.makeText(this, "File selected & imported", Toast.LENGTH_SHORT).show()
                } else {
                    Toast.makeText(this, "Failed to import file", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }
}
