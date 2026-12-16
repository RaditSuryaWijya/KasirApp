package com.kasirlokal.retail

import android.content.Context
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var toneGenerator: ToneGenerator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kasirlokal.retail/feedback")
            .setMethodCallHandler { call, result ->
                if (call.method == "scanFeedback") {
                    triggerScanFeedback()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun triggerScanFeedback() {
        try {
            val tg = toneGenerator ?: ToneGenerator(AudioManager.STREAM_MUSIC, 100).also {
                toneGenerator = it
            }
            tg.startTone(ToneGenerator.TONE_PROP_BEEP, 140)
        } catch (_: Exception) {}

        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator?.hasVibrator() == true) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val amp = if (vibrator.hasAmplitudeControl()) 255 else VibrationEffect.DEFAULT_AMPLITUDE
                    vibrator.vibrate(VibrationEffect.createOneShot(140L, amp))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(140L)
                }
            }
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        toneGenerator?.release()
        toneGenerator = null
        super.onDestroy()
    }
}
