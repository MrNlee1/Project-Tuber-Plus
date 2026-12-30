package app.tuberplus.tuber_plus

import android.app.PictureInPictureParams
import android.content.res.Configuration
import android.os.Build
import android.util.Rational
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tuber/pip").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "enter") return@setMethodCallHandler result.notImplemented()
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return@setMethodCallHandler result.error("unsupported", "Cần Android 8 trở lên", null)
                val w = (call.argument<Int>("w") ?: 16).coerceAtLeast(1)
                val h = (call.argument<Int>("h") ?: 9).coerceAtLeast(1)
                // Android chỉ nhận tỉ lệ từ 1:2,39 tới 2,39:1.
                val r = (w.toFloat() / h).coerceIn(0.42f, 2.38f)
                result.success(enterPictureInPictureMode(PictureInPictureParams.Builder().setAspectRatio(Rational((r * 1000).toInt(), 1000)).build()))
            }
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("changed", isInPictureInPictureMode)
    }
}
