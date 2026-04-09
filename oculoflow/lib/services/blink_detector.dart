import 'dart:async';

/// Classifies blinks into intentional actions based on duration.
///
/// This is the core of the "Blink-to-Act" system. Instead of dwell-time
/// (which causes eye fatigue/dryness), users perform purposeful blinks
/// to trigger actions — ensuring they lubricate their eyes while navigating.
///
/// Blink classification:
///   - Involuntary blink:  < 150ms  → ignored (natural reflex)
///   - Short blink:        150–300ms → "SELECT" / tap action
///   - Long blink:         300–800ms → "SWIPE_REEL" / contextual action
///   - Sustained close:    > 800ms   → "REST" / pause tracking
enum BlinkType { involuntary, shortBlink, longBlink, sustained }

class BlinkEvent {
  final BlinkType type;
  final int durationMs;
  final DateTime timestamp;

  BlinkEvent({required this.type, required this.durationMs, required this.timestamp});

  @override
  String toString() => 'BlinkEvent($type, ${durationMs}ms)';
}

/// Detects and classifies blinks from EAR (Eye Aspect Ratio) data
/// reported by the native GazeTracker.
class BlinkDetector {
  // Duration thresholds (milliseconds)
  static const int _involuntaryMaxMs = 150;
  static const int _shortBlinkMaxMs  = 300;
  static const int _longBlinkMaxMs   = 800;

  // Debounce: minimum gap between two accepted blinks to prevent
  // double-triggering from eyelid flutter.
  static const int _debounceMs = 400;

  DateTime? _lastBlinkTime;

  final StreamController<BlinkEvent> _blinkController =
      StreamController<BlinkEvent>.broadcast();

  /// Stream of classified blink events (involuntary blinks are filtered out).
  Stream<BlinkEvent> get blinkStream => _blinkController.stream;

  /// Call this whenever the native layer reports a completed blink.
  /// [durationMs] is the blink duration measured on the native side.
  void onBlinkDetected(int durationMs) {
    final now = DateTime.now();

    // Debounce check
    if (_lastBlinkTime != null &&
        now.difference(_lastBlinkTime!).inMilliseconds < _debounceMs) {
      return; // Too soon after last blink — ignore.
    }

    final type = _classify(durationMs);

    // Filter out involuntary blinks — they are natural and not intentional.
    if (type == BlinkType.involuntary) return;

    _lastBlinkTime = now;
    _blinkController.add(BlinkEvent(
      type: type,
      durationMs: durationMs,
      timestamp: now,
    ));
  }

  BlinkType _classify(int durationMs) {
    if (durationMs < _involuntaryMaxMs) return BlinkType.involuntary;
    if (durationMs < _shortBlinkMaxMs)  return BlinkType.shortBlink;
    if (durationMs < _longBlinkMaxMs)   return BlinkType.longBlink;
    return BlinkType.sustained;
  }

  void dispose() {
    _blinkController.close();
  }
}
