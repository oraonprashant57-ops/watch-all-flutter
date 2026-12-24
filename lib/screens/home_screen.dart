import 'dart:async';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/addon_service.dart';
import 'detail_screen.dart';
import 'player_screen.dart';

class HomeScreen extends StatefulWidget {
  final List<MediaItem> addonItems;
  final List<InstalledAddon> addons;
  final List<WatchProgress> progressList;
  final List<String> watchlistIds;
  final bool streamingMode;
  final bool syncingAddons;
  final AddonService addonService;
  final VoidCallback onOpenAddons;
  final Future<void> Function() onSyncAddons;
  final Future<void> Function(WatchProgress entry) onSaveProgress;
  final Future<void> Function(String itemId) onToggleWatchlist;

  const HomeScreen({
    super.key,
    required this.addonItems,
    required this.addons,
    required this.progressList,
    required this.watchlistIds,
    required this.streamingMode,
    required this.syncingAddons,
    required this.addonService,
    required this.onOpenAddons,
    required this.onSyncAddons,
    required this.onSaveProgress,
    required this.onToggleWatchlist,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  bool _searchOpen = false;
  bool _searching = false;
  String _selectedCategory = 'All';

  List<MediaItem> _searchResults = [];
  List<MediaItem> _relatedResults = [];

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    final q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _searching = false;
        _searchResults = [];
        _relatedResults = [];
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String query) async {
    final localMatches = AddonService.filterAndRankSearch(widget.addonItems, query);

    final addonMatches = await widget.addonService
        .searchStremioAddons(query, widget.addons)
        .catchError((_) => <MediaItem>[]);

    final merged = AddonService.filterAndRankSearch([...addonMatches, ...localMatches], query);
    final seen = <String>{
      for (final m in merged) '${m.title.toLowerCase()}-${m.year ?? ""}-${m.type}'
    };

    // Build Netflix-style "Related / More Like This" recommendations based on matched genres & type
    final targetGenres = <String>{};
    final targetTypes = <String>{};
    for (final m in merged.take(6)) {
      targetTypes.add(m.type);
      for (final g in m.genres) {
        final gl = g.toLowerCase();
        if (gl.isNotEmpty) targetGenres.add(gl);
      }
    }

    final related = <MediaItem>[];
    for (final candidate in widget.addonItems) {
      final key = '${candidate.title.toLowerCase()}-${candidate.year ?? ""}-${candidate.type}';
      if (seen.contains(key)) continue;
      final sharesGenre = candidate.genres.any((g) => targetGenres.contains(g.toLowerCase()));
      final sharesType = targetTypes.contains(candidate.type);
      if (sharesGenre || (merged.isNotEmpty && sharesType)) {
        seen.add(key);
        related.add(candidate);
      }
    }

    if (!mounted || _searchCtrl.text.trim() != query) return;
    setState(() {
      _searchResults = merged;
      _relatedResults = related.take(18).toList();
      _searching = false;
    });
  }

  List<String> _buildDynamicCategories() {
    final counts = <String, int>{};
    bool hasMovies = false;
    bool hasSeries = false;
    for (final item in widget.addonItems) {
      if (item.isSeries) {
        hasSeries = true;
      } else {
        hasMovies = true;
      }
      for (final g in item.genres) {
        final clean = g.trim();
        if (clean.isEmpty || clean.length > 22) continue;
        counts[clean] = (counts[clean] ?? 0) + 1;
      }
    }
    final topGenres = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [
      'All',
      if (hasMovies) 'Movies',
      if (hasSeries) 'Series',
      ...topGenres.take(10).map((e) => e.key),
    ];
  }

  bool _matchesCategory(MediaItem item) {
    if (_selectedCategory == 'All') return true;
    final cat = _selectedCategory.toLowerCase();
    if (cat == 'movies') return !item.isSeries;
    if (cat == 'series') return item.isSeries;
    return item.genres.any((g) => g.toLowerCase() == cat) ||
        item.sourceLabel.toLowerCase().contains(cat);
  }

  void _openDetail(MediaItem item) {
    final progMatches = widget.progressList.where((p) => p.itemId == item.id);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailScreen(
          item: item,
          addons: widget.addons,
          allItems: widget.addonItems,
          streamingMode: widget.streamingMode,
          addonService: widget.addonService,
          progress: progMatches.isEmpty ? null : progMatches.first,
          isSaved: widget.watchlistIds.contains(item.id),
          onSaveProgress: widget.onSaveProgress,
          onToggleWatchlist: () => widget.onToggleWatchlist(item.id),
        ),
      ),
    );
  }

  void _resumeProgress(WatchProgress prog) {
    if (prog.servers.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          title: prog.title,
          sources: prog.servers,
          initialPosition: Duration(milliseconds: prog.positionMs),
          onProgressUpdate: (pos, dur) {
            widget.onSaveProgress(
              WatchProgress(
                itemId: prog.itemId,
                title: prog.title,
                poster: prog.poster,
                backdrop: prog.backdrop,
                sourceLabel: prog.sourceLabel,
                positionMs: pos.inMilliseconds,
                durationMs: dur.inMilliseconds,
                updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                servers: prog.servers,
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSearchActive = _searchOpen && _searchCtrl.text.trim().isNotEmpty;
    final categories = _buildDynamicCategories();
    if (!categories.contains(_selectedCategory)) _selectedCategory = 'All';

    // Group installed addon items by their exact catalog row label
    final addonRows = <String, List<MediaItem>>{};
    for (final item in widget.addonItems.where(_matchesCategory)) {
      addonRows.putIfAbsent(item.sourceLabel, () => []).add(item);
    }

    final savedItems = <String, MediaItem>{
      for (final i in widget.addonItems.where((i) => widget.watchlistIds.contains(i.id))) i.id: i
    }.values.toList();

    final hero = widget.addonItems.isNotEmpty ? widget.addonItems.first : null;

    return Scaffold(
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onSearchChanged,
                onSubmitted: _runSearch,
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Search movies & series in your addons...',
                  border: InputBorder.none,
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
                ),
              )
            : Row(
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
        leading: _searchOpen
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() {
                    _searchOpen = false;
                    _searchCtrl.clear();
                    _searchResults = [];
                    _relatedResults = [];
                    _searching = false;
                  });
                },
              )
            : null,
        actions: [
          if (!_searchOpen)
            IconButton(
              tooltip: 'Search addons',
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _searchOpen = true),
            ),
          IconButton(
            tooltip: 'Install Addon / Repo',
            onPressed: widget.onOpenAddons,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: isSearchActive
          ? _buildSearchView()
          : RefreshIndicator(
              color: const Color(0xFFE50914),
              onRefresh: widget.onSyncAddons,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 28),
                children: [
                  if (widget.syncingAddons)
                    const LinearProgressIndicator(
                      minHeight: 2.5,
                      color: Color(0xFFE50914),
                      backgroundColor: Colors.transparent,
                    ),

                  // Always-visible Search bar pill
                  if (!_searchOpen)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _searchOpen = true),
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141422),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.search, color: Colors.white54, size: 20),
                              SizedBox(width: 10),
                              Text('Search movies & series...', style: TextStyle(color: Colors.white54, fontSize: 13.5)),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Dynamic Category Chips from installed addons
                  if (categories.length > 1)
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        itemCount: categories.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final cat = categories[idx];
                          final active = _selectedCategory == cat;
                          return ChoiceChip(
                            label: Text(cat, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: active ? Colors.black : Colors.white)),
                            selected: active,
                            selectedColor: Colors.white,
                            backgroundColor: const Color(0xFF141422),
                            side: BorderSide(color: active ? Colors.white : Colors.white12),
                            onSelected: (_) => setState(() => _selectedCategory = cat),
                          );
                        },
                      ),
                    ),

                  // Clean Empty State when user hasn't installed any addons yet
                  if (widget.addonItems.isEmpty && !widget.syncingAddons)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 36, 18, 24),
                      child: Container(
                        padding: const EdgeInsets.all(26),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10101A),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 62,
                              height: 62,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE50914).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Icon(Icons.extension_outlined, size: 32, color: Color(0xFFE50914)),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'No addon catalogs loaded yet',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Apna Stremio addon link (manifest.json) ya JSON repository add karo — uski saari movie & series categories seedha yahan Home page par show hongi.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white60, height: 1.4, fontSize: 13),
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: widget.onOpenAddons,
                              icon: const Icon(Icons.add),
                              label: const Text('+ Add Addon / Repo'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(210, 48),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Hero Billboard (from user's installed addon!)
                  if (_selectedCategory == 'All' && hero != null)
                    _HeroBanner(
                      item: hero,
                      onPlay: () => _openDetail(hero),
                      onDetails: () => _openDetail(hero),
                    ),

                  // Continue Watching Row
                  if (_selectedCategory == 'All' && widget.progressList.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 10),
                      child: Text('Continue Watching', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                    ),
                    SizedBox(
                      height: 152,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: widget.progressList.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (_, idx) {
                          final p = widget.progressList[idx];
                          final minsLeft = ((p.durationMs - p.positionMs) / 60000).ceil().clamp(0, 999);
                          return GestureDetector(
                            onTap: () => _resumeProgress(p),
                            child: SizedBox(
                              width: 210,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Container(
                                      clipBehavior: Clip.antiAlias,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        color: const Color(0xFF181828),
                                      ),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (p.backdrop.isNotEmpty)
                                            Image.network(p.backdrop, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                                          Container(color: Colors.black38),
                                          const Center(child: Icon(Icons.play_circle_fill, size: 42, color: Colors.white)),
                                          Positioned(
                                            left: 0,
                                            right: 0,
                                            bottom: 0,
                                            child: LinearProgressIndicator(
                                              value: p.fraction,
                                              minHeight: 4,
                                              color: const Color(0xFFE50914),
                                              backgroundColor: Colors.white24,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                                  Text('$minsLeft min left • Resume', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],

                  // Saved / Watchlist Row
                  if (_selectedCategory == 'All' && savedItems.isNotEmpty)
                    _MediaRow(
                      title: 'My Watchlist',
                      items: savedItems,
                      onTap: _openDetail,
                      onSeeAll: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CategoryAllScreen(
                            title: 'My Watchlist',
                            items: savedItems,
                            onTap: _openDetail,
                          ),
                        ),
                      ),
                    ),

                  // Every catalog row from the user's installed addon(s) with right-side "All >" button!
                  ...addonRows.entries.map((entry) => _MediaRow(
                        title: entry.key,
                        items: entry.value,
                        onTap: _openDetail,
                        onSeeAll: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CategoryAllScreen(
                              title: entry.key,
                              items: entry.value,
                              onTap: _openDetail,
                            ),
                          ),
                        ),
                      )),
                ],
              ),
            ),
    );
  }

  Widget _buildSearchView() {
    if (_searching) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Color(0xFFE50914)),
            SizedBox(height: 12),
            Text('Searching your addons...', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off, size: 46, color: Colors.white30),
              const SizedBox(height: 10),
              Text(
                widget.addons.isEmpty
                    ? 'Pehle Addons tab me jaake apna addon install karo.'
                    : 'Is search ke liye koi result nahi mila.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Text('Top Results (${_searchResults.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: 0.62,
            mainAxisSpacing: 12,
            crossAxisSpacing: 10,
          ),
          itemCount: _searchResults.length,
          itemBuilder: (_, idx) {
            final item = _searchResults[idx];
            return GestureDetector(
              onTap: () => _openDetail(item),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: const Color(0xFF161624),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: item.poster.isNotEmpty
                          ? Image.network(item.poster, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _FallbackArt(title: item.title))
                          : _FallbackArt(title: item.title),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  Text('${item.year ?? ""} • ${item.type == "series" ? "Series" : "Movie"}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white60)),
                ],
              ),
            );
          },
        ),
        if (_relatedResults.isNotEmpty) ...[
          const SizedBox(height: 10),
          _MediaRow(title: 'More Like This (Related)', items: _relatedResults, onTap: _openDetail),
        ],
      ],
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
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      height: 215,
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
                colors: [Colors.transparent, Color(0xF007070B)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    _Chip(text: item.sourceLabel, bg: const Color(0xFFE50914)),
                    _Chip(text: item.quality, bg: Colors.black54),
                    _Chip(text: '★ ${item.rating}', bg: Colors.black54),
                    const _Chip(text: 'MPV', bg: Color(0xFF6D28D9)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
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
                      icon: const Icon(Icons.info_outline),
                      label: const Text('Details'),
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
      child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
    );
  }
}

class _MediaRow extends StatelessWidget {
  final String title;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onTap;
  final VoidCallback? onSeeAll;

  const _MediaRow({
    required this.title,
    required this.items,
    required this.onTap,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 8, 10),
          child: Row(
            children: [
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              if (onSeeAll != null)
                TextButton(
                  onPressed: onSeeAll,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFE50914),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('All (${items.length})', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 218,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 11),
            itemBuilder: (_, idx) {
              final item = items[idx];
              return GestureDetector(
                onTap: () => onTap(item),
                child: SizedBox(
                  width: 128,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Container(
                          width: 128,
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
                      Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                      Text('${item.year ?? ""} • ${item.quality}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 10.5)),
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

class CategoryAllScreen extends StatelessWidget {
  final String title;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onTap;

  const CategoryAllScreen({
    super.key,
    required this.title,
    required this.items,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('$title (${items.length})', maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 0.62,
          mainAxisSpacing: 12,
          crossAxisSpacing: 10,
        ),
        itemCount: items.length,
        itemBuilder: (_, idx) {
          final item = items[idx];
          return GestureDetector(
            onTap: () => onTap(item),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: const Color(0xFF161624),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: item.poster.isNotEmpty
                        ? Image.network(item.poster, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _FallbackArt(title: item.title))
                        : _FallbackArt(title: item.title),
                  ),
                ),
                const SizedBox(height: 5),
                Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                Text('${item.year ?? ""} • ${item.quality}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white60)),
              ],
            ),
          );
        },
      ),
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
          Text(initials, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white.withValues(alpha: 0.35))),
          const SizedBox(height: 4),
          Text(title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
