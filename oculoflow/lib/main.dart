import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'services/eye_tracker_service.dart';
import 'services/demo_manager.dart';
import 'services/accessibility_bridge.dart';
import 'widgets/gaze_cursor.dart';
import 'widgets/rest_mode_toggle.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const OculoFlowApp());
}

class OculoFlowApp extends StatelessWidget {
  const OculoFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OculoFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0E21),
        fontFamily: 'Roboto',
        colorSchemeSeed: Colors.cyan,
        useMaterial3: true,
      ),
      home: const OculoFlowHome(),
    );
  }
}

class OculoFlowHome extends StatefulWidget {
  const OculoFlowHome({super.key});

  @override
  State<OculoFlowHome> createState() => _OculoFlowHomeState();
}

class _OculoFlowHomeState extends State<OculoFlowHome> {
  final EyeTrackerService _tracker = EyeTrackerService();
  late DemoManager _demoManager;
  bool _isTracking = false;
  bool _serviceEnabled = false;

  @override
  void initState() {
    super.initState();
    _demoManager = DemoManager(_tracker);
    _checkAccessibilityService();
  }

  Future<void> _checkAccessibilityService() async {
    final enabled = await AccessibilityBridge.isServiceEnabled();
    setState(() => _serviceEnabled = enabled);
  }

  Future<void> _startTracking() async {
    await _tracker.startTracking();
    final screenHeight = MediaQuery.of(context).size.height;
    _demoManager.start(screenHeight);
    setState(() => _isTracking = true);
  }

  Future<void> _stopTracking() async {
    _demoManager.stop();
    await _tracker.stopTracking();
    setState(() => _isTracking = false);
  }

  @override
  void dispose() {
    _demoManager.dispose();
    _tracker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // ── Main UI ──
          _isTracking ? _buildTrackingOverlay() : _buildSetupScreen(),

          // ── Gaze Cursor (only during tracking) ──
          if (_isTracking)
            ValueListenableBuilder<GazePoint?>(
              valueListenable: _demoManager.gazeNotifier,
              builder: (context, point, _) {
                if (point == null) return const SizedBox.shrink();
                return GazeCursor(
                  x: point.x,
                  y: point.y,
                  screenHeight: MediaQuery.of(context).size.height,
                  isRestMode: _demoManager.restModeNotifier.value,
                );
              },
            ),

          // ── Rest Mode Toggle (only during tracking) ──
          if (_isTracking)
            RestModeToggle(
              isRestMode: _demoManager.restModeNotifier.value,
              onToggle: () {
                _demoManager.toggleRestMode();
                setState(() {});
              },
              gazeStream: _tracker.gazeStream,
            ),

          // ── Action Feedback Toast ──
          if (_isTracking)
            Positioned(
              bottom: 80,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<String?>(
                valueListenable: _demoManager.actionFeedback,
                builder: (context, action, _) {
                  if (action == null) return const SizedBox.shrink();
                  return Center(
                    child: AnimatedOpacity(
                      opacity: 1.0,
                      duration: const Duration(milliseconds: 300),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.cyanAccent.withOpacity(0.5)),
                        ),
                        child: Text(
                          action,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  // ── Setup Screen ─────────────────────────────────────────────────────

  Widget _buildSetupScreen() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A0E21), Color(0xFF1A1A2E), Color(0xFF16213E)],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Colors.cyanAccent, Colors.blueAccent],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.cyanAccent.withOpacity(0.4),
                        blurRadius: 30,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.visibility,
                    size: 48,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'OculoFlow',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Eye-Controlled Navigation',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withOpacity(0.6),
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 48),

                // Accessibility Service Status
                _buildStatusCard(
                  icon: _serviceEnabled
                      ? Icons.check_circle
                      : Icons.warning_amber_rounded,
                  iconColor: _serviceEnabled ? Colors.greenAccent : Colors.amber,
                  title: 'Accessibility Service',
                  subtitle: _serviceEnabled
                      ? 'Enabled — gesture injection ready'
                      : 'Required for app control. Tap to enable.',
                  onTap: _serviceEnabled
                      ? null
                      : () async {
                          await AccessibilityBridge.openAccessibilitySettings();
                        },
                ),
                const SizedBox(height: 16),

                // Zone Guide
                _buildStatusCard(
                  icon: Icons.grid_view_rounded,
                  iconColor: Colors.cyanAccent,
                  title: 'Control Zones',
                  subtitle:
                      '👁️ Top 20%: Back  •  Middle: Select  •  Bottom 20%: Next Reel',
                  onTap: null,
                ),
                const SizedBox(height: 16),

                // Blink Guide
                _buildStatusCard(
                  icon: Icons.touch_app,
                  iconColor: Colors.purpleAccent,
                  title: 'Blink Actions',
                  subtitle:
                      'Short blink: Tap  •  Long blink: Zone action  •  Sustained: Rest',
                  onTap: null,
                ),
                const SizedBox(height: 40),

                // Start Button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _serviceEnabled ? _startTracking : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.cyanAccent,
                      foregroundColor: Colors.black,
                      disabledBackgroundColor: Colors.grey[800],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 8,
                      shadowColor: Colors.cyanAccent.withOpacity(0.4),
                    ),
                    child: const Text(
                      'START TRACKING',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                ),
                if (!_serviceEnabled) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Enable Accessibility Service first',
                    style: TextStyle(
                      color: Colors.amber.withOpacity(0.7),
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.arrow_forward_ios,
                  color: Colors.white.withOpacity(0.3), size: 16),
          ],
        ),
      ),
    );
  }

  // ── Tracking Overlay ─────────────────────────────────────────────────

  Widget _buildTrackingOverlay() {
    return Container(
      color: Colors.transparent,
      child: SafeArea(
        child: Column(
          children: [
            // ── Top zone indicator ──
            Container(
              height: MediaQuery.of(context).size.height * 0.20,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.orange.withOpacity(0.08),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Center(
                child: Text(
                  '⬅️ BACK ZONE',
                  style: TextStyle(
                    color: Colors.orange.withOpacity(0.4),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ),

            // ── Middle ──
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ValueListenableBuilder<bool>(
                      valueListenable: _demoManager.restModeNotifier,
                      builder: (context, isResting, _) {
                        return Text(
                          isResting ? '😴 REST MODE' : '👁️ TRACKING',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: isResting
                                ? Colors.amber.withOpacity(0.6)
                                : Colors.cyanAccent.withOpacity(0.6),
                            letterSpacing: 3,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    // Stop button (touch-activated for caregiver)
                    ElevatedButton.icon(
                      onPressed: _stopTracking,
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('STOP'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.withOpacity(0.8),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Bottom zone indicator ──
            Container(
              height: MediaQuery.of(context).size.height * 0.20,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.greenAccent.withOpacity(0.08),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Center(
                child: Text(
                  '⬆️ SWIPE ZONE',
                  style: TextStyle(
                    color: Colors.greenAccent.withOpacity(0.4),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
