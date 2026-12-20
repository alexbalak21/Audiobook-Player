import 'dart:async';
import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

// Design tokens taken from audiobook_player_prototype.html
class T {
  static const bg = Color(0xFF090D14);
  static const elevated = Color(0xFF111824);
  static const surface = Color(0xFF161F2E);
  static const border = Color(0x14FFFFFF);
  static const borderStrong = Color(0x24FFFFFF);
  static const text = Color(0xFFF1F5F9);
  static const text2 = Color(0xFF94A3B8);
  static const muted = Color(0xFF64748B);
  static const accent = Color(0xFF38BDF8);
  static const onAccent = Color(0xFF04101A);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.example.audiobook_test.audio',
    androidNotificationChannelName: 'Audiobook playback',
    androidNotificationOngoing: true,
  );
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Audiobook Test',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: T.bg,
          colorScheme: const ColorScheme.dark(
              primary: T.accent, onPrimary: T.onAccent, surface: T.surface),
          sliderTheme: const SliderThemeData(
              trackHeight: 6,
              activeTrackColor: T.accent,
              inactiveTrackColor: Color(0x14FFFFFF),
              thumbColor: T.accent),
        ),
        home: const Shell(),
      );
}

class Cover extends StatelessWidget {
  final double size;
  final String title;
  const Cover(this.size, this.title, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(10),
        alignment: Alignment.bottomLeft,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0x2EFFFFFF)),
          gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2563EB), Color(0xFF0B1F3A)]),
        ),
        child: Text(title,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: size > 150 ? 18 : 12,
                height: 1.15)),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  final _player = AudioPlayer();
  List<String> _paths = [];
  String? _key;
  String _title = '';
  Timer? _saver, _sleepTimer;
  StreamSubscription<int?>? _sleepSub;
  int _tab = 0;
  final _speed = ValueNotifier<double>(1.0);
  final _sleepIdx = ValueNotifier<int>(0);
  static const _speeds = [1.0, 1.25, 1.5, 1.75, 2.0, 0.75];
  static const _sleeps = ['Off', '15m', '30m', '45m', 'End Ch.'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _saver = Timer.periodic(const Duration(seconds: 5), (_) => _save());
    _player.playingStream.listen((playing) {
      if (!playing) _save();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) _save();
  }

  @override
  void dispose() {
    _saver?.cancel();
    _sleepTimer?.cancel();
    _sleepSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _player.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_key == null || _player.audioSource == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pos_$_key',
        '${_player.currentIndex ?? 0}:${_player.position.inMilliseconds}');
  }

  Future<void> _pick() async {
    final r = await FilePicker.platform
        .pickFiles(allowMultiple: true, type: FileType.audio);
    if (r == null) return;
    final paths = r.paths.whereType<String>().toList()
      ..sort((a, b) => compareNatural(p.basename(a), p.basename(b)));
    final key = paths.join('|').hashCode.toString();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('pos_$key')?.split(':');
    final playlist = ConcatenatingAudioSource(children: [
      for (final f in paths)
        AudioSource.file(f,
            tag: MediaItem(
                id: f,
                title: p.basenameWithoutExtension(f),
                album: 'Audiobook Test')),
    ]);
    await _player.setAudioSource(
      playlist,
      initialIndex: saved == null ? 0 : int.parse(saved[0]),
      initialPosition: saved == null
          ? Duration.zero
          : Duration(milliseconds: int.parse(saved[1])),
    );
    await _player.setSpeed(_speed.value);
    setState(() {
      _paths = paths;
      _key = key;
      _title = p.basenameWithoutExtension(paths.first);
    });
  }

  void _cycleSpeed() {
    _speed.value = _speeds[(_speeds.indexOf(_speed.value) + 1) % _speeds.length];
    _player.setSpeed(_speed.value);
  }

  void _cycleSleep() {
    _sleepIdx.value = (_sleepIdx.value + 1) % _sleeps.length;
    _sleepTimer?.cancel();
    _sleepSub?.cancel();
    final i = _sleepIdx.value;
    if (i >= 1 && i <= 3) {
      _sleepTimer = Timer(Duration(minutes: const [0, 15, 30, 45][i]), () {
        _player.pause();
        _sleepIdx.value = 0;
      });
    } else if (i == 4) {
      _sleepSub = _player.currentIndexStream.skip(1).listen((_) {
        _player.pause();
        _sleepIdx.value = 0;
        _sleepSub?.cancel();
      });
    }
  }

  void _skip(int s) {
    final t = _player.position + Duration(seconds: s);
    _player.seek(t < Duration.zero ? Duration.zero : t);
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  void _openPlayer() {
    if (_paths.isEmpty) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: T.elevated,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => SizedBox(
          height: MediaQuery.of(context).size.height * 0.92,
          child: _playerSheet()),
    );
  }

  Widget _toolBtn(String label, ValueListenable<Object> v, String Function() val,
          VoidCallback onTap) =>
      Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 52,
            decoration: BoxDecoration(
                color: T.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: T.border)),
            alignment: Alignment.center,
            child: ValueListenableBuilder<Object>(
              valueListenable: v,
              builder: (_, __, ___) => Text('$label  ${val()}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      );

  Widget _playerSheet() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(children: [
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: T.borderStrong, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 18),
          Cover(220, _title),
          const SizedBox(height: 16),
          Text(_title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          StreamBuilder<int?>(
            stream: _player.currentIndexStream,
            builder: (_, s) => Text(
                'Track ${(s.data ?? 0) + 1} of ${_paths.length}',
                style: const TextStyle(color: T.text2, fontSize: 13)),
          ),
          StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (_, s) {
              final pos = s.data ?? Duration.zero;
              final dur = _player.duration ?? Duration.zero;
              final max = dur.inMilliseconds.toDouble();
              final v = pos.inMilliseconds.toDouble().clamp(0.0, max > 0 ? max : 1.0);
              return Column(children: [
                Slider(
                    value: v,
                    max: max > 0 ? max : 1.0,
                    onChanged: max > 0
                        ? (x) => _player.seek(Duration(milliseconds: x.toInt()))
                        : null),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(_fmt(pos), style: const TextStyle(color: T.text2, fontSize: 12)),
                  Text(_fmt(dur), style: const TextStyle(color: T.text2, fontSize: 12)),
                ]),
              ]);
            },
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                iconSize: 34,
                tooltip: 'Back 15 seconds',
                onPressed: () => _skip(-15),
                icon: const Icon(Icons.replay)),
            const SizedBox(width: 8),
            _playButton(64),
            const SizedBox(width: 8),
            IconButton(
                iconSize: 34,
                tooltip: 'Forward 30 seconds',
                onPressed: () => _skip(30),
                icon: const Icon(Icons.forward_30)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _toolBtn('Speed', _speed, () => '${_speed.value}x', _cycleSpeed),
            const SizedBox(width: 10),
            _toolBtn('Sleep', _sleepIdx, () => _sleeps[_sleepIdx.value], _cycleSleep),
          ]),
          const SizedBox(height: 10),
          Expanded(
            child: StreamBuilder<int?>(
              stream: _player.currentIndexStream,
              builder: (_, s) {
                final cur = s.data ?? 0;
                return ListView.builder(
                  itemCount: _paths.length,
                  itemBuilder: (_, i) => ListTile(
                    dense: true,
                    selected: i == cur,
                    selectedColor: T.accent,
                    leading: Icon(i == cur ? Icons.graphic_eq : Icons.audiotrack),
                    title: Text(p.basenameWithoutExtension(_paths[i]),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => _player.seek(Duration.zero, index: i),
                  ),
                );
              },
            ),
          ),
        ]),
      );

  Widget _playButton(double size) => StreamBuilder<bool>(
        stream: _player.playingStream,
        builder: (_, s) {
          final playing = s.data ?? false;
          return SizedBox(
            width: size,
            height: size,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                  backgroundColor: T.accent, foregroundColor: T.onAccent),
              iconSize: size * 0.55,
              tooltip: playing ? 'Pause' : 'Play',
              onPressed: _paths.isEmpty ? null : (playing ? _player.pause : _player.play),
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            ),
          );
        },
      );

  Widget _home() => ListView(padding: const EdgeInsets.fromLTRB(20, 6, 20, 24), children: [
        const Text('Continue listening',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        if (_paths.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
                color: T.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: T.borderStrong)),
            child: const Text('No book loaded yet.\nPick some audio files to start.',
                style: TextStyle(color: T.text2, height: 1.4)),
          )
        else
          GestureDetector(
            onTap: _openPlayer,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFF192436), Color(0xFF111824)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: T.borderStrong)),
              child: Column(children: [
                Row(children: [
                  Cover(104, _title),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('${_paths.length} file(s)',
                          style: const TextStyle(color: T.text2, fontSize: 13)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                StreamBuilder<Duration>(
                  stream: _player.positionStream,
                  builder: (_, s) {
                    final pos = s.data ?? Duration.zero;
                    final dur = _player.duration ?? Duration.zero;
                    final f = dur.inMilliseconds > 0
                        ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
                        : 0.0;
                    return Column(children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text(_fmt(pos),
                            style: const TextStyle(color: T.text2, fontSize: 11, fontWeight: FontWeight.w600)),
                        Text(_fmt(dur),
                            style: const TextStyle(color: T.text2, fontSize: 11, fontWeight: FontWeight.w600)),
                      ]),
                      const SizedBox(height: 6),
                      ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                              value: f,
                              minHeight: 6,
                              color: T.accent,
                              backgroundColor: const Color(0x14FFFFFF))),
                    ]);
                  },
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: StreamBuilder<bool>(
                      stream: _player.playingStream,
                      builder: (_, s) {
                        final playing = s.data ?? false;
                        return FilledButton.icon(
                          style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                          onPressed: playing ? _player.pause : _player.play,
                          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                          label: Text(playing ? 'Pause' : 'Resume'),
                        );
                      },
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: T.text,
              side: const BorderSide(color: T.borderStrong),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          onPressed: _pick,
          icon: const Icon(Icons.library_music),
          label: const Text('Pick audio files (.m4b / .mp3 / .m4a)'),
        ),
      ]);

  Widget _placeholder(String name) => Center(
      child: Text('$name\nComing in the next milestone',
          textAlign: TextAlign.center, style: const TextStyle(color: T.text2)));

  @override
  Widget build(BuildContext context) {
    final pages = [_home(), _placeholder('Library'), _placeholder('Series'), _placeholder('Authors')];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: T.bg,
        title: const Text('Audiobook Test',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      ),
      body: Column(children: [
        Expanded(child: pages[_tab]),
        if (_paths.isNotEmpty)
          GestureDetector(
            onTap: _openPlayer,
            child: Container(
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              height: 60,
              decoration: BoxDecoration(
                  color: const Color(0xDB161F2E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: T.borderStrong)),
              child: Row(children: [
                Cover(40, ''),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(_title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                _playButton(44),
              ]),
            ),
          ),
      ]),
      bottomNavigationBar: NavigationBar(
        backgroundColor: T.elevated,
        indicatorColor: const Color(0x2938BDF8),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Library'),
          NavigationDestination(icon: Icon(Icons.collections_bookmark_outlined), selectedIcon: Icon(Icons.collections_bookmark), label: 'Series'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Authors'),
        ],
      ),
    );
  }
}
