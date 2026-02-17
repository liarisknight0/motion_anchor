import 'dart:async';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
// REMOVED: Unused 'flutter_overlay_window' import

// 1. THE ENTRY POINT
@pragma("vm:entry-point")
void overlayMain() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: MotionOverlayWidget(),
  ));
}

// 2. THE FLOATING WIDGET
class MotionOverlayWidget extends StatefulWidget {
  const MotionOverlayWidget({super.key});

  @override
  State<MotionOverlayWidget> createState() => _MotionOverlayWidgetState();
}

class _MotionOverlayWidgetState extends State<MotionOverlayWidget> {
  double _x = 0;
  double _y = 0;
  StreamSubscription? _subscription;

  final double sensitivity = 20.0;
  final double friction = 0.1;

  @override
  void initState() {
    super.initState();
    _startSensors();
  }

  void _startSensors() {
    _subscription = userAccelerometerEventStream().listen((event) {
      setState(() {
        double targetX = event.x * -sensitivity;
        double targetY = event.y * sensitivity;
        _x += (targetX - _x) * friction;
        _y += (targetY - _y) * friction;
      });
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      // FIXED: .withOpacity is deprecated. Used .withValues(alpha: ...)
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          _buildDot(size.width * 0.2, size.height * 0.2),
          _buildDot(size.width * 0.8, size.height * 0.2),
          _buildDot(size.width * 0.5, size.height * 0.5),
          _buildDot(size.width * 0.2, size.height * 0.8),
          _buildDot(size.width * 0.8, size.height * 0.8),
        ],
      ),
    );
  }

  Widget _buildDot(double baseX, double baseY) {
    return Positioned(
      left: baseX + _x,
      top: baseY + _y,
      child: Container(
        width: 15,
        height: 15,
        decoration: BoxDecoration(
          // FIXED: Used new color standard
          color: Colors.black.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}