import 'dart:async';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/addon_service.dart';
import 'detail_screen.dart';

class CloudScreen extends StatefulWidget {
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final List<WatchProgress> progressList;
  final List<String> watchlistIds;
  final bool streamingMode;
  final Future<void> Function(WatchProgress entry) onSaveProgress;
  final Future<void> Function(String itemId) onToggleWatchlist;

  const CloudScreen({
    super.key,
    required this.addonService,
    required this.addons,
    required this.progressList,
    required this.watchlistIds,
    required this.streamingMode,
    required this.onSaveProgress,
    required this.onToggleWatchlist,
  });

  @override
  State<CloudScreen> createState() => _CloudScreenState();
}

class _CloudScreenState extends State<CloudScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<MediaItem> _items = [];
  bool _loading = true;
  String? _error;
  String _collection = '';

  static const _collections = <(String, String)>[
    ('', 'All'),
    ('feature_films', 'Feature Films'),
    ('SciFi_Horror', 'Sci-Fi & Horror'),
    ('opensource_movies', 'Open Source'),
    ('animationandcartoons', 'Animation'),
    ('documentary', 'Documentary'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load([String? query]) async {
    final q = (query ?? _searchCtrl.text).trim();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.addonService.fetchArchiveMovies(
        query: q,
        collection: _collection,
        rows: 24,
      );
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load Internet Archive ($e)';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () => _load(val));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HTTPS Cloud'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: () => _load()),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: (v) {
                setState(() {});
                _onSearchChanged(v);
              },
              onSubmitted: _load,
              decoration: InputDecoration(
                hintText: 'Search public-domain movies...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                          _load('');
                        },
                      )
                    : IconButton(icon: const Icon(Icons.arrow_forward), onPressed: () => _load()),
                filled: true,
                fillColor: const Color(0xFF141422),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              itemCount: _collections.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final (key, label) = _collections[idx];
                final active = _collection == key;
                return ChoiceChip(
                  label: Text(label, style: TextStyle(fontSize: 12, color: active ? Colors.black : Colors.white)),
                  selected: active,
                  selectedColor: Colors.white,
                  backgroundColor: const Color(0xFF141422),
                  onSelected: (_) {
                    setState(() => _collection = key);
                    _load();
                  },
                );
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFE50914)))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                              const SizedBox(height: 12),
                              FilledButton(onPressed: () => _load(), child: const Text('Retry')),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        color: const Color(0xFFE50914),
                        onRefresh: _load,
                        child: _items.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 120),
                                  Center(child: Text('No movies found. Try another keyword.', style: TextStyle(color: Colors.white60))),
                                ],
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.all(14),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  childAspectRatio: 0.62,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 10,
                                ),
                                itemCount: _items.length,
                                itemBuilder: (_, idx) {
                                  final item = _items[idx];
                                  return GestureDetector(
                                    onTap: () {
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
                                    },
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Container(
                                            clipBehavior: Clip.antiAlias,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF161624),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Image.network(
                                              item.poster,
                                              fit: BoxFit.cover,
                                              width: double.infinity,
                                              errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.movie, color: Colors.white38)),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                        Text(item.year ?? 'HTTPS', style: const TextStyle(fontSize: 10.5, color: Colors.white60)),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}
