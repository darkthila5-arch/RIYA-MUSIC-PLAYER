import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'audio.dart';

const _fx = MethodChannel('rio/fx');
String _mode = 'Normal';
bool _bass = false;

class EffectsRow extends StatefulWidget {
  const EffectsRow({super.key});
  @override
  State<EffectsRow> createState() => _EffectsState();
}

class _EffectsState extends State<EffectsRow> {
  // name: (speed, pitch, reverb)
  static const modes = {
    'Normal': (1.0, 1.0, false),
    'Slowed': (0.85, 0.85, false),
    'Slowed + Reverb': (0.85, 0.85, true),
    'Nightcore': (1.2, 1.2, false),
  };

  Future<void> apply() async {
    final m = modes[_mode]!;
    await handler.player.setSpeed(m.$1);
    await handler.player.setPitch(m.$2);
    try {
      await _fx.invokeMethod('set', {
        'session': handler.player.androidAudioSessionId,
        'reverb': m.$3,
        'bass': _bass,
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('This phone does not support the effect')));
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
        for (final name in modes.keys)
          ChoiceChip(
              label: Text(name),
              selected: _mode == name,
              onSelected: (_) {
                setState(() => _mode = name);
                apply();
              }),
        FilterChip(
            label: const Text('Bass Boost'),
            selected: _bass,
            onSelected: (v) {
              setState(() => _bass = v);
              apply();
            }),
      ]);
}
