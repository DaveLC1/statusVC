#!/data/data/com.termux/files/usr/bin/sh
set -e

REPO="$HOME/ref/NewBlackbox"
if [ ! -d "$REPO/.git" ]; then
    echo "ERROR: Repo not found at $REPO"
    exit 1
fi

cd "$REPO"

APP_UI_DIR="app/src/main/java/top/niunaijun/blackboxa/view/fake"
SETTING_XML="app/src/main/res/xml/setting.xml"
SETTING_KT="app/src/main/java/top/niunaijun/blackboxa/view/setting/SettingFragment.kt"
MANIFEST="app/src/main/AndroidManifest.xml"

mkdir -p "$APP_UI_DIR"

cat << 'EOF' > "$APP_UI_DIR/VirtualCameraActivity.kt"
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
EOF

python3 - "$MANIFEST" << 'PYEOF'
import sys

path = sys.argv[1]
txt = open(path, "r", encoding="utf-8").read()
entry = '<activity android:name=".view.fake.VirtualCameraActivity" android:exported="false" />'
if "VirtualCameraActivity" not in txt and "</application>" in txt:
    txt = txt.replace("</application>", f"        {entry}\n    </application>", 1)
    open(path, "w", encoding="utf-8").write(txt)
PYEOF

python3 - "$SETTING_XML" << 'PYEOF'
import sys

path = sys.argv[1]
txt = open(path, "r", encoding="utf-8").read()

if 'android:key="virtual_camera"' not in txt:
    target = 'android:summary="@string/jump_gms"/>'
    insert = (
        target + '\n\n'
        '        <Preference\n'
        '                android:key="virtual_camera"\n'
        '                android:title="Virtual Camera"\n'
        '                android:summary="Select video or image for camera interception" />'
    )
    if target in txt:
        txt = txt.replace(target, insert, 1)

if 'android:key="export_logcat"' not in txt:
    target2 = 'android:summary="Upload debug logs to developer" />'
    insert2 = (
        target2 + '\n\n'
        '        <Preference\n'
        '                android:key="export_logcat"\n'
        '                android:title="Export Logcat"\n'
        '                android:summary="Save recent crash/VCam logs to Downloads" />'
    )
    if target2 in txt:
        txt = txt.replace(target2, insert2, 1)

open(path, "w", encoding="utf-8").write(txt)
PYEOF

python3 - "$SETTING_KT" << 'PYEOF'
import sys

path = sys.argv[1]
txt = open(path, "r", encoding="utf-8").read()

for imp in [
    "import android.content.Intent",
    "import android.os.Environment",
    "import java.io.File",
    "import java.util.concurrent.Executors",
]:
    if imp not in txt:
        txt = txt.replace("import android.os.Bundle", imp + "\nimport android.os.Bundle", 1)

if "VirtualCameraActivity" not in txt:
    txt = txt.replace(
        "import top.niunaijun.blackboxa.view.gms.GmsManagerActivity",
        "import top.niunaijun.blackboxa.view.fake.VirtualCameraActivity\nimport top.niunaijun.blackboxa.view.gms.GmsManagerActivity",
        1
    )

if "initVirtualCamera()" not in txt:
    txt = txt.replace("initGms()", "initGms()\n        initVirtualCamera()", 1)

if "initExportLogcat()" not in txt:
    txt = txt.replace("initSendLogs()", "initSendLogs()\n        initExportLogcat()", 1)

if "private fun initVirtualCamera()" not in txt:
    method = '''
    private fun initVirtualCamera() {
        val vcamPref: Preference? = findPreference("virtual_camera")
        vcamPref?.setOnPreferenceClickListener {
            startActivity(Intent(requireContext(), VirtualCameraActivity::class.java))
            true
        }
    }
'''
    idx = txt.rfind("}")
    txt = txt[:idx] + method + "}\n"

if "private fun initExportLogcat()" not in txt:
    method = '''
    private fun initExportLogcat() {
        val pref: Preference? = findPreference("export_logcat")
        pref?.setOnPreferenceClickListener {
            it.isEnabled = false
            toast("Exporting logcat...")
            Executors.newSingleThreadExecutor().execute {
                val outFile = try {
                    val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                    dir.mkdirs()
                    val f = File(dir, "blackbox_logcat.txt")
                    val proc = Runtime.getRuntime().exec(arrayOf("logcat", "-d", "-v", "time", "-t", "1500"))
                    val output = proc.inputStream.bufferedReader().use { it.readText() }
                    proc.waitFor()
                    f.writeText(output)
                    f.absolutePath
                } catch (t: Throwable) {
                    "ERR: ${t.message}"
                }
                activity?.runOnUiThread {
                    pref.isEnabled = true
                    if (outFile.startsWith("ERR:")) {
                        toast(outFile)
                    } else {
                        toast("Saved to $outFile")
                    }
                }
            }
            true
        }
    }
'''
    idx = txt.rfind("}")
    txt = txt[:idx] + method + "}\n"

open(path, "w", encoding="utf-8").write(txt)
PYEOF

git add -A
git commit -m "Add SAF media picker, Settings Virtual Camera entry, and logcat export" || true
git push -f origin HEAD:main
echo "DONE: Pushed Virtual Camera picker + logcat export to origin/main"
