import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/storage_service.dart';
import 'player_screen.dart';

class DirectScreen extends StatefulWidget {
  final StorageService storage;
  const DirectScreen({super.key, required this.storage});

  @override
  State<DirectScreen> createState() => _DirectScreenState();
}

class _DirectScreenState extends State<DirectScreen> {
  final _urlCtrl = TextEditingController();
  final _subCtrl = TextEditingController();
  List<String> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final list = await widget.storage.loadDirectHistory();
    if (!mounted) return;
    setState(() => _history = list);
  }

  Future<void> _playUrl(String raw) async {
    final url = raw.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid https:// stream URL')),
      );
      return;
    }
    await widget.storage.addDirectHistory(url);
    await _loadHistory();
    final subUrl = _subCtrl.text.trim();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          title: url.split('/').last.split('?').first,
          sources: [
            StreamSource(
              name: 'Direct HTTPS (libmpv)',
              url: url,
              quality: 'Auto',
              isHls: RegExp(r'\.m3u8(\?|$)', caseSensitive: false).hasMatch(url),
            ),
          ],
          subtitles: subUrl.startsWith('http')
              ? [SubtitleSource(lang: 'Custom', url: subUrl)]
              : const [],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Direct HTTPS → libmpv')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Paste any HTTPS MP4, MKV, WebM, HLS (.m3u8), or DASH (.mpd) stream link and play directly with native libmpv.',
            style: TextStyle(color: Colors.white70, height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _urlCtrl,
            decoration: InputDecoration(
              labelText: 'Stream URL',
              hintText: 'https://example.com/movie.m3u8',
              prefixIcon: const Icon(Icons.link),
              filled: true,
              fillColor: const Color(0xFF141422),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _subCtrl,
            decoration: InputDecoration(
              labelText: 'Subtitle URL (optional .srt / .vtt / .ass)',
              prefixIcon: const Icon(Icons.subtitles_outlined),
              filled: true,
              fillColor: const Color(0xFF141422),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _playUrl(_urlCtrl.text),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Play in Native libmpv'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text('Recent Streams', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 8),
            ..._history.map((u) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(u, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                    onTap: () => _playUrl(u),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}
