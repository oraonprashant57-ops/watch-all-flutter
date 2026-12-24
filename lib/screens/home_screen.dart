import 'dart:async';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/addon_service.dart';
import 'detail_screen.dart';
import 'player_screen.dart';

class HomeScreen extends StatefulWidget {
  final List<MediaItem> demoItems;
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
    required this.demoItems,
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
  bool _loadingHome = true;
  String? _homeError;
  String _selectedCategory = 'All';

  List<MediaItem> _featureFilms = [];
  List<MediaItem> _sciFiHorror = [];
  List<MediaItem> _docs = [];
  List<MediaItem> _trendingAnime = [];
  List<MediaItem> _searchResults = [];

  static const List<String> _categories = [
    'All',
    'Movies',
    'Series',
    'Anime',
    'Sci-Fi',
    'Action',
    'Animation',
    'Comedy',
    'Horror',
    'Documentary',
    'Drama',
  ];

  @override
  void initState() {
    super.initState();
    _loadOnlineCategories();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOnlineCategories() async {
    setState(() {
      _loadingHome = true;
      _homeError = null;
    });
    try {
      final results = await Future.wait([
        widget.addonService.fetchArchiveMovies(collection: 'feature_films', rows: 16).catchError((_) => <MediaItem>[]),
        widget.addonService.fetchArchiveMovies(collection: 'SciFi_Horror', rows: 16).catchError((_) => <MediaItem>[]),
        widget.addonService.fetchArchiveMovies(collection: 'documentary', rows: 14).catchError((_) => <MediaItem>[]),
        widget.addonService.fetchAniListTrending(perPage: 16).catchError((_) => <MediaItem>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _featureFilms = results[0];
        _sciFiHorror = results[1];
        _docs = results[2];
        _trendingAnime = results[3];
        _loadingHome = false;
        if (results.every((list) => list.isEmpty)) {
          _homeError = 'Internet se categories load nahi ho payi. Pull down ya Retry dabao.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingHome = false;
        _homeError = 'Load error: $e';
      });
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadOnlineCategories(),
      widget.onSyncAddons(),
    ]);
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    final q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _searching = false;
        _searchResults = [];
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 420), () => _runSearch(q));
  }

  Future<void> _runSearch(String query) async {
    final lower = query.toLowerCase();
    final localPool = <MediaItem>[
      ...widget.demoItems,
      ...widget.addonItems,
      ..._featureFilms,
      ..._sciFiHorror,
      ..._docs,
      ..._trendingAnime,
    ];
    final localMatches = localPool.where((item) {
      final hay = '${item.title} ${item.genres.join(" ")} ${item.sourceLabel} ${item.year ?? ""}'.toLowerCase();
      return hay.contains(lower);
    }).toList();

    final remote = await Future.wait([
      widget.addonService.searchStremioAddons(query, widget.addons).catchError((_) => <MediaItem>[]),
      widget.addonService.fetchArchiveMovies(query: query, rows: 16).catchError((_) => <MediaItem>[]),
      widget.addonService.fetchAniListTrending(query: query, perPage: 10).catchError((_) => <MediaItem>[]),
    ]);

    final seen = <String>{};
    final merged = <MediaItem>[];
    for (final item in [...localMatches, ...remote[0], ...remote[1], ...remote[2]]) {
      final key = '${item.title.toLowerCase()}-${item.year ?? ""}';
      if (seen.add(key)) merged.add(item);
    }

    if (!mounted || _searchCtrl.text.trim() != query) return;
    setState(() {
      _searchResults = merged;
      _searching = false;
    });
  }

  bool _matchesCategory(MediaItem item) {
    if (_selectedCategory == 'All') return true;
    final cat = _selectedCategory.toLowerCase();
    if (cat == 'movies') return !item.isSeries;
    if (cat == 'series') return item.isSeries;
    final hay = '${item.genres.join(" ")} ${item.sourceLabel} ${item.title}'.toLowerCase();
    return hay.contains(cat);
  }

  void _openDetail(MediaItem item) {
    final progMatches = widget.progressList.where((p) => p.itemId == item.id);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailScreen(
          item: item,
          addons: widget.addons,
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

    // Group addon items by sourceLabel so every Stremio catalog / provider gets its own Home row!
    final addonRows = <String, List<MediaItem>>{};
    for (final item in widget.addonItems.where(_matchesCategory)) {
      addonRows.putIfAbsent(item.sourceLabel, () => []).add(item);
    }

    final allPool = <MediaItem>[
      ...widget.addonItems,
      ...widget.demoItems,
      ..._featureFilms,
      ..._sciFiHorror,
      ..._trendingAnime,
      ..._docs,
    ];
    final savedItems = allPool.where((i) => widget.watchlistIds.contains(i.id)).toList();
    final uniqueSaved = <String, MediaItem>{for (final i in savedItems) i.id: i}.values.toList();

    final hero = widget.addonItems.isNotEmpty
        ? widget.addonItems.first
        : (_featureFilms.isNotEmpty ? _featureFilms.first : widget.demoItems.first);

    final filteredDemos = widget.demoItems.where(_matchesCategory).toList();
    final filteredFeature = _featureFilms.where(_matchesCategory).toList();
    final filteredSciFi = _sciFiHorror.where(_matchesCategory).toList();
    final filteredAnime = _trendingAnime.where(_matchesCategory).toList();
    final filteredDocs = _docs.where(_matchesCategory).toList();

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
                  hintText: 'Search movies, anime, addons, archive...',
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
                    _searching = false;
                  });
                },
              )
            : null,
        actions: [
          if (!_searchOpen)
            IconButton(
              tooltip: 'Search all sources',
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _searchOpen = true),
            ),
          IconButton(
            tooltip: 'Addons & Repositories',
            onPressed: widget.onOpenAddons,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: isSearchActive
          ? _buildSearchView()
          : RefreshIndicator(
              color: const Color(0xFFE50914),
              onRefresh: _refreshAll,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 28),
                children: [
                  if (_loadingHome || widget.syncingAddons)
                    const LinearProgressIndicator(
                      minHeight: 2.5,
                      color: Color(0xFFE50914),
                      backgroundColor: Colors.transparent,
                    ),

                  // Quick Search Bar Pill on Home (always visible!)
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
                              Text('Search movies, series, anime, archive...', style: TextStyle(color: Colors.white54, fontSize: 13.5)),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Category Filter Chips
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      itemCount: _categories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final cat = _categories[idx];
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

                  if (_selectedCategory == 'All')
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
                                onProgressUpdate: (pos, dur) {
                                  widget.onSaveProgress(
                                    WatchProgress(
                                      itemId: hero.id,
                                      title: hero.title,
                                      poster: hero.poster,
                                      backdrop: hero.backdrop,
                                      sourceLabel: hero.sourceLabel,
                                      positionMs: pos.inMilliseconds,
                                      durationMs: dur.inMilliseconds,
                                      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                                      servers: hero.servers,
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                        } else {
                          _openDetail(hero);
                        }
                      },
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
                  if (_selectedCategory == 'All' && uniqueSaved.isNotEmpty)
                    _MediaRow(title: 'My Watchlist', items: uniqueSaved, onTap: _openDetail),

                  // Error banner if offline
                  if (_homeError != null && !_loadingHome)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3F1D1D),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.wifi_off, color: Colors.redAccent, size: 20),
                            const SizedBox(width: 10),
                            Expanded(child: Text(_homeError!, style: const TextStyle(fontSize: 12))),
                            TextButton(onPressed: _loadOnlineCategories, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    ),

                  // Real Addon Catalog Rows (1 row per catalog/provider!)
                  ...addonRows.entries.map((entry) => _MediaRow(title: entry.key, items: entry.value, onTap: _openDetail)),

                  if (filteredDemos.isNotEmpty)
                    _MediaRow(title: 'Open Cinema (Instant libmpv)', items: filteredDemos, onTap: _openDetail),

                  if (filteredFeature.isNotEmpty)
                    _MediaRow(title: 'Feature Films (HTTPS Cloud)', items: filteredFeature, onTap: _openDetail),

                  if (filteredAnime.isNotEmpty)
                    _MediaRow(title: 'Trending Anime (AniList)', items: filteredAnime, onTap: _openDetail),

                  if (filteredSciFi.isNotEmpty)
                    _MediaRow(title: 'Sci-Fi & Horror Classics', items: filteredSciFi, onTap: _openDetail),

                  if (filteredDocs.isNotEmpty)
                    _MediaRow(title: 'Documentaries', items: filteredDocs, onTap: _openDetail),

                  if (!_loadingHome &&
                      addonRows.isEmpty &&
                      filteredDemos.isEmpty &&
                      filteredFeature.isEmpty &&
                      filteredSciFi.isEmpty &&
                      filteredAnime.isEmpty &&
                      filteredDocs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          const Icon(Icons.movie_filter_outlined, size: 48, color: Colors.white30),
                          const SizedBox(height: 10),
                          Text('No "$_selectedCategory" titles loaded yet.', style: const TextStyle(color: Colors.white70)),
                          const SizedBox(height: 10),
                          FilledButton(onPressed: _refreshAll, child: const Text('Refresh')),
                        ],
                      ),
                    ),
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
            Text('Searching addons, AniList & HTTPS Cloud...', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
    }
    if (_searchResults.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Koi result nahi mila. Dusra title try karo ya Addons install karo.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(14),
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
              Text('${item.year ?? ""} • ${item.sourceLabel}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white60)),
            ],
          ),
        );
      },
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

  const _MediaRow({required this.title, required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Row(
            children: [
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              Text('${items.length}', style: const TextStyle(fontSize: 11.5, color: Colors.white38)),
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
