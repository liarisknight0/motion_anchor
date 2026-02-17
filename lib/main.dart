import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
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
  bool _isTestMode = false; // Our new simulator switch

  Future<void> _toggleOverlay() async {
    // First, check if the overlay is already running and close it
    if (await FlutterOverlayWindow.isActive()) {
      await FlutterOverlayWindow.closeOverlay();
      setState(() => _isOverlayActive = false);
      return;
    }

    // Now, request permission if needed
    if (!await FlutterOverlayWindow.isPermissionGranted()) {
      await FlutterOverlayWindow.requestPermission();
      return;
    }

    // Start the overlay and pass the test mode value to it
    await FlutterOverlayWindow.showOverlay(
      height: WindowSize.fullCover,
      width: WindowSize.fullCover,
      flag: OverlayFlag.clickThrough,
      // We are sending a message to the overlay with our test mode setting!
      data: {"isTestMode": _isTestMode},
    );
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
            // Test Mode Switch
            SwitchListTile(
              title: const Text("Room Test Mode (Tilt)"),
              subtitle: const Text("Uses Gyroscope instead of Accelerometer"),
              value: _isTestMode,
              onChanged: (value) {
                setState(() => _isTestMode = value);
              },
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

class _MotionOverlayWidgetState extends State<MotionOverlayWidget> with SingleTickerProviderStateMixin {
  // STATE
  bool _isTestMode = false;
  late AnimationController _controller;
  late SpringSimulation _xSimulation;
  late SpringSimulation _ySimulation;
  StreamSubscription? _sensorSubscription;

  @override
  void initState() {
    super.initState();
    _setupPhysics();
    _listenForMessages();
    // The sensor will be started after we receive the test mode message
  }

  void _setupPhysics() {
    // A spring that feels "heavy" and settles quickly
    final spring = SpringDescription(mass: 1, stiffness: 100, damping: 20);
    _xSimulation = SpringSimulation(spring, 0, 0, 0);
    _ySimulation = SpringSimulation(spring, 0, 0, 0);

    // This controller drives the animation at 60fps
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))
      ..addListener(() => setState(() {})); // Redraw on every frame
    _controller.repeat();
  }

  void _listenForMessages() {
    // The main app sends a message with the test mode setting
    FlutterOverlayWindow.overlayListener.listen((data) {
      final bool testMode = data['isTestMode'] ?? false;
      setState(() => _isTestMode = testMode);
      _startSensors(); // Now we can start the correct sensor
    });
  }

  void _startSensors() {
    _sensorSubscription?.cancel(); // Cancel any old sensor streams

    if (_isTestMode) {
      // --- TEST MODE: Use Gyroscope for tilting simulation ---
      _sensorSubscription = gyroscopeEventStream().listen((event) {
        // Map tilt to movement (adjust multiplier for more/less sensitivity)
        _xSimulation.target = event.y * 50;
        _ySimulation.target = event.x * -50;
      });
    } else {
      // --- REAL MODE: Use Accelerometer for car movement ---
      _sensorSubscription = userAccelerometerEventStream().listen((event) {
        // Inverted for inertia effect
        _xSimulation.target = event.x * -30;
        _ySimulation.target = event.y * 30;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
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
    // The current position is read from our spring simulation
    final double currentX = _xSimulation.x(_controller.value);
    final double currentY = _ySimulation.y(_controller.value);

    return Positioned(
      left: baseX + currentX,
      top: baseY + currentY,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: BackdropFilter(
          // This creates the "frosted glass" effect
          filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}