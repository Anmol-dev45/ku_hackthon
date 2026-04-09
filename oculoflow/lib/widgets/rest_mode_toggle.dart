import 'dart:async';
import 'package:flutter/material.dart';
import '../services/eye_tracker_service.dart';

/// Floating Rest Mode toggle button.
///
/// Per spec: "stops all tracking when looked at for 1 second."
/// This uses a 1-second gaze dwell on purpose — it's the ONLY dwell-time
/// interaction in the app, sanctioned because entering rest mode is a
/// deliberate, infrequent action where the user has already decided to rest.
///
/// Visual feedback: the button fills up with a progress ring as the
/// user gazes at it, giving clear feedback before triggering.
class RestModeToggle extends StatefulWidget {
  final bool isRestMode;
  final VoidCallback onToggle;
  final Stream<GazePoint> gazeStream;

  const RestModeToggle({
    super.key,
    required this.isRestMode,
    required this.onToggle,
    required this.gazeStream,
  });

  @override
  State<RestModeToggle> createState() => _RestModeToggleState();
}

class _RestModeToggleState extends State<RestModeToggle>
    with SingleTickerProviderStateMixin {

  final GlobalKey _buttonKey = GlobalKey();
  StreamSubscription? _gazeSub;
  bool _gazeOnButton = false;
  DateTime? _gazeStartTime;
  late AnimationController _progressController;

  static const Duration _dwellDuration = Duration(seconds: 1);
  static const double _hitRadius = 80.0; // Generous hit area for accessibility

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: _dwellDuration,
    );
    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onToggle();
        _progressController.reset();
        _gazeOnButton = false;
        _gazeStartTime = null;
      }
    });

    _gazeSub = widget.gazeStream.listen(_onGaze);
  }

  void _onGaze(GazePoint point) {
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;

    final position = box.localToGlobal(Offset.zero);
    final center = position + Offset(box.size.width / 2, box.size.height / 2);
    final distance = (Offset(point.x, point.y) - center).distance;

    if (distance <= _hitRadius) {
      if (!_gazeOnButton) {
        _gazeOnButton = true;
        _gazeStartTime = DateTime.now();
        _progressController.forward(from: 0);
      }
    } else {
      if (_gazeOnButton) {
        _gazeOnButton = false;
        _gazeStartTime = null;
        _progressController.reset();
      }
    }
  }

  @override
  void dispose() {
    _gazeSub?.cancel();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 20,
      top: MediaQuery.of(context).padding.top + 16,
      child: AnimatedBuilder(
        animation: _progressController,
        builder: (context, child) {
          return Container(
            key: _buttonKey,
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.isRestMode
                  ? Colors.amber.withOpacity(0.9)
                  : Colors.black.withOpacity(0.7),
              border: Border.all(
                color: widget.isRestMode ? Colors.amber : Colors.white54,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: (widget.isRestMode ? Colors.amber : Colors.cyan)
                      .withOpacity(0.3),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Progress ring (dwell indicator)
                if (_progressController.value > 0)
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: CircularProgressIndicator(
                      value: _progressController.value,
                      strokeWidth: 3,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        widget.isRestMode ? Colors.black87 : Colors.cyanAccent,
                      ),
                    ),
                  ),
                // Icon
                Icon(
                  widget.isRestMode ? Icons.visibility_off : Icons.visibility,
                  color: widget.isRestMode ? Colors.black87 : Colors.white,
                  size: 28,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// AnimatedBuilder — a simple shorthand for AnimatedWidget.
class AnimatedBuilder extends AnimatedWidget {
  final Widget Function(BuildContext context, Widget? child) builder;
  final Widget? child;

  const AnimatedBuilder({
    super.key,
    required Animation<double> animation,
    required this.builder,
    this.child,
  }) : super(listenable: animation);

  @override
  Widget build(BuildContext context) {
    return builder(context, child);
  }
}
