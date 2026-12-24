import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/addon_service.dart';
import 'player_screen.dart';

class DetailScreen extends StatefulWidget {
  final MediaItem item;
  final List<InstalledAddon> addons;
  final bool streamingMode;
  final AddonService addonService;

  const DetailScreen({
    super.key,
    required this.item,
    required this.addons,
    required this.streamingMode,
    required this.addonService,
  });

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  bool _loadingSources = false;
  List<StreamSource> _sources = [];
  List<SubtitleSource> _subs = [];

  @override
  void initState() {
    super.initState();
    _sources = [...widget.item.servers];
    _subs = [...widget.item.subtitles];
    _hydrate();
  }

  Future<void> _hydrate() async {
    setState(() => _loadingSources = true);
    try {
      if (widget.item.archiveId != null && widget.item.servers.isEmpty) {
        await widget.addonService.hydrateArchiveItem(widget.item);
        _sources = [...widget.item.servers];
        _subs = [...widget.item.subtitles];
      }
      if (widget.item.stremioId != null) {
        await widget.addonService.hydrateStremioMeta(widget.item, widget.addons);
        final (addonStreams, addonSubs) = await widget.addonService.fetchAddonStreamsAndSubs(
          widget.item.type,
          widget.item.stremioId!,
          widget.addons,
        );
        final base = widget.item.servers;
        _sources = widget.streamingMode ? [...base, ...addonStreams] : [...addonStreams, ...base];
        _subs = [..._subs, ...addonSubs];
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loadingSources = false);
  }

  void _openPlayer(int initialIndex) {
    if (_sources.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          title: widget.item.title,
          sources: _sources,
          subtitles: _subs,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Scaffold(
      appBar: AppBar(title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            height: 200,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: const Color(0xFF141422),
            ),
            child: item.backdrop.isNotEmpty
                ? Image.network(item.backdrop, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.movie, size: 54, color: Colors.white30)))
                : const Center(child: Icon(Icons.movie, size: 54, color: Colors.white30)),
          ),
          const SizedBox(height: 14),
          Text(item.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(
            [if (item.year != null) item.year!, item.quality, item.sourceLabel].join(' • '),
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
          if (item.synopsis.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(item.synopsis, style: const TextStyle(color: Colors.white70, height: 1.45)),
          ],
          const SizedBox(height: 16),
          if (_sources.isNotEmpty)
            FilledButton.icon(
              onPressed: () => _openPlayer(0),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Play in libmpv'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Text('Sources & Qualities', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const Spacer(),
              if (_loadingSources) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: 10),
          if (!_loadingSources && _sources.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF12121C),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: const Text(
                'No HTTPS sources found yet. Install a Stremio stream addon in the Addons tab.',
                style: TextStyle(color: Colors.white70),
              ),
            ),
          ...List.generate(_sources.length, (idx) {
            final s = _sources[idx];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: () => _openPlayer(idx),
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFF6D28D9).withValues(alpha: 0.25),
                  child: const Icon(Icons.play_arrow, color: Colors.white),
                ),
                title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(
                  [s.quality, if (s.isHls) 'HLS' else 'MP4', if (s.addonName.isNotEmpty) s.addonName, if (s.description.isNotEmpty) s.description].join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: Colors.white60),
                ),
                trailing: const Text('MPV', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFA78BFA), fontSize: 11)),
              ),
            );
          }),
          if (_subs.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('${_subs.length} subtitle track(s) auto-loaded into libmpv', style: const TextStyle(color: Colors.white60, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}
