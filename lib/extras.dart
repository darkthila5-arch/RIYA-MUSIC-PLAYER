import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'audio.dart';
import 'data.dart';
import 'player.dart';
import 'screens.dart';

void say(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

void share(BuildContext c, Song s) {
  Clipboard.setData(ClipboardData(text: 'https://youtu.be/${s.id}'));
  say(c, 'Link copied');
}

void openArtist(BuildContext c, String name) => Navigator.push(
    c, MaterialPageRoute(builder: (_) => ArtistPage(name)));

class ArtistPage extends StatefulWidget {
  const ArtistPage(this.name, {super.key});
  final String name;
  @override
  State<ArtistPage> createState() => _ArtistState();
}

class _ArtistState extends State<ArtistPage> {
  late final list = search(widget.name.replaceAll(' - Topic', ''));
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.name)),
        body: FutureBuilder<List<Song>>(
          future: list,
          builder: (_, snap) {
            if (snap.hasError) return const Center(child: Text('Load failed'));
            final l = snap.data;
            if (l == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return ListView.builder(
                itemCount: l.length, itemBuilder: (_, i) => tile(l, i));
          },
        ),
        bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      );
}

/// Long-press menu on a song. [key] is the library list it is shown in.
void songMenu(BuildContext c, Song s, String? key) => showModalBottomSheet(
      context: c,
      builder: (sheet) {
        Widget item(IconData icon, String label, VoidCallback run) => ListTile(
            leading: Icon(icon),
            title: Text(label),
            onTap: () {
              Navigator.pop(sheet);
              run();
            });
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            item(Icons.person, 'Artist songs', () => openArtist(c, s.artist)),
            item(Icons.share, 'Share (copy link)', () => share(c, s)),
            if (key != null)
              item(Icons.delete, 'Remove', () async {
                save(key, songs(key).where((x) => x.id != s.id).toList());
                if (key == 'downloads') {
                  final f = await audioFile(s.id);
                  if (await f.exists()) await f.delete();
                }
              }),
          ]),
        );
      },
    );

Future<String?> ask(BuildContext c, String title) {
  var text = '';
  return showDialog<String>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(autofocus: true, onChanged: (v) => text = v),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(d, text.trim()),
            child: const Text('OK'))
      ],
    ),
  );
}

Future<void> importPlaylist(BuildContext c) async {
  final url = await ask(c, 'YouTube playlist link');
  if (url == null || url.isEmpty || !c.mounted) return;
  say(c, 'Importing...');
  try {
    final p = await yt.playlists.get(url);
    final videos = await yt.playlists.getVideos(p.id).take(200).toList();
    final list = [
      for (final v in videos)
        Song(v.id.value, v.title, v.author, v.duration?.inSeconds ?? 0)
    ];
    if (list.isEmpty) throw Exception('empty');
    save('pl:${p.title}', list);
    if (c.mounted) say(c, 'Imported ${list.length} songs');
  } catch (_) {
    if (c.mounted) say(c, 'Import failed. Is the playlist public?');
  }
}

bool _kept(String k) =>
    k == 'liked' || k == 'recent' || k.startsWith('pl:');

void backup(BuildContext c) {
  final data = {
    for (final k in box.keys.cast<String>().where(_kept)) k: box.get(k)
  };
  Clipboard.setData(ClipboardData(text: jsonEncode(data)));
  say(c, 'Backup copied. Paste it into a note and keep it.');
}

Future<void> restore(BuildContext c) async {
  try {
    final text = (await Clipboard.getData('text/plain'))!.text!;
    final data = jsonDecode(text) as Map<String, dynamic>;
    for (final e in data.entries.where((e) => _kept(e.key))) {
      save(e.key, [for (final m in e.value as List) Song.from(m as Map)]);
    }
    if (c.mounted) say(c, 'Restored');
  } catch (_) {
    if (c.mounted) say(c, 'Copy the backup text first, then try again');
  }
}

Future<Map?> _findLyrics(Song s) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final title = s.title.split(RegExp(r'[|(\[]')).first.trim();
    final req = await client
        .getUrl(Uri.https('lrclib.net', '/api/search', {'q': title}));
    final res = await req.close().timeout(const Duration(seconds: 15));
    final found = jsonDecode(await res.transform(utf8.decoder).join()) as List;
    // only accept a match with a similar length, to avoid wrong songs
    for (final m in found.cast<Map>()) {
      if (((m['duration'] as num? ?? 0) - s.seconds).abs() < 8) return m;
    }
    return null;
  } finally {
    client.close();
  }
}

void lyricsSheet(BuildContext c, Song s) {
  final future = _findLyrics(s);
  final scroll = ScrollController();
  var active = -1;
  showModalBottomSheet(
    context: c,
    isScrollControlled: true,
    builder: (_) => SizedBox(
      height: MediaQuery.of(c).size.height * 0.75,
      child: FutureBuilder<Map?>(
        future: future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final synced = snap.data?['syncedLyrics'] as String?;
          if (synced == null) {
            return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Text(snap.data?['plainLyrics'] as String? ??
                    'No lyrics found for this song'));
          }
          final lines = <(Duration, String)>[
            for (final m in RegExp(r'\[(\d+):(\d+\.?\d*)\](.*)')
                .allMatches(synced))
              (
                Duration(
                    milliseconds: int.parse(m[1]!) * 60000 +
                        (double.parse(m[2]!) * 1000).round()),
                m[3]!.trim()
              )
          ];
          return StreamBuilder<Duration>(
            stream: handler.player.positionStream,
            builder: (_, pos) {
              final now = pos.data ?? Duration.zero;
              final i = lines.lastIndexWhere((l) => l.$1 <= now);
              if (i != active) {
                active = i;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (scroll.hasClients) {
                    scroll.animateTo(
                        (i * 56.0 - 160)
                            .clamp(0.0, scroll.position.maxScrollExtent),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut);
                  }
                });
              }
              return ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.all(24),
                itemExtent: 56,
                itemCount: lines.length,
                itemBuilder: (_, n) => Text(lines[n].$2,
                    maxLines: 2,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: n == i ? Colors.white : Colors.white38)),
              );
            },
          );
        },
      ),
    ),
  ).whenComplete(scroll.dispose);
}
