package com.selfstacker.app

import android.content.Intent
import android.os.Build
import android.os.Bundle
import com.selfstacker.app.voice.VoiceAlarms
import com.selfstacker.app.voice.VoiceInbox
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  private var voice: MethodChannel? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    // A note or reminder from Google Assistant: queue it before Flutter starts.
    if (savedInstanceState == null) VoiceInbox.fromIntent(this, intent)
    super.onCreate(savedInstanceState)
    preferHighestRefreshRate()
  }

  // Many Android phones (OnePlus, Xiaomi, Samsung and others) hold apps at
  // 60Hz unless the app asks for more. Ask for the fastest mode the screen
  // offers at its current resolution, so scrolling runs at 90 or 120Hz. The
  // phone still drops it when idle or in battery saver.
  private fun preferHighestRefreshRate() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
    try {
      @Suppress("DEPRECATION")
      val display = (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else windowManager.defaultDisplay) ?: return
      val current = display.mode
      val best = display.supportedModes
        .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
        .maxByOrNull { it.refreshRate } ?: return
      window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    } catch (e: Exception) {
      // Some displays refuse; the app just stays at the default rate.
    }
  }

  override fun onNewIntent(intent: Intent) {
    if (VoiceInbox.fromIntent(this, intent)) {
      setIntent(intent)
      voice?.invokeMethod("changed", null)
      return
    }
    super.onNewIntent(intent)
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    voice = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "selfstacker/voice").apply {
      setMethodCallHandler { call, result ->
        when (call.method) {
          "pending" -> result.success(VoiceInbox.pending(this@MainActivity))
          "done" -> {
            call.argument<String>("id")?.let {
              VoiceInbox.done(this@MainActivity, it)
              // The app's own task reminder covers it now.
              if (call.argument<Boolean>("keepAlarm") != true) VoiceAlarms.cancel(this@MainActivity, it)
            }
            result.success(null)
          }
          else -> result.notImplemented()
        }
      }
    }
  }
}
