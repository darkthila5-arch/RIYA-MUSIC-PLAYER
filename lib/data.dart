import 'dart:io';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

final yt = YoutubeExplode();

class Song {
  final String id, title, artist;
  final int seconds;
  Song(this.id, this.title, this.artist, this.seconds);
  String get thumb => 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  Map toMap() => {'id': id, 'title': title, 'artist': artist, 's': seconds};
  static Song from(Map m) => Song(m['id'], m['title'], m['artist'], m['s']);
}

Future<List<Song>> search(String q) async {
  final results = await yt.search.search(q);
  return results
      // skip live streams and long mixes
      .where((v) => v.duration != null && v.duration!.inMinutes < 12)
      .map((v) => Song(v.id.value, v.title, v.author, v.duration!.inSeconds))
      .toList();
}

Box get box => Hive.box('library');
List<Song> songs(String key) =>
    (box.get(key, defaultValue: []) as List).map((m) => Song.from(m)).toList();
void save(String key, List<Song> l) =>
    box.put(key, l.map((s) => s.toMap()).toList());
bool has(String key, Song s) => songs(key).any((x) => x.id == s.id);
void addTo(String key, Song s) => save(
    key, [s, ...songs(key).where((x) => x.id != s.id)].take(200).toList());
void toggleLike(Song s) => has('liked', s)
    ? save('liked', songs('liked').where((x) => x.id != s.id).toList())
    : addTo('liked', s);
List<String> playlists() =>
    box.keys.cast<String>().where((k) => k.startsWith('pl:')).toList();

Future<File> audioFile(String id, {bool temp = false}) async {
  final dir = temp
      ? await getTemporaryDirectory()
      : await getApplicationDocumentsDirectory();
  return File('${dir.path}/$id.audio');
}

Future<AudioOnlyStreamInfo> streamInfo(String id) async {
  final m = await yt.videos.streams.getManifest(id);
  final mp4 = m.audioOnly.where((a) => a.container.name == 'mp4');
  return (mp4.isNotEmpty ? mp4 : m.audioOnly).withHighestBitrate();
}

Future<File> fetch(String id, {bool temp = false}) async {
  final file = await audioFile(id, temp: temp);
  if (await file.exists()) return file;
  final part = File('${file.path}.part');
  final sink = part.openWrite();
  try {
    await sink.addStream(yt.videos.streams.get(await streamInfo(id)));
    await sink.close();
  } catch (_) {
    await sink.close();
    if (await part.exists()) await part.delete();
    rethrow;
  }
  return part.rename(file.path);
}
