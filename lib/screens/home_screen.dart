import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/addon_service.dart';
import 'detail_screen.dart';
import 'player_screen.dart';

class HomeScreen extends StatelessWidget {
  final List<MediaItem> demoItems;
  final List<MediaItem> addonItems;
  final List<InstalledAddon> addons;
  final bool streamingMode;
  final AddonService addonService;
  final VoidCallback onOpenAddons;

  const HomeScreen({
    super.key,
    required this.demoItems,
    required this.addonItems,
    required this.addons,
    required this.streamingMode,
    required this.addonService,
    required this.onOpenAddons,
  });

  @override
  Widget build(BuildContext context) {
    final hero = addonItems.isNotEmpty ? addonItems.first : demoItems.first;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFF2E44), Color(0xFF9E0B1A)]),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: const Text('W', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
            const SizedBox(width: 8),
            const Text('WATCH ', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)),
            const Text('ALL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1, color: Color(0xFFE50914))),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Install Addon / manifest.json',
            onPressed: onOpenAddons,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _HeroBanner(
            item: hero,
            onPlay: () {
              if (hero.servers.isNotEmpty) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PlayerScreen(
                      title: hero.title,
                      sources: hero.servers,
                      subtitles: hero.subtitles,
                    ),
                  ),
                );
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DetailScreen(
                      item: hero,
                      addons: addons,
                      streamingMode: streamingMode,
                      addonService: addonService,
                    ),
                  ),
                );
              }
            },
            onDetails: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DetailScreen(
                  item: hero,
                  addons: addons,
                  streamingMode: streamingMode,
                  addonService: addonService,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: InkWell(
              onTap: onOpenAddons,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFE50914).withValues(alpha: 0.16),
                      const Color(0xFF7C3AED).withValues(alpha: 0.18),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.extension, color: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            addons.isEmpty ? 'Add Stremio addon / manifest.json' : '${addons.length} addon(s) installed',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                          const Text(
                            'Native libmpv engine • Fast HTTPS • Multi-quality',
                            style: TextStyle(color: Colors.white70, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ),
          if (addonItems.isNotEmpty)
            _MediaRow(
              title: 'From Installed Addons',
              items: addonItems,
              onTap: (item) => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DetailScreen(
                    item: item,
                    addons: addons,
                    streamingMode: streamingMode,
                    addonService: addonService,
                  ),
                ),
              ),
            ),
          _MediaRow(
            title: 'Open Cinema (Test libmpv Now)',
            items: demoItems,
            onTap: (item) => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DetailScreen(
                  item: item,
                  addons: addons,
                  streamingMode: streamingMode,
                  addonService: addonService,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onPlay;
  final VoidCallback onDetails;

  const _HeroBanner({required this.item, required this.onPlay, required this.onDetails});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      height: 230,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2B1020), Color(0xFF101324)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.backdrop.isNotEmpty)
            Image.network(item.backdrop, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xEE07070B)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    _Chip(text: item.sourceLabel, bg: const Color(0xFFE50914)),
                    _Chip(text: item.quality, bg: Colors.black54),
                    _Chip(text: 'MPV', bg: const Color(0xFF6D28D9)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: onPlay,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Watch Now'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: onDetails,
                      icon: const Icon(Icons.list),
                      label: const Text('Sources'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color bg;
  const _Chip({required this.text, required this.bg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
    );
  }
}

class _MediaRow extends StatelessWidget {
  final String title;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onTap;

  const _MediaRow({required this.title, required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
        ),
        SizedBox(
          height: 220,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, idx) {
              final item = items[idx];
              return GestureDetector(
                onTap: () => onTap(item),
                child: SizedBox(
                  width: 132,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Container(
                          width: 132,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: const LinearGradient(colors: [Color(0xFF1F1830), Color(0xFF10131F)]),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                          ),
                          child: item.poster.isNotEmpty
                              ? Image.network(item.poster, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _FallbackArt(title: item.title))
                              : _FallbackArt(title: item.title),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      Text('${item.year ?? ''} • ${item.quality}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FallbackArt extends StatelessWidget {
  final String title;
  const _FallbackArt({required this.title});

  @override
  Widget build(BuildContext context) {
    final initials = title.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join();
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(initials, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Colors.white.withValues(alpha: 0.35))),
          const SizedBox(height: 4),
          Text(title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
