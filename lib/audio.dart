import 'dart:async';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'data.dart';

late PlayerHandler handler;
final equalizer = AndroidEqualizer();

class PlayerHandler extends BaseAudioHandler with SeekHandler {
  // Start after 1s of audio, then keep buffering far ahead to avoid stalls.
  final player = AudioPlayer(
    audioPipeline: AudioPipeline(androidAudioEffects: [equalizer]),
    audioLoadConfiguration: AudioLoadConfiguration(
      androidLoadControl: AndroidLoadControl(
        minBufferDuration: Duration(seconds: 60),
        maxBufferDuration: Duration(seconds: 180),
        bufferForPlaybackDuration: Duration(seconds: 1),
        bufferForPlaybackAfterRebufferDuration: Duration(seconds: 3),
      ),
    ),
  );
  final current = ValueNotifier<Song?>(null);
  final error = ValueNotifier<String?>(null);
  final shuffle = ValueNotifier(false);
  final repeat = ValueNotifier(0); // 0 off, 1 all, 2 one
  List<Song> _queue = [];
  int _i = 0, _request = 0;
  int? _next;
  final _links = <String, (String, DateTime)>{};

  PlayerHandler() {
    shuffle.addListener(() => _next = null);
    player.playbackEventStream.listen((_) => _broadcast(), onError: (_) {});
    player.playingStream.listen((_) => _broadcast());
    player.processingStateStream.distinct().listen((s) {
      if (s != ProcessingState.completed) return;
      if (repeat.value == 2) {
        player.seek(Duration.zero);
      } else if (shuffle.value || repeat.value == 1 || _i < _queue.length - 1) {
        skipToNext();
      } else {
        _radio();
      }
    });
  }

  /// Auto play: add more songs by the same artist when the list ends.
  Future<void> _radio() async {
    final request = _request;
    try {
      final s = _queue[_i];
      final have = _queue.map((x) => x.id).toSet();
      var more = (await search('${s.artist} songs'))
          .where((x) => !have.contains(x.id))
          .toList();
      if (more.isEmpty) {
        more = (await search('Sinhala songs'))
            .where((x) => !have.contains(x.id))
            .toList();
      }
      if (request != _request) return;
      if (more.isEmpty) return pause();
      _queue.addAll(more.take(15));
      _i++;
      await _load();
    } catch (_) {
      await pause();
    }
  }

  List<Song> get upNext => _queue;
  int get index => _i;
  Future<void> jump(int i) {
    _i = i;
    return _load();
  }

  Timer? _sleep;
  void sleepAfter(int minutes) {
    _sleep?.cancel();
    if (minutes > 0) _sleep = Timer(Duration(minutes: minutes), pause);
  }

  Future<void> playList(List<Song> list, int i) {
    _queue = List.of(list);
    _i = i;
    return _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    _next = null;
    final s = _queue[_i];
    current.value = s;
    error.value = null;
    mediaItem.add(MediaItem(
        id: s.id,
        title: s.title,
        artist: s.artist,
        artUri: Uri.parse(s.thumb),
        duration: Duration(seconds: s.seconds)));
    addTo('recent', s);
    try {
      await player.pause();
      final local = await audioFile(s.id);
      if (await local.exists()) {
        if (request != _request) return;
        await player.setFilePath(local.path);
      } else {
        var ready = false;
        final saved = _links.remove(s.id);
        if (saved != null &&
            DateTime.now().difference(saved.$2).inMinutes < 60) {
          ready = await _open(saved.$1);
        }
        if (!ready) {
          await for (final info in candidates(s.id)) {
            if (request != _request) return;
            ready = await _open(info.url.toString());
            if (ready) break;
          }
        }
        if (request != _request) return;
        if (!ready) {
          // Links refused: download through the library, then play the file.
          final file = await fetch(s.id);
          if (request != _request) return;
          await player.setFilePath(file.path);
        }
      }
      if (request == _request) {
        player.play();
        _prefetch(request);
      }
    } catch (e) {
      if (request == _request) error.value = 'Could not play: $e';
    }
  }

  Future<bool> _open(String url) async {
    try {
      await player.setUrl(url).timeout(const Duration(seconds: 12));
      return true;
    } catch (e) {
      debugPrint('Stream failed: $e');
      return false;
    }
  }

  int _pick() => shuffle.value && _queue.length > 1
      ? (_i + 1 + Random().nextInt(_queue.length - 1)) % _queue.length
      : (_i + 1) % _queue.length;

  /// Looks up the next song's link early so skipping to it is quick.
  Future<void> _prefetch(int request) async {
    if (_queue.length < 2) return;
    final next = _next = _pick();
    final id = _queue[next].id;
    try {
      final info = await candidates(id).first;
      if (request == _request) {
        _links[id] = (info.url.toString(), DateTime.now());
      }
    } catch (_) {}
  }

  @override
  Future<void> play() async {
    if (player.processingState == ProcessingState.completed) {
      await player.seek(Duration.zero);
    }
    await player.play();
  }
  @override
  Future<void> pause() => player.pause();
  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;
    _i = _next ?? _pick();
    await _load();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_queue.isEmpty) return;
    if (player.position.inSeconds > 3) return player.seek(Duration.zero);
    _i = (_i - 1 + _queue.length) % _queue.length;
    await _load();
  }

  void _broadcast() {
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        player.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: AudioProcessingState.values.byName(
          player.processingState == ProcessingState.completed
              ? 'ready'
              : player.processingState.name),
      playing: player.playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
    ));
  }
}
