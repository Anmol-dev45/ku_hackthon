package com.oculoflow

import android.content.Intent
import android.provider.Settings
import android.text.TextUtils
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * MainActivity — the Flutter↔Android bridge.
 *
 * Sets up three channels:
 *   • MethodChannel  "com.oculoflow/tracker_config"  — init/stop/configure the tracker
 *   • EventChannel   "com.oculoflow/gaze_stream"     — continuous gaze+blink stream
 *   • MethodChannel  "com.oculoflow/accessibility"    — send commands to AccessibilityService
 */
class MainActivity : FlutterActivity() {

    private lateinit var gazeTracker: GazeTracker

    companion object {
        private const val CONFIG_CHANNEL       = "com.oculoflow/tracker_config"
        private const val GAZE_CHANNEL         = "com.oculoflow/gaze_stream"
        private const val ACCESSIBILITY_CHANNEL = "com.oculoflow/accessibility"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        gazeTracker = GazeTracker(applicationContext)

        // ── MethodChannel: tracker configuration & lifecycle ──
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONFIG_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialize" -> {
                        val irisRefinement = call.argument<Boolean>("iris_refinement") ?: true
                        val modelComplexity = call.argument<Int>("model_complexity") ?: 0
                        gazeTracker.initialize(
                            useIrisRefinement = irisRefinement,
                            useLiteModel = modelComplexity == 0
                        )
                        result.success(true)
                    }
                    "stop" -> {
                        gazeTracker.stop()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        // ── EventChannel: continuous gaze stream ──
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, GAZE_CHANNEL)
            .setStreamHandler(gazeTracker)

        // ── MethodChannel: accessibility commands ──
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ACCESSIBILITY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sendAction" -> {
                        val action = call.argument<String>("action") ?: ""
                        val intent = when (action) {
                            "SWIPE_REEL" -> Intent(OculoAccessibilityService.ACTION_SWIPE_REEL)
                            "SELECT"     -> Intent(OculoAccessibilityService.ACTION_SELECT)
                            "GO_BACK"    -> Intent(OculoAccessibilityService.ACTION_GO_BACK)
                            "TAP_AT" -> Intent(OculoAccessibilityService.ACTION_TAP_AT).apply {
                                putExtra("x", (call.argument<Double>("x") ?: 0.0).toFloat())
                                putExtra("y", (call.argument<Double>("y") ?: 0.0).toFloat())
                            }
                            else -> null
                        }
                        if (intent != null) {
                            intent.setPackage(packageName)
                            sendBroadcast(intent)
                            result.success(true)
                        } else {
                            result.error("UNKNOWN_ACTION", "Unknown action: $action", null)
                        }
                    }
                    "isServiceEnabled" -> {
                        result.success(isAccessibilityServiceEnabled())
                    }
                    "openAccessibilitySettings" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        })
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Checks whether OculoAccessibilityService is enabled in system settings.
     */
    private fun isAccessibilityServiceEnabled(): Boolean {
        val serviceName = "$packageName/${OculoAccessibilityService::class.java.canonicalName}"
        val enabledServices = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        return TextUtils.SimpleStringSplitter(':').let { splitter ->
            splitter.setString(enabledServices)
            splitter.any { it.equals(serviceName, ignoreCase = true) }
        }
    }

    override fun onDestroy() {
        gazeTracker.stop()
        super.onDestroy()
    }
}

