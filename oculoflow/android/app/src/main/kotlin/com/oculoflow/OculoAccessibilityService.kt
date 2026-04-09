package com.oculoflow

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Path
import android.os.Build
import android.util.Log
import android.view.accessibility.AccessibilityEvent

/**
 * OculoAccessibilityService — injects real touch gestures into third-party apps.
 *
 * This service uses Android's AccessibilityService API (dispatchGesture) to perform
 * swipes and taps on behalf of the user. It does NOT modify or wrap the target app;
 * it injects native OS-level touch events.
 *
 * Listens for broadcast intents:
 *   • com.oculoflow.ACTION_SWIPE_REEL  → 500ms vertical swipe (bottom → top)
 *   • com.oculoflow.ACTION_SELECT      → screen-center tap
 *   • com.oculoflow.ACTION_GO_BACK     → system back gesture (GLOBAL_ACTION_BACK)
 *   • com.oculoflow.ACTION_TAP_AT      → tap at specific (x, y) coordinates
 */
class OculoAccessibilityService : AccessibilityService() {

    private var commandReceiver: BroadcastReceiver? = null

    companion object {
        private const val TAG = "OculoA11yService"

        // Intent actions — sent from Flutter via platform channel → broadcast
        const val ACTION_SWIPE_REEL = "com.oculoflow.ACTION_SWIPE_REEL"
        const val ACTION_SELECT     = "com.oculoflow.ACTION_SELECT"
        const val ACTION_GO_BACK    = "com.oculoflow.ACTION_GO_BACK"
        const val ACTION_TAP_AT     = "com.oculoflow.ACTION_TAP_AT"

        // Swipe parameters
        private const val SWIPE_DURATION_MS = 500L
    }

    // ── Lifecycle ──────────────────────────────────────────────────────

    override fun onServiceConnected() {
        super.onServiceConnected()
        Log.d(TAG, "OculoAccessibilityService connected")

        commandReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                when (intent?.action) {
                    ACTION_SWIPE_REEL -> performSwipeReel()
                    ACTION_SELECT     -> performCenterTap()
                    ACTION_GO_BACK    -> performBack()
                    ACTION_TAP_AT -> {
                        val x = intent.getFloatExtra("x", -1f)
                        val y = intent.getFloatExtra("y", -1f)
                        if (x >= 0 && y >= 0) performTapAt(x, y)
                    }
                }
            }
        }

        val filter = IntentFilter().apply {
            addAction(ACTION_SWIPE_REEL)
            addAction(ACTION_SELECT)
            addAction(ACTION_GO_BACK)
            addAction(ACTION_TAP_AT)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(commandReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(commandReceiver, filter)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Not needed — we only use this service for gesture injection.
    }

    override fun onInterrupt() {
        Log.w(TAG, "OculoAccessibilityService interrupted")
    }

    override fun onDestroy() {
        commandReceiver?.let { unregisterReceiver(it) }
        commandReceiver = null
        super.onDestroy()
    }

    // ── Gesture Implementations ────────────────────────────────────────

    /**
     * Swipe Reel: 500ms vertical swipe from bottom (80% height) to top (20% height).
     * This scrolls to the next reel in Instagram/YouTube Shorts.
     */
    private fun performSwipeReel() {
        val displayMetrics = resources.displayMetrics
        val screenWidth  = displayMetrics.widthPixels.toFloat()
        val screenHeight = displayMetrics.heightPixels.toFloat()

        val centerX = screenWidth / 2f
        val startY  = screenHeight * 0.80f   // Bottom 80%
        val endY    = screenHeight * 0.20f   // Top 20%

        val path = Path().apply {
            moveTo(centerX, startY)
            lineTo(centerX, endY)
        }

        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, SWIPE_DURATION_MS))
            .build()

        dispatchGesture(gesture, object : GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription?) {
                Log.d(TAG, "SWIPE_REEL completed")
            }
            override fun onCancelled(gestureDescription: GestureDescription?) {
                Log.w(TAG, "SWIPE_REEL cancelled")
            }
        }, null)
    }

    /**
     * Select: Tap at the exact center of the screen.
     * Useful for liking, pausing, or selecting focused elements.
     */
    private fun performCenterTap() {
        val displayMetrics = resources.displayMetrics
        val centerX = displayMetrics.widthPixels / 2f
        val centerY = displayMetrics.heightPixels / 2f

        performTapAt(centerX, centerY)
    }

    /**
     * Tap at specific screen coordinates.
     */
    private fun performTapAt(x: Float, y: Float) {
        val path = Path().apply {
            moveTo(x, y)
        }

        // A tap is a very short stroke at a single point
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 50))
            .build()

        dispatchGesture(gesture, object : GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription?) {
                Log.d(TAG, "TAP at ($x, $y) completed")
            }
            override fun onCancelled(gestureDescription: GestureDescription?) {
                Log.w(TAG, "TAP at ($x, $y) cancelled")
            }
        }, null)
    }

    /**
     * System Back: Triggers GLOBAL_ACTION_BACK.
     */
    private fun performBack() {
        val success = performGlobalAction(GLOBAL_ACTION_BACK)
        Log.d(TAG, "GO_BACK dispatched (success=$success)")
    }
}
