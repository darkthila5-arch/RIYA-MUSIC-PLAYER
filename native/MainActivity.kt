
import android.Manifest
import android.content.pm.PackageManager
import android.media.audiofx.Visualizer
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var vis: Visualizer? = null
    private var channel: MethodChannel? = null
    private var session = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rio/vis")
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
