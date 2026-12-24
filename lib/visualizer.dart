import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  static const channel = MethodChannel('rio/vis');
  final levels = List<double>.filled(40, 0);
  DateTime last = DateTime(0);
  late final session = handler.player.androidAudioSessionIdStream.listen((id) {
    if (id != null) channel.invokeMethod('start', id);
  });

  void onFft(Uint8List b) {
    final bins = b.length ~/ 3;
    for (var i = 0; i < levels.length; i++) {
      // log spacing: more bars for bass and mids
      final k = pow(bins, i / levels.length).floor() + i ~/ 4 + 1;
      final re = b[2 * k].toSigned(8), im = b[2 * k + 1].toSigned(8);
      final v = (log(1 + sqrt(re * re + im * im)) / log(128)).clamp(0.0, 1.0);
      levels[i] = max(v, levels[i] * 0.82);
    }
    last = DateTime.now();
  }

  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler((c) async => onFft(c.arguments as Uint8List));
    sub;
    session;
  }

  @override
  void dispose() {
    sub.cancel();
    session.cancel();
    channel.setMethodCallHandler(null);
    channel.invokeMethod('stop');
    wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
            size: const Size(double.infinity, 56), painter: _Bars(wave, levels, () => last)),
      );
}

class _Bars extends CustomPainter {
  _Bars(this.wave, this.levels, this.last) : super(repaint: wave);
  final List<double> levels;
  final DateTime Function() last;
  final Animation<double> wave;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 40;
    final real = DateTime.now().difference(last()).inMilliseconds < 500;
    final step = size.width / count;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = step * 0.55
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0xFF1DB954), Color(0xFF9BF0B5)],
      ).createShader(Offset.zero & size);
    // Whole-number multiples of t keep the loop seamless.
    final t = wave.value * 2 * pi;
    for (var i = 0; i < count; i++) {
      final fake = (sin(t * 7 + i * 0.55).abs() * 0.5 +
              sin(t * 11 - i * 0.9).abs() * 0.3 +
              sin(t * 3 + i * 0.25).abs() * 0.2) *
          (0.35 + 0.65 * sin(pi * (i + 0.5) / count));
      final v = real ? levels[i] : fake;
      final h = 3 + v * (size.height - 8);
      final x = step * (i + 0.5);
      canvas.drawLine(Offset(x, (size.height - h) / 2),
          Offset(x, (size.height + h) / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_Bars old) => false;
}
