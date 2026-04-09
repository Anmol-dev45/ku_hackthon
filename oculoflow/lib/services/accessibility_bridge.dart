import 'package:flutter/services.dart';

/// Dart-side bridge to the Android OculoAccessibilityService.
///
/// Sends broadcast intents to the native AccessibilityService which then
/// uses dispatchGesture() to inject real touch events into third-party apps.
class AccessibilityBridge {
  static const MethodChannel _channel =
      MethodChannel('com.oculoflow/accessibility');

  /// Swipe to next reel — 500ms vertical swipe (bottom → top).
  static Future<void> swipeReel() async {
    await _channel.invokeMethod('sendAction', {'action': 'SWIPE_REEL'});
  }

  /// Tap the center of the screen — select/pause/like.
  static Future<void> selectCenter() async {
    await _channel.invokeMethod('sendAction', {'action': 'SELECT'});
  }

  /// System back navigation.
  static Future<void> goBack() async {
    await _channel.invokeMethod('sendAction', {'action': 'GO_BACK'});
  }

  /// Tap at specific screen coordinates.
  static Future<void> tapAt(double x, double y) async {
    await _channel.invokeMethod('sendAction', {
      'action': 'TAP_AT',
      'x': x,
      'y': y,
    });
  }

  /// Check if the accessibility service is currently enabled.
  static Future<bool> isServiceEnabled() async {
    final result = await _channel.invokeMethod<bool>('isServiceEnabled');
    return result ?? false;
  }

  /// Open the system Accessibility Settings so the user can enable OculoFlow.
  static Future<void> openAccessibilitySettings() async {
    await _channel.invokeMethod('openAccessibilitySettings');
  }
}
