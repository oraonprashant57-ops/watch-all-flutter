import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/models.dart';

class PlayerScreen extends StatefulWidget {
  final String title;
  final List<StreamSource> sources;
  final List<SubtitleSource> subtitles;
  final int initialIndex;

  const PlayerScreen({
    super.key,
    required this.title,
    required this.sources,
    this.subtitles = const [],
    this.initialIndex = 0,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player _player;
  late final VideoController _controller;
  late int _sourceIdx;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    _sourceIdx = widget.initialIndex.clamp(0, widget.sources.length - 1);
    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'Watch all',
        logLevel: MPVLogLevel.warn,
      ),
    );
    _controller = VideoController(_player);

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _openSource(_sourceIdx);
  }

  Future<void> _openSource(int index) async {
    setState(() => _sourceIdx = index);
    final src = widget.sources[index];
    await _player.open(Media(src.url));
    if (widget.subtitles.isNotEmpty) {
      final sub = widget.subtitles.first;
      await _player.setSubtitleTrack(SubtitleTrack.uri(sub.url, title: sub.lang, language: sub.lang));
    }
    await _player.setRate(_speed);
  }

  @override
  void dispose() {
    _player.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _showSettingsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF12121C),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            const Text('MPV Player Settings', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (widget.sources.length > 1) ...[
              const Text('Sources / Qualities', style: TextStyle(color: Colors.white60, fontSize: 12)),
              ...List.generate(widget.sources.length, (i) {
                final s = widget.sources[i];
                return ListTile(
                  leading: Icon(i == _sourceIdx ? Icons.check_circle : Icons.circle_outlined, color: i == _sourceIdx ? const Color(0xFFE50914) : Colors.white54),
                  title: Text(s.name),
                  subtitle: Text('${s.quality} • ${s.isHls ? "HLS" : "MP4"}'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openSource(i);
                  },
                );
              }),
              const Divider(),
            ],
            const Text('Playback Speed', style: TextStyle(color: Colors.white60, fontSize: 12)),
            Wrap(
              spacing: 8,
              children: [0.75, 1.0, 1.25, 1.5, 2.0]
                  .map((r) => ChoiceChip(
                        label: Text('${r}x'),
                        selected: _speed == r,
                        onSelected: (_) {
                          setState(() => _speed = r);
                          _player.setRate(r);
                          Navigator.pop(ctx);
                        },
                      ))
                  .toList(),
            ),
            if (widget.subtitles.isNotEmpty) ...[
              const Divider(),
              const Text('Subtitles', style: TextStyle(color: Colors.white60, fontSize: 12)),
              ListTile(
                title: const Text('Off'),
                onTap: () {
                  _player.setSubtitleTrack(SubtitleTrack.no());
                  Navigator.pop(ctx);
                },
              ),
              ...widget.subtitles.map((sub) => ListTile(
                    title: Text('${sub.lang} (${sub.addonName})'),
                    onTap: () {
                      _player.setSubtitleTrack(SubtitleTrack.uri(sub.url, title: sub.lang, language: sub.lang));
                      Navigator.pop(ctx);
                    },
                  )),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.sources[_sourceIdx];
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Center(child: Video(controller: _controller)),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          Text('${active.name} • ${active.quality} • libmpv', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Quality / Speed / Subtitles',
                      icon: const Icon(Icons.tune, color: Colors.white),
                      onPressed: _showSettingsSheet,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
