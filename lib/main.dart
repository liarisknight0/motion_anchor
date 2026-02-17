import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart'; // <--- CORRECTED IMPORT
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:sensors_plus/sensors_plus.dart';

// ==========================================
// 1. THE CONTROLLER (WITH TEST MODE SWITCH)
// ==========================================
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Motion Anchor',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.deepPurple,
      ),
      home: const DashboardScreen(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isOverlayActive = false;
  bool _isTestMode = true; // Default to test mode ON for easy debugging

  Future<void> _toggleOverlay() async {
    if (await FlutterOverlayWindow.isActive()) {
      await FlutterOverlayWindow.closeOverlay();
      setState(() => _isOverlayActive = false);
      return;
    }

    if (!await FlutterOverlayWindow.isPermissionGranted()) {
      await FlutterOverlayWindow.requestPermission();
      return;
    }

    // FIX: Removed positionGravity.fill. Use center with fullCover.
    await FlutterOverlayWindow.showOverlay(
      height: WindowSize.fullCover,
      width: WindowSize.fullCover,
      flag: OverlayFlag.clickThrough,
      alignment: OverlayAlignment.center, // <--- Use center or topLeft
      visibility: NotificationVisibility.visibilityPublic,
    );

    await FlutterOverlayWindow.shareData({"isTestMode": _isTestMode});
    setState(() => _isOverlayActive = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Motion Anchor Control")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SwitchListTile(
              title: const Text("Room Test Mode (Tilt Phone)"),
              subtitle: const Text("Uses Gyroscope instead of Accelerometer"),
              value: _isTestMode,
              onChanged: (value) => setState(() => _isTestMode = value),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _toggleOverlay,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isOverlayActive ? Colors.red : Colors.green,
                padding: const EdgeInsets.all(20),
              ),
              child: Text(
                _isOverlayActive ? "STOP ANCHOR" : "START ANCHOR",
                style: const TextStyle(color: Colors.white, fontSize: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 2. THE "APPLE-LIKE" MOTION ENGINE
// ==========================================
@pragma("vm:entry-point")
void overlayMain() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: SizedBox.expand(
      child: MotionOverlayWidget(),
    ),
  ));
}

class MotionOverlayWidget extends StatefulWidget {
  const MotionOverlayWidget({super.key});

  @override
  State<MotionOverlayWidget> createState() => _MotionOverlayWidgetState();
}

class _MotionOverlayWidgetState extends State<MotionOverlayWidget> with TickerProviderStateMixin {
  bool _isTestMode = false;
  late AnimationController _xController;
  late AnimationController _yController;
  StreamSubscription? _sensorSubscription;

  @override
  void initState() {
    super.initState();
    _xController = AnimationController(vsync: this)..addListener(() => setState(() {}));
    _yController = AnimationController(vsync: this)..addListener(() => setState(() {}));
    _listenForMessages();
  }

  void _listenForMessages() {
    FlutterOverlayWindow.overlayListener.listen((data) {
      final bool testMode = data['isTestMode'] ?? false;
      setState(() => _isTestMode = testMode);
      _startSensors();
    });
  }

  void _startSensors() {
    _sensorSubscription?.cancel();

    final stream = _isTestMode ? gyroscopeEventStream() : userAccelerometerEventStream();

    _sensorSubscription = stream.listen((event) {
      double targetX, targetY;

      if (_isTestMode) {
        final gyroEvent = event as GyroscopeEvent;
        targetX = gyroEvent.y * 50;
        targetY = gyroEvent.x * -50;
      } else {
        final accelEvent = event as UserAccelerometerEvent;
        targetX = accelEvent.x * -30;
        targetY = accelEvent.y * 30;
      }

      final spring = SpringDescription(mass: 1, stiffness: 100, damping: 20);
      _xController.animateWith(SpringSimulation(spring, _xController.value, targetX, 0));
      _yController.animateWith(SpringSimulation(spring, _yController.value, targetY, 0));
    });
  }

  @override
  void dispose() {
    _xController.dispose();
    _yController.dispose();
    _sensorSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    const int columns = 7;
    const int rows = 12;

    final double horizontalSpacing = size.width / (columns + 1);
    final double verticalSpacing = size.height / (rows + 1);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        // DEBUG: Keeping the debug color for now. Change to Colors.transparent later.
        color: Colors.pink.withAlpha(50), // Changed to Pink for better distinction
        width: double.infinity,
        height: double.infinity,
        child: Stack(
          children: [
            Center(
              child: Container(
                width: 150,
                height: 150,
                color: Colors.deepOrange.withAlpha(150), // Debugging color
                child: const Center(
                  child: Text(
                    "DEBUG OVERLAY",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ),
            ),

            for (int c = 0; c < columns; c++)
              for (int r = 0; r < rows; r++)
                _buildDebugDot(
                  horizontalSpacing * (c + 1),
                  verticalSpacing * (r + 1),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildDebugDot(double baseX, double baseY) {
    final double currentX = _xController.value;
    final double currentY = _yController.value;

    return Positioned(
      left: baseX + currentX - (15 / 2),
      top: baseY + currentY - (15 / 2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: Container(
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              color: Colors.greenAccent.withAlpha(200), // Debug dot color
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}