import 'package:flutter/material.dart';

/// Floating gaze cursor that follows the user's eye position.
///
/// Renders as a pulsing semi-transparent circle with a crosshair center.
/// Changes color based on gaze zone:
///   • Top 20%    → orange (GO BACK zone)
///   • Middle     → cyan (neutral)
///   • Bottom 20% → green (SWIPE zone)
class GazeCursor extends StatelessWidget {
  final double x;
  final double y;
  final double screenHeight;
  final bool isRestMode;

  const GazeCursor({
    super.key,
    required this.x,
    required this.y,
    required this.screenHeight,
    this.isRestMode = false,
  });

  Color get _cursorColor {
    if (isRestMode) return Colors.grey.withOpacity(0.4);
    final relativeY = screenHeight > 0 ? y / screenHeight : 0.5;
    if (relativeY <= 0.20) return Colors.orange;
    if (relativeY >= 0.80) return Colors.greenAccent;
    return Colors.cyanAccent;
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: x - 24,
      top: y - 24,
      child: IgnorePointer(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _cursorColor.withOpacity(0.2),
            border: Border.all(color: _cursorColor, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: _cursorColor.withOpacity(0.4),
                blurRadius: 16,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _cursorColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
