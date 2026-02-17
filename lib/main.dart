import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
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

    await FlutterOverlayWindow.showOverlay(
      height: WindowSize.fullCover,
      width: WindowSize.fullCover,
      flag: OverlayFlag.clickThrough,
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
    home: MotionOverlayWidget(),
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

    final stream = _isTestMode ? gyroscopeEvents : userAccelerometerEvents;

    _sensorSubscription = stream.listen((event) {
      // THE FIX IS HERE: We cast the event to its specific type.
      double targetX, targetY;

      if (_isTestMode) {
        // We now know the event is a GyroscopeEvent
        final gyroEvent = event as GyroscopeEvent;
        targetX = gyroEvent.y * 50;
        targetY = gyroEvent.x * -50;
      } else {
        // We now know the event is a UserAccelerometerEvent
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
    const int columns = 5;
    const int rows = 9;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          for (int c = 0; c < columns; c++)
            for (int r = 0; r < rows; r++)
              _buildBlurredDot(
                size.width / (columns - 1) * c,
                size.height / (rows - 1) * r,
              ),
        ],
      ),
    );
  }

  Widget _buildBlurredDot(double baseX, double baseY) {
    final double currentX = _xController.value;
    final double currentY = _yController.value;

    return Positioned(
      left: baseX + currentX,
      top: baseY + currentY,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(51),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}