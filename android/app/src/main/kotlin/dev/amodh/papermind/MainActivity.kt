package dev.amodh.papermind

import android.app.ActivityManager
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Hosts the Flutter UI and the native half of PaperMind's platform channel:
 * on-device OCR with ML Kit (bundled model, works offline) and a device
 * profile for the benchmark screen.
 */
class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val recognizer by lazy { TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "recognizeText" -> recognizeText(call, result)
                "deviceProfile" -> result.success(deviceProfile())
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        recognizer.close()
        super.onDestroy()
    }

    private fun recognizeText(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path.isNullOrEmpty()) {
            result.error("bad_args", "Missing image path", null)
            return
        }
        // Decoding a large photo is slow: keep it off the main thread.
        worker.execute {
            val image = try {
                val file = File(path)
                if (!file.exists()) throw IllegalArgumentException("No file at $path")
                InputImage.fromFilePath(applicationContext, Uri.fromFile(file))
            } catch (e: Exception) {
                main.post { result.error("image_unreadable", e.message ?: "Could not read the image", null) }
                return@execute
            }
            recognizer.process(image)
                .addOnSuccessListener { text ->
                    // Blocks come back in reading order; keep them as paragraphs.
                    result.success(text.textBlocks.joinToString("\n\n") { it.text })
                }
                .addOnFailureListener { e -> result.error("ocr_failed", e.message ?: "Text recognition failed", null) }
        }
    }

    private fun deviceProfile(): Map<String, Any?> {
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memory = ActivityManager.MemoryInfo().also { activityManager.getMemoryInfo(it) }
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        val chipset = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            listOf(Build.SOC_MANUFACTURER, Build.SOC_MODEL)
                .filter { it.isNotBlank() && it != Build.UNKNOWN }
                .joinToString(" ")
                .ifBlank { null }
        } else {
            Build.HARDWARE
        }
        return mapOf(
            "model" to Build.MODEL,
            "manufacturer" to Build.MANUFACTURER.replaceFirstChar { it.uppercase() },
            "os" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
            "chipset" to chipset,
            "cpuCores" to Runtime.getRuntime().availableProcessors(),
            "totalRamBytes" to memory.totalMem,
            "availableRamBytes" to memory.availMem,
            "thermalState" to thermalState(power.currentThermalStatus),
            "lowPowerMode" to power.isPowerSaveMode,
        )
    }

    /** Maps Android's seven thermal levels onto the four iOS uses, so both read alike. */
    private fun thermalState(status: Int): String = when (status) {
        PowerManager.THERMAL_STATUS_NONE -> "nominal"
        PowerManager.THERMAL_STATUS_LIGHT -> "fair"
        PowerManager.THERMAL_STATUS_MODERATE, PowerManager.THERMAL_STATUS_SEVERE -> "serious"
        else -> "critical"
    }

    private companion object {
        const val CHANNEL = "dev.amodh.papermind/native"
    }
}
