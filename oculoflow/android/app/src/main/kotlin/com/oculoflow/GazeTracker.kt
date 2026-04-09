package com.oculoflow

import android.content.Context
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarkerResult
import com.google.mediapipe.tasks.components.containers.NormalizedLandmark
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.Executors
import kotlin.math.sqrt

/**
 * GazeTracker: Native Android module for MediaPipe Face Landmarker with Iris refinement.
 *
 * Responsibilities:
 *   1. Extract iris center coordinates from camera frames.
 *   2. Detect blinks via Eye Aspect Ratio (EAR) for the "Blink-to-Act" constraint.
 *   3. Stream gaze + blink events to Flutter via EventChannel.
 */
class GazeTracker(private val context: Context) : EventChannel.StreamHandler {
    private var faceLandmarker: FaceLandmarker? = null
    private var eventSink: EventChannel.EventSink? = null
    private val backgroundExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    // ── Blink detection state ──
    private var eyesClosed = false
    private var blinkStartTimeMs: Long = 0L

    companion object {
        private const val TAG = "GazeTracker"
        private const val MP_MODEL_FILE = "face_landmarker.task"

        // EAR threshold: below this the eye is considered closed.
        // Tuned for front-facing selfie-distance (~40-60 cm).
        private const val EAR_THRESHOLD = 0.21f

        // MediaPipe Face Mesh landmark indices for EAR computation.
        // Left eye: top(159), bottom(145), outer(33), inner(133), top-mid(158), bot-mid(153)
        private val LEFT_EYE  = intArrayOf(33, 159, 158, 133, 153, 145)
        // Right eye: top(386), bottom(374), outer(362), inner(263), top-mid(385), bot-mid(380)
        private val RIGHT_EYE = intArrayOf(362, 386, 385, 263, 380, 374)
    }

    fun initialize(useIrisRefinement: Boolean, useLiteModel: Boolean) {
        backgroundExecutor.execute {
            try {
                val baseOptionsBuilder = BaseOptions.builder()
                    .setModelAssetPath(MP_MODEL_FILE)
                    .setDelegate(if (useLiteModel) Delegate.CPU else Delegate.GPU)

                val optionsBuilder = FaceLandmarker.FaceLandmarkerOptions.builder()
                    .setBaseOptions(baseOptionsBuilder.build())
                    .setRunningMode(com.google.mediapipe.tasks.vision.core.RunningMode.LIVE_STREAM)
                    .setResultListener { result, _ ->
                        processResult(result)
                    }
                    .setErrorListener { error ->
                        Log.e(TAG, "MediaPipe Error: ${error.message}")
                    }
                    .setNumFaces(1)
                    .setOutputFaceIrisLandmarks(useIrisRefinement)

                faceLandmarker = FaceLandmarker.createFromOptions(context, optionsBuilder.build())
                Log.d(TAG, "MediaPipe FaceLandmarker initialized (lite=$useLiteModel, iris=$useIrisRefinement)")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to initialize MediaPipe: ${e.message}")
            }
        }
    }

    fun processVideoFrame(bitmap: Bitmap, timestamp: Long) {
        backgroundExecutor.execute {
            val mpImage = BitmapImageBuilder(bitmap).build()
            faceLandmarker?.detectAsync(mpImage, timestamp)
        }
    }

    // ── Result processing ──────────────────────────────────────────────

    private fun processResult(result: FaceLandmarkerResult) {
        if (result.faceLandmarks().isEmpty()) return
        val landmarks = result.faceLandmarks()[0]

        // ── 1. Iris gaze extraction ──
        // Iris landmarks require > 473 points (refinement enabled).
        var gazeX = 0f
        var gazeY = 0f
        val hasIris = landmarks.size > 473

        if (hasIris) {
            val leftIris  = landmarks[468]
            val rightIris = landmarks[473]

            val avgIrisX = (leftIris.x() + rightIris.x()) / 2f
            val avgIrisY = (leftIris.y() + rightIris.y()) / 2f

            val screenWidth  = context.resources.displayMetrics.widthPixels
            val screenHeight = context.resources.displayMetrics.heightPixels

            // Mirror X for front-facing camera
            gazeX = (1.0f - avgIrisX) * screenWidth
            gazeY = avgIrisY * screenHeight
        }

        // ── 2. Blink detection via EAR ──
        val leftEAR  = computeEAR(landmarks, LEFT_EYE)
        val rightEAR = computeEAR(landmarks, RIGHT_EYE)
        val avgEAR   = (leftEAR + rightEAR) / 2f

        val now = System.currentTimeMillis()
        var blinkDurationMs: Long = 0

        if (avgEAR < EAR_THRESHOLD) {
            // Eyes are closing / closed
            if (!eyesClosed) {
                eyesClosed = true
                blinkStartTimeMs = now
            }
        } else {
            // Eyes have opened
            if (eyesClosed) {
                blinkDurationMs = now - blinkStartTimeMs
                eyesClosed = false
            }
        }

        // ── 3. Emit to Flutter ──
        val payload = hashMapOf<String, Any>(
            "x"         to gazeX,
            "y"         to gazeY,
            "timestamp" to now / 1000.0,
            "ear"       to avgEAR,
        )
        if (blinkDurationMs > 0) {
            payload["blink_duration_ms"] = blinkDurationMs
        }

        mainHandler.post {
            eventSink?.success(payload)
        }
    }

    // ── Eye Aspect Ratio ───────────────────────────────────────────────
    // EAR = (|p2-p6| + |p3-p5|) / (2 * |p1-p4|)
    // Where p1..p6 are the 6 eye landmarks in order:
    //   p1=outer corner, p2=top-outer, p3=top-inner,
    //   p4=inner corner, p5=bot-inner, p6=bot-outer

    private fun computeEAR(landmarks: List<NormalizedLandmark>, indices: IntArray): Float {
        val p1 = landmarks[indices[0]]
        val p2 = landmarks[indices[1]]
        val p3 = landmarks[indices[2]]
        val p4 = landmarks[indices[3]]
        val p5 = landmarks[indices[4]]
        val p6 = landmarks[indices[5]]

        val vertical1 = dist(p2, p6)
        val vertical2 = dist(p3, p5)
        val horizontal = dist(p1, p4)

        return if (horizontal > 0f) (vertical1 + vertical2) / (2f * horizontal) else 0f
    }

    private fun dist(a: NormalizedLandmark, b: NormalizedLandmark): Float {
        val dx = a.x() - b.x()
        val dy = a.y() - b.y()
        return sqrt(dx * dx + dy * dy)
    }

    // ── EventChannel StreamHandler ─────────────────────────────────────

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun stop() {
        faceLandmarker?.close()
        faceLandmarker = null
    }
}
