
import android.Manifest
import android.content.pm.PackageManager
import android.media.audiofx.BassBoost
import android.media.audiofx.PresetReverb
import android.media.audiofx.Visualizer
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var vis: Visualizer? = null
    private var channel: MethodChannel? = null
    private var session = 0
    private var bass: BassBoost? = null
    private var reverb: PresetReverb? = null

    private fun effects(id: Int, useReverb: Boolean, useBass: Boolean) {
        bass?.release()
        reverb?.release()
        bass = null
        reverb = null
        if (useBass) bass = BassBoost(0, id).apply {
            setStrength(900)
            enabled = true
        }
        if (useReverb) reverb = PresetReverb(0, id).apply {
            preset = PresetReverb.PRESET_LARGEHALL
            enabled = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rio/vis")
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rio/fx")
            .setMethodCallHandler { call, result ->
                try {
                    effects(call.argument<Int>("session") ?: 0,
                        call.argument<Boolean>("reverb") == true,
                        call.argument<Boolean>("bass") == true)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("fx", e.message, null)
                }
            }
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    session = call.arguments as Int
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                        PackageManager.PERMISSION_GRANTED) start()
                    else requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 7)
                    result.success(null)
                }
                "stop" -> { stop(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(code: Int, p: Array<out String>, r: IntArray) {
        super.onRequestPermissionsResult(code, p, r)
        if (code == 7 && r.firstOrNull() == PackageManager.PERMISSION_GRANTED) start()
    }

    private fun start() {
        stop()
        try {
            vis = Visualizer(session).apply {
                captureSize = Visualizer.getCaptureSizeRange()[1]
                setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(v: Visualizer?, w: ByteArray?, r: Int) {}
                    override fun onFftDataCapture(v: Visualizer?, fft: ByteArray?, r: Int) {
                        if (fft != null) channel?.invokeMethod("fft", fft)
                    }
                }, Visualizer.getMaxCaptureRate(), false, true)
                enabled = true
            }
        } catch (e: Exception) {
            vis = null
        }
    }

    private fun stop() {
        vis?.release()
        vis = null
    }

    override fun onDestroy() {
        stop()
        super.onDestroy()
    }
}
