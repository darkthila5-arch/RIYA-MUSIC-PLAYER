import 'dart:ui';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'audio.dart';
import 'data.dart';
import 'extras.dart';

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

Widget tile(List<Song> list, int i, [String? key]) {
  final s = list[i];
  return Builder(
      builder: (context) => ListTile(
    onLongPress: () => songMenu(context, s, key),
    leading: art(s, 52),
    title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text('${s.artist}  ${time(s.seconds)}', maxLines: 1),
    onTap: () => handler.playList(list, i),
  ));
}

const countries = {
  'LK': ('Sri Lanka', ['Sinhala', 'Sinhala Rap', 'Sinhala Melody', 'Tamil']),
  'IN': ('India', ['Hindi', 'Tamil', 'Punjabi', 'Telugu']),
  'US': ('United States', ['Pop', 'Hip Hop', 'R&B', 'Country']),
  'GB': ('United Kingdom', ['UK Pop', 'UK Rap', 'Indie', 'Dance']),
  'KR': ('Korea', ['K-Pop', 'K-Ballad', 'K-HipHop', 'K-Drama OST']),
  'JP': ('Japan', ['J-Pop', 'Anime', 'J-Rock', 'City Pop']),
};

/// Chosen country, else the phone's region (US is a common default, so LK).
String get country {
  final saved = box.get('country') as String?;
  if (saved != null) return saved;
  final phone = PlatformDispatcher.instance.locale.countryCode;
  return phone != 'US' && countries.containsKey(phone) ? phone! : 'LK';
}

Map<String, String> get sections {
  final (name, kinds) = countries[country]!;
  final now = DateTime.now();
  final recent = songs('recent');
  return {
    if (recent.isNotEmpty) 'For You': '${recent.first.artist} songs',
    'Trending Now': '$name trending songs today',
    'New Releases': 'new ${kinds.first} songs ${now.year}',
    'Top Hits': 'top ${kinds.first} hits',
    for (final k in kinds) k: '$k songs ${now.year}',
  };
}

Future<List<Song>> section(String name, String q) async {
  for (final query in [q, '$q official video', '${countries[country]!.$1} new songs']) {
    try {
      final l = await search(query).timeout(const Duration(seconds: 12));
      if (l.isNotEmpty) {
        save('home:$country:$name', l);
        return l;
      }
    } catch (_) {}
  }
  return songs('home:$country:$name');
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

class _HomeState extends State<HomeScreen> with WidgetsBindingObserver {
  var queries = sections;
  late var data = load();
  DateTime loaded = DateTime.now();
  Timer? auto;

  Map<String, Future<List<Song>>> load() =>
      {for (final e in queries.entries) e.key: section(e.key, e.value)};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    auto = Timer.periodic(const Duration(hours: 3), (_) => reload());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        DateTime.now().difference(loaded).inHours >= 1) {
      reload();
    }
  }

  @override
  void dispose() {
    auto?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> reload() async {
    if (!mounted) return;
    setState(() {
      queries = sections;
      data = load();
      loaded = DateTime.now();
    });
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(children: [
          ValueListenableBuilder(
              valueListenable: box.listenable(keys: ['recent']),
              builder: (_, __, ___) => header()),
          Align(
            alignment: Alignment.centerRight,
            child: PopupMenuButton<String>(
              onSelected: (c) {
                box.put('country', c);
                reload();
              },
              itemBuilder: (_) => [
                for (final e in countries.entries)
                  PopupMenuItem(value: e.key, child: Text(e.value.$1))
              ],
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('${countries[country]!.$1}  ▾'),
              ),
            ),
          ),
          for (final name in queries.keys) ...[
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
                                  data[name] = section(name, queries[name]!);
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
  final input = TextEditingController();
  List<String> hints = [];

  List<String> get history => (box.get('searches', defaultValue: []) as List)
      .cast<String>();

  void pick(String q) {
    input.text = q;
    remember(q);
    changed(q);
    FocusScope.of(context).unfocus();
  }

  void remember(String q) {
    if (q.trim().isEmpty) return;
    box.put('searches', [q, ...history.where((x) => x != q)].take(10).toList());
  }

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
      yt.search.getQuerySuggestions(q).then((h) {
        if (mounted && id == request) {
          setState(() => hints = h.take(8).toList());
        }
      }).catchError((_) {});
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
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: input,
            onChanged: changed,
            onSubmitted: remember,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search',
              filled: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final h in input.text.isEmpty ? history : hints)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ActionChip(
                        label: Text(h), onPressed: () => pick(h)),
                  ),
              ]),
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
      leading: key.startsWith('pl:')
          ? IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => box.delete(key))
          : null,
      title: Text('$title (${list.length})'),
      children: [for (var i = 0; i < list.length; i++) tile(list, i, key)],
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: box.listenable(),
        builder: (context, __, ___) => ListView(children: [
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            ActionChip(
                label: const Text('Import playlist'),
                onPressed: () => importPlaylist(context)),
            ActionChip(
                label: const Text('Backup'),
                onPressed: () => backup(context)),
            ActionChip(
                label: const Text('Restore'),
                onPressed: () => restore(context)),
            FilterChip(
                label: const Text('Data saver'),
                selected: box.get('saver', defaultValue: false) == true,
                onSelected: (v) => box.put('saver', v)),
          ]),
          folder('Liked songs', 'liked'),
          folder('Recently played', 'recent'),
          folder('Downloads', 'downloads'),
          for (final k in playlists()) folder(k.substring(3), k),
        ]),
      );
}
