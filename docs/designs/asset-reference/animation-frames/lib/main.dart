import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const SpriteDemoApp());

/// Playback uses the uncompressed RGBA PNG sequence.
/// No plugin, remote service, WebView, or animation SDK is required.
class SpriteSequence {
  final String key;
  final List<String> frames;
  final List<int> durationsMs;
  final bool loop;
  final String note;

  const SpriteSequence({
    required this.key,
    required this.frames,
    required this.durationsMs,
    required this.loop,
    required this.note,
  });

  factory SpriteSequence.fromManifest(String key, Map<String, dynamic> data) {
    final frames = List<String>.from(data['frames'] as List);
    final durations = List<int>.from(data['frame_durations_ms'] as List);
    if (frames.isEmpty || durations.length != frames.length) {
      throw FormatException('Invalid sprite sequence: $key');
    }
    return SpriteSequence(
      key: key,
      frames: frames,
      durationsMs: durations,
      loop: data['loop'] as bool,
      note: data['notes'] as String? ?? '',
    );
  }
}

Future<Map<String, SpriteSequence>> loadSprites() async {
  final text = await rootBundle.loadString('assets/animations/manifest.json');
  final root = jsonDecode(text) as Map<String, dynamic>;
  final animations = root['animations'] as Map<String, dynamic>;
  return animations.map((key, value) => MapEntry(
        key,
        SpriteSequence.fromManifest(key, value as Map<String, dynamic>),
      ));
}

/// Plays a series of 512x512 RGBA frames with per-frame durations.
/// Animations are frame swaps, not skeletal rigs or interpolated motion.
class SpritePlayer extends StatefulWidget {
  final SpriteSequence sequence;
  final bool reduceMotion;
  final double size;
  final VoidCallback? onFinished;

  const SpritePlayer({
    super.key,
    required this.sequence,
    this.reduceMotion = false,
    this.size = 320,
    this.onFinished,
  });

  @override
  State<SpritePlayer> createState() => _SpritePlayerState();
}

class _SpritePlayerState extends State<SpritePlayer> {
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _queueNext();
  }

  @override
  void didUpdateWidget(covariant SpritePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sequence.key != widget.sequence.key ||
        oldWidget.reduceMotion != widget.reduceMotion) {
      _timer?.cancel();
      _index = 0;
      _queueNext();
    }
  }

  void _queueNext() {
    if (widget.reduceMotion || widget.sequence.frames.length <= 1) return;
    _timer = Timer(
      Duration(milliseconds: widget.sequence.durationsMs[_index]),
      () {
        if (!mounted) return;
        final nextIndex = _index + 1;
        if (nextIndex == widget.sequence.frames.length) {
          if (!widget.sequence.loop) {
            widget.onFinished?.call();
            return; // Hold last frame, do not repeat.
          }
          setState(() => _index = 0);
        } else {
          setState(() => _index = nextIndex);
        }
        _queueNext();
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.sequence.frames[_index];
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Image.asset(
        frame,
        key: ValueKey(frame),
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        semanticLabel: '積みゲー救出隊キャラクターアニメーション',
      ),
    );
  }
}

class SpriteDemoApp extends StatelessWidget {
  const SpriteDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '積みゲー救出隊 Animation Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffbb7c53)),
        scaffoldBackgroundColor: const Color(0xfff6eedc),
      ),
      home: const SpriteDemoScreen(),
    );
  }
}

class SpriteDemoScreen extends StatefulWidget {
  const SpriteDemoScreen({super.key});
  @override
  State<SpriteDemoScreen> createState() => _SpriteDemoScreenState();
}

class _SpriteDemoScreenState extends State<SpriteDemoScreen> {
  late final Future<Map<String, SpriteSequence>> _sprites = loadSprites();
  String _choice = 'duo_intro';
  int _playCount = 0;
  bool _manuallyReduceMotion = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('積みゲー救出隊｜アニメーション試作')),
      body: FutureBuilder<Map<String, SpriteSequence>>(
        future: _sprites,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('素材の読み込みに失敗: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snapshot.data!;
          final keys = all.keys.toList();
          final selected = all[_choice] ?? all.values.first;
          final reduce = MediaQuery.of(context).disableAnimations || _manuallyReduceMotion;
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text('しおり ＆ トト',
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                const Text('透過PNG連番をFlutter標準機能で再生しています。'),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _choice,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(), labelText: 'アニメーション',
                  ),
                  isExpanded: true,
                  items: keys.map((key) => DropdownMenuItem(
                    value: key,
                    child: Text(key.replaceAll('_', ' / ')),
                  )).toList(),
                  onChanged: (value) => setState(() {
                    if (value != null) _choice = value;
                    _playCount++;
                  }),
                ),
                const SizedBox(height: 10),
                Center(
                  child: SpritePlayer(
                    key: ValueKey('$_choice/$_playCount/$reduce'),
                    sequence: selected,
                    reduceMotion: reduce,
                    size: 300,
                  ),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => setState(() => _playCount++),
                      icon: const Icon(Icons.replay),
                      label: const Text('もう一度再生'),
                    ),
                  ),
                ]),
                SwitchListTile.adaptive(
                  title: const Text('動きを減らす'),
                  subtitle: const Text('OS側の動きを減らす設定にも対応'),
                  value: _manuallyReduceMotion,
                  onChanged: (v) => setState(() => _manuallyReduceMotion = v),
                ),
                const SizedBox(height: 8),
                Text(selected.note,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                Text('フレーム数：${selected.frames.length} / ループ：${selected.loop ? 'あり' : 'なし'}'),
                const Text('正式版では、記録保存・再開などのイベントに連動させます。'),
              ],
            ),
          );
        },
      ),
    );
  }
}
