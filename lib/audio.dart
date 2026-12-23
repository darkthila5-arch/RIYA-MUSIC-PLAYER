import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'data.dart';

late PlayerHandler handler;

class PlayerHandler extends BaseAudioHandler with SeekHandler {
  final player = AudioPlayer();
  final current = ValueNotifier<Song?>(null);
  final error = ValueNotifier<String?>(null);
  final shuffle = ValueNotifier(false);
  final repeat = ValueNotifier(0); // 0 off, 1 all, 2 one
  List<Song> _queue = [];
  int _i = 0, _request = 0;

  PlayerHandler() {
    player.playbackEventStream.listen((_) => _broadcast(), onError: (_) {});
    player.playingStream.listen((_) => _broadcast());
    player.processingStateStream.distinct().listen((s) {
      if (s != ProcessingState.completed) return;
      if (repeat.value == 2) {
        player.seek(Duration.zero);
      } else if (shuffle.value || repeat.value == 1 || _i < _queue.length - 1) {
        skipToNext();
      } else {
        pause();
      }
    });
  }

  Future<void> playList(List<Song> list, int i) {
    _queue = List.of(list);
    _i = i;
    return _load();
  }

  Future<void> _load() async {
    final request = ++_request;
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
      await player.stop();
      final local = await audioFile(s.id);
      if (await local.exists()) {
        if (request != _request) return;
        await player.setFilePath(local.path);
      } else {
        try {
          final info = await streamInfo(s.id);
          if (request != _request) return;
          await player.setUrl(info.url.toString());
        } catch (_) {
          // Direct URL refused (often 403): fetch to cache, then play.
          final file = await fetch(s.id, temp: true);
          if (request != _request) return;
          await player.setFilePath(file.path);
        }
      }
      if (request == _request) player.play();
    } catch (e) {
      if (request == _request) error.value = 'Could not play: $e';
    }
  }

  @override
  Future<void> play() => player.play();
  @override
  Future<void> pause() => player.pause();
  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;
    if (shuffle.value && _queue.length > 1) {
      _i = (_i + 1 + Random().nextInt(_queue.length - 1)) % _queue.length;
    } else {
      _i = (_i + 1) % _queue.length;
    }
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
