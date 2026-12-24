import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'audio.dart';
import 'data.dart';

String time(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

Widget art(Song s, double size) {
  Widget img(String name, Widget Function() fallback) => Image.network(
        'https://i.ytimg.com/vi/${s.id}/$name.jpg',
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheHeight: (size * 3).round(),
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => fallback(),
      );
  Widget small() => img('mqdefault', () => Icon(Icons.music_note, size: size));
  return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: size >= 150 ? img('maxresdefault', small) : small());
}

Widget tile(List<Song> list, int i) {
  final s = list[i];
  return ListTile(
    leading: art(s, 52),
    title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text('${s.artist}  ${time(s.seconds)}', maxLines: 1),
    onTap: () => handler.playList(list, i),
  );
}

final sections = {
  'Trending Now': 'Sri Lanka trending songs',
  'New Releases': 'New Sinhala Songs ${DateTime.now().year}',
  'Top Hits': 'Top Hits Sinhala',
  'Charts': 'Sri Lanka music charts',
  'Sinhala Rap': 'Sinhala Rap songs',
  'Sinhala Melody': 'Sinhala Melody songs',
};

Future<List<Song>> section(String name, String q) async {
  for (final query in [q, '$q official video', 'Sinhala new song official']) {
    try {
      final l = await search(query).timeout(const Duration(seconds: 12));
      if (l.isNotEmpty) {
        save('home:$name', l);
        return l;
      }
    } catch (_) {}
  }
  return songs('home:$name');
}

Widget header() {
  final h = DateTime.now().hour;
  final recent = songs('recent').take(6).toList();
  return Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Good ${h < 12 ? 'morning' : h < 17 ? 'afternoon' : 'evening'}',
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < recent.length; i++)
          FractionallySizedBox(
            widthFactor: 0.48,
            child: Material(
              color: const Color(0xFF2A2A2A),
              borderRadius: BorderRadius.circular(6),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => handler.playList(recent, i),
                child: Row(children: [
                  art(recent[i], 52),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(recent[i].title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold))),
                ]),
              ),
            ),
          ),
      ]),
    ]),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  final data = {for (final e in sections.entries) e.key: section(e.key, e.value)};

  Future<void> reload() async {
    setState(() {
      for (final e in sections.entries) {
        data[e.key] = section(e.key, e.value);
      }
    });
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(children: [
          ValueListenableBuilder(
              valueListenable: box.listenable(keys: ['recent']),
              builder: (_, __, ___) => header()),
          for (final name in sections.keys) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Text(name,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
            ),
            SizedBox(
              height: 210,
              child: FutureBuilder<List<Song>>(
                future: data[name],
                builder: (_, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final list = snap.data ?? [];
                  if (list.isEmpty) {
                    return Center(
                        child: TextButton(
                            onPressed: () => setState(() {
                                  data[name] = section(name, sections[name]!);
                                }),
                            child: const Text('Could not load. Retry')));
                  }
                  return ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: list.length,
                    itemBuilder: (_, i) => GestureDetector(
                      onTap: () => handler.playList(list, i),
                      child: Container(
                        width: 150,
                        margin: const EdgeInsets.only(left: 16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              art(list[i], 150),
                              const SizedBox(height: 6),
                              Text(list[i].title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis),
                            ]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ]),
      );
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchState();
}

class _SearchState extends State<SearchScreen> {
  Timer? timer;
  List<Song> results = [];
  bool loading = false;
  String message = 'Search songs or artists';
  int request = 0;

  void changed(String q) {
    timer?.cancel();
    final id = ++request;
    timer = Timer(const Duration(milliseconds: 500), () async {
      if (q.trim().isEmpty) {
        return setState(() {
          results = [];
          loading = false;
        });
      }
      setState(() => loading = true);
      var found = <Song>[];
      var note = 'No results';
      try {
        found = await search(q);
      } catch (_) {
        note = 'Search failed. Check your connection.';
      }
      if (!mounted || id != request) return;
      setState(() {
        results = found;
        message = note;
        loading = false;
      });
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: changed,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search',
              filled: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        if (loading) const LinearProgressIndicator(),
        Expanded(
          child: results.isEmpty
              ? Center(child: Text(message))
              : ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (_, i) => tile(results, i)),
        ),
      ]);
}

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  Widget folder(String title, String key) {
    final list = songs(key);
    return ExpansionTile(
      title: Text('$title (${list.length})'),
      children: [for (var i = 0; i < list.length; i++) tile(list, i)],
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: box.listenable(),
        builder: (_, __, ___) => ListView(children: [
          folder('Liked songs', 'liked'),
          folder('Recently played', 'recent'),
          folder('Downloads', 'downloads'),
          for (final k in playlists()) folder(k.substring(3), k),
        ]),
      );
}
