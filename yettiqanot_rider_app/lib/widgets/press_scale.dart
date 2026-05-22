import 'package:flutter/widgets.dart';

/// Subtle "bounce" animation on press for any child widget.
///
/// Uses raw pointer events so it doesn't interfere with button gestures.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
    this.duration = const Duration(milliseconds: 90),
    this.curve = Curves.easeOut,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;
  final Duration duration;
  final Curve curve;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (!mounted) return;
    if (_pressed == v) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: enabled ? (_) => _setPressed(true) : null,
      onPointerUp: enabled ? (_) => _setPressed(false) : null,
      onPointerCancel: enabled ? (_) => _setPressed(false) : null,
      child: AnimatedScale(
        scale: (enabled && _pressed) ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: widget.curve,
        child: widget.child,
      ),
    );
  }
}

