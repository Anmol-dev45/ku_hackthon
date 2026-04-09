import 'dart:async';
import 'dart:ui';
import 'package:flutter/services.dart';
import '../utils/one_euro_filter.dart';
import 'blink_detector.dart';

/// Represents a gaze point on the screen.
class GazePoint {
  final double x;
  final double y;
  final double ear; // Eye Aspect Ratio (for debugging/UI)
  final DateTime timestamp;

  GazePoint(this.x, this.y, this.timestamp, {this.ear = 0.0});

  @override
  String toString() => 'GazePoint(x: ${x.toStringAsFixed(1)}, y: ${y.toStringAsFixed(1)}, ear: ${ear.toStringAsFixed(3)})';
}

/// Service that manages the eye tracking pipeline:
///   Native MediaPipe → One Euro Filter → Snap-to-Button → GazePoint stream
///   Native Blink EAR → BlinkDetector → BlinkEvent stream
class EyeTrackerService {
  static const EventChannel _gazeEventChannel = EventChannel('com.oculoflow/gaze_stream');
  static const MethodChannel _configChannel = MethodChannel('com.oculoflow/tracker_config');

  final OneEuroFilter2D _filter = OneEuroFilter2D(
    freq: 60.0,
    minCutoff: 1.0,
    beta: 0.05,
  );

  final BlinkDetector _blinkDetector = BlinkDetector();

  StreamSubscription? _rawGazeSubscription;
  final StreamController<GazePoint> _smoothedGazeController =
      StreamController<GazePoint>.broadcast();

  /// Snap-to-Button magnetism radius (Core Constraint #3).
  static const double _snapRadius = 60.0;
  List<Rect> _interactiveRegions = [];

  /// Smoothed, magnetism-applied gaze coordinates.
  Stream<GazePoint> get gazeStream => _smoothedGazeController.stream;

  /// Classified, intentional blink events (involuntary filtered out).
  Stream<BlinkEvent> get blinkStream => _blinkDetector.blinkStream;

  /// Starts the tracking session by initializing the native MediaPipe tracker
  /// and subscribing to the gaze EventChannel.
  Future<void> startTracking() async {
    try {
      await _configChannel.invokeMethod('initialize', {
        'iris_refinement': true,
        'model_complexity': 0, // 0 = Lite model for mid-range devices
      });

      _rawGazeSubscription = _gazeEventChannel
          .receiveBroadcastStream()
          .listen(_onNativeGazeEvent);
    } on PlatformException catch (e) {
      print("OculoFlow: Failed to start tracking — ${e.message}");
    }
  }

  /// Stops tracking and releases native resources.
  Future<void> stopTracking() async {
    await _rawGazeSubscription?.cancel();
    _rawGazeSubscription = null;
    await _configChannel.invokeMethod('stop');
  }

  /// Updates the interactive regions for UI Magnetism.
  /// Call this whenever the on-screen button layout changes.
  void updateInteractiveRegions(List<Rect> regions) {
    _interactiveRegions = regions;
  }

  // ── Internal pipeline ────────────────────────────────────────────────

  void _onNativeGazeEvent(dynamic data) {
    final double rawX = (data['x'] as num).toDouble();
    final double rawY = (data['y'] as num).toDouble();
    final double timestamp = (data['timestamp'] as num).toDouble();
    final double ear = (data['ear'] as num?)?.toDouble() ?? 0.0;

    // Forward blink events to the BlinkDetector
    final blinkMs = data['blink_duration_ms'] as int?;
    if (blinkMs != null && blinkMs > 0) {
      _blinkDetector.onBlinkDetected(blinkMs);
    }

    // ── 1. One Euro Filter smoothing ──
    final smoothed = _filter.filter(rawX, rawY, timestamp: timestamp);
    double finalX = smoothed.x;
    double finalY = smoothed.y;

    // ── 2. Snap-to-Button magnetism ──
    for (final region in _interactiveRegions) {
      final center = region.center;
      final distance = (Offset(finalX, finalY) - center).distance;
      if (distance <= _snapRadius) {
        finalX = center.dx;
        finalY = center.dy;
        break;
      }
    }

    _smoothedGazeController.add(GazePoint(
      finalX,
      finalY,
      DateTime.fromMillisecondsSinceEpoch((timestamp * 1000).toInt()),
      ear: ear,
    ));
  }

  void dispose() {
    _smoothedGazeController.close();
    _blinkDetector.dispose();
    _rawGazeSubscription?.cancel();
  }
}

