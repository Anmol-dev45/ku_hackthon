import 'dart:async';
import 'package:flutter/widgets.dart';
import 'blink_detector.dart';
import 'eye_tracker_service.dart';
import 'accessibility_bridge.dart';

/// Screen zone classification for gaze-to-action mapping.
enum GazeZone { top, middle, bottom }

/// DemoManager — the brain that maps eye tracker output to accessibility actions.
///
/// Logic (from spec):
///   • Gaze in Bottom 20% + Long Blink (≥300ms) → SWIPE_REEL (next reel)
///   • Gaze in Top 20%   + Long Blink (≥300ms) → GO_BACK
///   • Gaze anywhere     + Short Blink (150-300ms) → SELECT (center tap)
///
/// Rest Mode:
///   When activated, all tracking input is ignored. The user can toggle
///   rest mode via a dedicated on-screen button (blink-activated).
class DemoManager {
  final EyeTrackerService _tracker;

  // Current state
  GazeZone _currentZone = GazeZone.middle;
  GazePoint? _lastGazePoint;
  bool _restMode = false;
  double _screenHeight = 0;

  // Subscriptions
  StreamSubscription? _gazeSub;
  StreamSubscription? _blinkSub;

  // Callbacks for UI updates
  final ValueNotifier<GazePoint?> gazeNotifier = ValueNotifier(null);
  final ValueNotifier<bool> restModeNotifier = ValueNotifier(false);
  final ValueNotifier<String?> actionFeedback = ValueNotifier(null);

  // Cooldown to prevent rapid-fire actions
  DateTime _lastActionTime = DateTime(2000);
  static const Duration _actionCooldown = Duration(milliseconds: 800);

  DemoManager(this._tracker);

  /// Start listening to gaze and blink streams.
  void start(double screenHeight) {
    _screenHeight = screenHeight;

    _gazeSub = _tracker.gazeStream.listen(_onGaze);
    _blinkSub = _tracker.blinkStream.listen(_onBlink);
  }

  /// Stop all listeners.
  void stop() {
    _gazeSub?.cancel();
    _blinkSub?.cancel();
  }

  /// Toggle rest mode on/off.
  void toggleRestMode() {
    _restMode = !_restMode;
    restModeNotifier.value = _restMode;
    actionFeedback.value = _restMode ? '😴 Rest Mode ON' : '👁️ Tracking Resumed';
  }

  // ── Internal handlers ────────────────────────────────────────────────

  void _onGaze(GazePoint point) {
    if (_restMode) return;

    _lastGazePoint = point;
    gazeNotifier.value = point;

    // Classify the gaze zone
    if (_screenHeight > 0) {
      final relativeY = point.y / _screenHeight;
      if (relativeY >= 0.80) {
        _currentZone = GazeZone.bottom;
      } else if (relativeY <= 0.20) {
        _currentZone = GazeZone.top;
      } else {
        _currentZone = GazeZone.middle;
      }
    }
  }

  void _onBlink(BlinkEvent blink) {
    if (_restMode) return;

    // Cooldown check
    final now = DateTime.now();
    if (now.difference(_lastActionTime) < _actionCooldown) return;

    switch (blink.type) {
      case BlinkType.longBlink:
        _handleLongBlink();
        break;
      case BlinkType.shortBlink:
        _handleShortBlink();
        break;
      case BlinkType.sustained:
        // Sustained close (>800ms) → auto-activate rest mode
        toggleRestMode();
        break;
      case BlinkType.involuntary:
        // Should never arrive here (filtered by BlinkDetector), but guard anyway
        break;
    }

    _lastActionTime = now;
  }

  void _handleLongBlink() {
    switch (_currentZone) {
      case GazeZone.bottom:
        // Bottom 20% + Long Blink → Swipe to next reel
        AccessibilityBridge.swipeReel();
        actionFeedback.value = '⬆️ SWIPE REEL';
        break;
      case GazeZone.top:
        // Top 20% + Long Blink → Go back
        AccessibilityBridge.goBack();
        actionFeedback.value = '⬅️ GO BACK';
        break;
      case GazeZone.middle:
        // Middle zone + Long Blink → Select / pause
        AccessibilityBridge.selectCenter();
        actionFeedback.value = '👆 SELECT';
        break;
    }
  }

  void _handleShortBlink() {
    // Short blink in any zone → tap at current gaze position
    if (_lastGazePoint != null) {
      AccessibilityBridge.tapAt(_lastGazePoint!.x, _lastGazePoint!.y);
      actionFeedback.value = '👆 TAP';
    }
  }

  void dispose() {
    stop();
    gazeNotifier.dispose();
    restModeNotifier.dispose();
    actionFeedback.dispose();
  }
}
