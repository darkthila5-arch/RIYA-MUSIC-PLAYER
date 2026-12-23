import 'dart:math';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'audio.dart';

/// Animated bars that move while music plays (decorative, not real FFT).
class Visualizer extends StatefulWidget {
  const Visualizer({super.key});
  @override
  State<Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<Visualizer>
    with SingleTickerProviderStateMixin {
  late final wave =
      AnimationController(vsync: this, duration: const Duration(seconds: 4));
  late final sub = handler.player.playerStateStream.listen((s) {
    final active = s.playing && s.processingState == ProcessingState.ready;
    if (active && !wave.isAnimating) wave.repeat();
    if (!active) wave.stop();
  });

  @override
  void initState() {
    super.initState();
    sub; // start listening
  }

  @override
  void dispose() {
    sub.cancel();
    wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
            size: const Size(double.infinity, 56), painter: _Bars(wave)),
      );
}

class _Bars extends CustomPainter {
  _Bars(this.wave) : super(repaint: wave);
  final Animation<double> wave;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 40;
    final step = size.width / count;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = step * 0.55
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0xFFE5383B), Color(0xFFFF9E57)],
      ).createShader(Offset.zero & size);
    // Whole-number multiples of t keep the loop seamless.
    final t = wave.value * 2 * pi;
    for (var i = 0; i < count; i++) {
      final v = (sin(t * 7 + i * 0.55).abs() * 0.5 +
              sin(t * 11 - i * 0.9).abs() * 0.3 +
              sin(t * 3 + i * 0.25).abs() * 0.2) *
          (0.35 + 0.65 * sin(pi * (i + 0.5) / count));
      final h = 3 + v * (size.height - 8);
      final x = step * (i + 0.5);
      canvas.drawLine(Offset(x, (size.height - h) / 2),
          Offset(x, (size.height + h) / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_Bars old) => false;
}
