import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'trip_driver_car_marker.dart';

/// Driver car with smooth [Tween] rotation when [headingDeg] changes.
class AnimatedDriverCarMarker extends StatefulWidget {
  const AnimatedDriverCarMarker({
    super.key,
    this.headingDeg,
    this.scale = 1,
  });

  final double? headingDeg;
  final double scale;

  @override
  State<AnimatedDriverCarMarker> createState() =>
      _AnimatedDriverCarMarkerState();
}

class _AnimatedDriverCarMarkerState extends State<AnimatedDriverCarMarker>
    with SingleTickerProviderStateMixin {
  late AnimationController _rotationController;
  late Animation<double> _headingAnimation;
  double _displayHeading = 0;

  @override
  void initState() {
    super.initState();
    _displayHeading = _normalize(widget.headingDeg ?? 0);
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _headingAnimation = AlwaysStoppedAnimation(_displayHeading);
    _rotationController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant AnimatedDriverCarMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.headingDeg;
    if (next == null || !next.isFinite) return;
    final target = _shortestTarget(_displayHeading, _normalize(next));
    if ((target - _displayHeading).abs() < 0.5 &&
        !_rotationController.isAnimating) {
      return;
    }
    final from = _displayHeading;
    _headingAnimation = Tween<double>(begin: from, end: target).animate(
      CurvedAnimation(parent: _rotationController, curve: Curves.easeInOut),
    );
    _rotationController.forward(from: 0).whenComplete(() {
      if (mounted) _displayHeading = target;
    });
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  static double _normalize(double deg) {
    var d = deg % 360;
    if (d < 0) d += 360;
    return d;
  }

  static double _shortestTarget(double from, double to) {
    var delta = (to - from) % 360;
    if (delta > 180) delta -= 360;
    if (delta < -180) delta += 360;
    return from + delta;
  }

  double get _animatedHeading =>
      _rotationController.isAnimating ? _headingAnimation.value : _displayHeading;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: _animatedHeading * math.pi / 180,
      child: TripDriverCarMarker(
        headingDeg: 0,
        scale: widget.scale,
      ),
    );
  }
}
