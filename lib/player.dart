import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:just_audio/just_audio.dart';
import 'audio.dart';
import 'data.dart';
import 'effects.dart';
import 'extras.dart';
import 'main.dart';
import 'screens.dart';
import 'visualizer.dart';

Widget playButton(double size) => StreamBuilder<PlayerState>(
      stream: handler.player.playerStateStream,
      builder: (_, snap) {
        final state = snap.data?.processingState;
        if (state == ProcessingState.loading ||
            state == ProcessingState.buffering) {
          return SizedBox.square(
              dimension: size, child: const CircularProgressIndicator());
        }
        final playing = snap.data?.playing ?? false;
        return IconButton(
          iconSize: size,
          icon: Icon(playing ? Icons.pause_circle : Icons.play_circle),
          onPressed: playing ? handler.pause : handler.play,
        );
      },
    );

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Song?>(
        valueListenable: handler.current,
        builder: (_, s, __) => s == null
            ? const SizedBox.shrink()
            : GestureDetector(
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -200) handler.skipToNext();
                  if (v > 200) handler.skipToPrevious();
                },
                child: Material(
                color: const Color(0xFF1B1B1D),
                child: ListTile(
                  leading: art(s, 44),
                  title: Text(s.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: ValueListenableBuilder<String?>(
                    valueListenable: handler.error,
                    builder: (_, error, __) => Text(error ?? s.artist,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                  trailing: playButton(34),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const PlayerScreen())),
                ),
              )),
      );
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});
  @override
  State<PlayerScreen> createState() => _PlayerState();
}

class _PlayerState extends State<PlayerScreen> {
  bool downloading = false;
  double? drag;

  void toast(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  Future<void> download(Song s) async {
    setState(() => downloading = true);
    try {
      await fetch(s.id);
      addTo('downloads', s);
      toast('Downloaded');
    } catch (_) {
      toast('Download failed');
    }
    if (mounted) setState(() => downloading = false);
  }

  Future<void> addToPlaylist(Song s) async {
    final input = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Add to playlist'), children: [
        for (final k in playlists())
          SimpleDialogOption(
              onPressed: () => Navigator.pop(c, k.substring(3)),
              child: Text(k.substring(3))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: TextField(
            controller: input,
            decoration:
                const InputDecoration(hintText: 'New playlist, then Enter'),
            onSubmitted: (v) => Navigator.pop(c, v.trim()),
          ),
        ),
      ]),
    );
    if (name == null || name.isEmpty) return;
    addTo('pl:$name', s);
    toast('Added to $name');
  }

  void equalizerSheet() => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => FutureBuilder(
          future: equalizer.parameters,
          builder: (_, snap) {
            final p = snap.data;
            if (p == null) {
              return const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()));
            }
            return StatefulBuilder(builder: (_, update) {
              void preset(List<double> g) {
                equalizer.setEnabled(true);
                for (var i = 0; i < p.bands.length; i++) {
                  final x = g[(i * g.length) ~/ p.bands.length];
                  p.bands[i].setGain(x.clamp(p.minDecibels, p.maxDecibels));
                }
                update(() {});
              }

              return SafeArea(
                child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(height: 12),
                  const EffectsRow(),
                  Wrap(spacing: 8, children: [
                    for (final e in <String, List<double>>{
                      'Flat': [0, 0, 0, 0, 0],
                      'Bass': [8, 5, 0, 0, 0],
                      'Vocal': [-2, 0, 5, 3, 0],
                      'Treble': [0, 0, 0, 4, 7],
                    }.entries)
                      ActionChip(
                          label: Text(e.key),
                          onPressed: () => preset(e.value)),
                  ]),
                  for (final band in p.bands)
                    Row(children: [
                      SizedBox(
                          width: 70,
                          child: Text('  ${band.centerFrequency.round()} Hz')),
                      Expanded(
                        child: Slider(
                          min: p.minDecibels,
                          max: p.maxDecibels,
                          value:
                              band.gain.clamp(p.minDecibels, p.maxDecibels),
                          onChanged: (v) {
                            equalizer.setEnabled(true);
                            band.setGain(v);
                            update(() {});
                          },
                        ),
                      ),
                    ]),
                ])),
              );
            });
          },
        ),
      );

  void queueSheet() => showModalBottomSheet(
        context: context,
        builder: (c) => ListView.builder(
          itemCount: handler.upNext.length,
          itemBuilder: (_, i) => ListTile(
            leading: art(handler.upNext[i], 44),
            title: Text(handler.upNext[i].title, maxLines: 1),
            selected: i == handler.index,
            onTap: () {
              Navigator.pop(c);
              handler.jump(i);
            },
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([
          handler.current,
          handler.error,
          handler.shuffle,
          handler.repeat
        ]),
        builder: (_, __) {
          final s = handler.current.value!;
          final repeat = handler.repeat.value;
          return Scaffold(
            body: Stack(fit: StackFit.expand, children: [
              // Blurred once and cached, instead of blurring every frame.
              RepaintBoundary(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                  child: Image.network(s.thumb,
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                      errorBuilder: (_, __, ___) =>
                          const ColoredBox(color: bg)),
                ),
              ),
              ColoredBox(color: bg.withValues(alpha: 0.65)),
              SafeArea(
                child: ListView(padding: const EdgeInsets.all(24), children: [
                  const Align(
                      alignment: Alignment.centerLeft, child: CloseButton()),
                  const SizedBox(height: 16),
                  Center(child: art(s, MediaQuery.sizeOf(context).width * 0.8)),
                  const SizedBox(height: 16),
                  const Visualizer(),
                  const SizedBox(height: 8),
                  Text(s.title,
                      maxLines: 2,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  Text(s.artist),
                  if (handler.error.value != null)
                    Text(handler.error.value!,
                        maxLines: 3, style: const TextStyle(color: accent)),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    ValueListenableBuilder(
                      valueListenable: box.listenable(keys: ['liked']),
                      builder: (_, __, ___) => IconButton(
                          icon: Icon(has('liked', s)
                              ? Icons.favorite
                              : Icons.favorite_border),
                          onPressed: () => toggleLike(s)),
                    ),
                    IconButton(
                        icon: const Icon(Icons.equalizer),
                        onPressed: equalizerSheet),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'queue') queueSheet();
                        if (v == 'lyrics') lyricsSheet(context, s);
                        if (v == 'artist') openArtist(context, s.artist);
                        if (v == 'share') share(context, s);
                        final speed = double.tryParse(v);
                        if (speed != null) handler.player.setSpeed(speed);
                      },
                      itemBuilder: (_) => [
                        for (final e in {
                          'queue': 'Up next',
                          'lyrics': 'Lyrics',
                          'artist': 'Artist songs',
                          'share': 'Share (copy link)',
                          '0.75': 'Speed 0.75x',
                          '1.0': 'Speed 1x',
                          '1.25': 'Speed 1.25x',
                          '1.5': 'Speed 1.5x',
                        }.entries)
                          PopupMenuItem(value: e.key, child: Text(e.value))
                      ],
                    ),
                    PopupMenuButton<int>(
                      icon: const Icon(Icons.bedtime_outlined),
                      onSelected: (m) {
                        handler.sleepAfter(m);
                        toast(m == 0 ? 'Timer off' : 'Stops in $m min');
                      },
                      itemBuilder: (_) => [
                        for (final m in [0, 15, 30, 60])
                          PopupMenuItem(
                              value: m, child: Text(m == 0 ? 'Off' : '$m min'))
                      ],
                    ),
                    IconButton(
                        icon: const Icon(Icons.playlist_add),
                        onPressed: () => addToPlaylist(s)),
                    IconButton(
                        icon: Icon(downloading
                            ? Icons.hourglass_top
                            : Icons.download),
                        onPressed: downloading ? null : () => download(s)),
                  ]),
                  StreamBuilder<Duration>(
                    stream: handler.player.positionStream,
                    builder: (_, snap) {
                      final total = handler.player.duration?.inSeconds ??
                          s.seconds;
                      final max = total > 0 ? total.toDouble() : 1.0;
                      final pos = (drag ?? (snap.data?.inSeconds ?? 0).toDouble())
                          .clamp(0.0, max);
                      return Column(children: [
                        Slider(
                          value: pos,
                          max: max,
                          onChanged: (v) => setState(() => drag = v),
                          onChangeEnd: (v) {
                            handler.seek(Duration(seconds: v.toInt()));
                            drag = null;
                          },
                        ),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(time(pos.toInt())),
                              Text(time(total)),
                            ]),
                      ]);
                    },
                  ),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                            icon: Icon(Icons.shuffle,
                                color: handler.shuffle.value ? accent : null),
                            onPressed: () => handler.shuffle.value =
                                !handler.shuffle.value),
                        IconButton(
                            iconSize: 40,
                            icon: const Icon(Icons.skip_previous),
                            onPressed: handler.skipToPrevious),
                        playButton(72),
                        IconButton(
                            iconSize: 40,
                            icon: const Icon(Icons.skip_next),
                            onPressed: handler.skipToNext),
                        IconButton(
                            icon: Icon(
                                repeat == 2 ? Icons.repeat_one : Icons.repeat,
                                color: repeat > 0 ? accent : null),
                            onPressed: () =>
                                handler.repeat.value = (repeat + 1) % 3),
                      ]),
                ]),
              ),
            ]),
          );
        },
      );
}
