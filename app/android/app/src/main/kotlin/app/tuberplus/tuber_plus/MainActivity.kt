package app.tuberplus.tuber_plus

import android.app.PictureInPictureParams
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.speech.RecognizerIntent
import android.util.Rational
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var channel: MethodChannel? = null
    private var voice: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tuber/voice").setMethodCallHandler { call, result ->
            if (call.method == "listen") listen(call.argument<String>("lang") ?: "vi-VN", result) else result.notImplemented()
        }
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

    /** Màn hình nhận giọng nói của Android: tự xin quyền và tự hiện giao diện, ứng dụng chỉ nhận chữ. */
    private fun listen(lang: String, result: MethodChannel.Result) {
        if (voice != null) return result.error("busy", null, null)
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)
            .putExtra(RecognizerIntent.EXTRA_PROMPT, "Hãy nói tên bài hát hoặc video")
        voice = result
        try { @Suppress("DEPRECATION") startActivityForResult(i, VOICE) } catch (e: ActivityNotFoundException) { voice = null; result.error("unsupported", null, null) }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != VOICE) { @Suppress("DEPRECATION") super.onActivityResult(requestCode, resultCode, data); return }
        val r = voice ?: return
        voice = null
        if (resultCode != RESULT_OK) return r.error("cancel", null, null)
        r.success(data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull() ?: "")
    }

    private companion object { const val VOICE = 7301 }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("changed", isInPictureInPictureMode)
    }
}
