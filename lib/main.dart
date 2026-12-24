import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'models/models.dart';
import 'screens/addons_screen.dart';
import 'screens/cloud_screen.dart';
import 'screens/direct_screen.dart';
import 'screens/home_screen.dart';
import 'services/addon_service.dart';
import 'services/storage_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const WatchAllApp());
}

class WatchAllApp extends StatelessWidget {
  const WatchAllApp({super.key});

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF07070B);
    const card = Color(0xFF12121C);
    const accent = Color(0xFFE50914);

    return MaterialApp(
      title: 'Watch all',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: Color(0xFF8B5CF6),
          surface: card,
        ),
        cardTheme: CardThemeData(
          color: card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bg,
          elevation: 0,
          centerTitle: false,
        ),
        useMaterial3: true,
      ),
      home: const RootShell(),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  final StorageService _storage = StorageService();
  final AddonService _addonService = AddonService();

  int _tabIndex = 0;
  bool _streamingMode = false;
  bool _syncing = false;
  List<InstalledAddon> _addons = [];
  List<CloudRepository> _repositories = [];
  List<MediaItem> _addonItems = [];
  List<WatchProgress> _progressList = [];
  List<String> _watchlistIds = [];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    // Load everything locally in parallel for instant (<50ms) startup!
    final results = await Future.wait([
      _storage.loadStreamingMode(),
      _storage.loadAddons(),
      _storage.loadRepos(),
      _storage.loadProgress(),
      _storage.loadWatchlistIds(),
      _storage.loadCachedAddonItems(),
    ]);
    if (!mounted) return;
    final addons = results[1] as List<InstalledAddon>;
    final repos = results[2] as List<CloudRepository>;
    final cachedItems = results[5] as List<MediaItem>;
    setState(() {
      _streamingMode = results[0] as bool;
      _addons = addons;
      _repositories = repos;
      _progressList = results[3] as List<WatchProgress>;
      _watchlistIds = results[4] as List<String>;
      _addonItems = cachedItems;
    });
    if (addons.isNotEmpty || repos.isNotEmpty) {
      await _syncAllAddons();
    }
  }

  Future<void> _saveProgress(WatchProgress entry) async {
    await _storage.saveProgress(entry);
    final fresh = await _storage.loadProgress();
    if (!mounted) return;
    setState(() => _progressList = fresh);
  }

  Future<void> _toggleWatchlist(String itemId) async {
    final next = _watchlistIds.contains(itemId)
        ? _watchlistIds.where((id) => id != itemId).toList()
        : [itemId, ..._watchlistIds];
    await _storage.saveWatchlistIds(next);
    if (!mounted) return;
    setState(() => _watchlistIds = next);
  }

  Future<void> _syncAllAddons() async {
    if (_syncing) return;
    setState(() => _syncing = true);

    final tasks = <Future<List<MediaItem>>>[];

    for (final addon in _addons.where((a) => a.enabled)) {
      tasks.add(() async {
        try {
          if (addon.isLocal && addon.rawJson != null) {
            final (_, list) = await _addonService.parseManifest(
              jsonDecode(addon.rawJson!),
              sourceUrl: addon.url,
              isLocal: true,
              rawText: addon.rawJson,
            );
            return list;
          } else if (!addon.isLocal) {
            final (_, list) = await _addonService.installFromUrl(addon.url);
            return list;
          }
        } catch (_) {}
        return <MediaItem>[];
      }());
    }

    for (final repo in _repositories.where((r) => r.enabled)) {
      for (final plugin in repo.plugins.where((p) => p.installed && p.isJsonProvider)) {
        tasks.add(() async {
          try {
            return await _addonService.fetchJsonProviderCatalog(plugin);
          } catch (_) {
            return <MediaItem>[];
          }
        }());
      }
    }

    final batches = await Future.wait(tasks);
    final items = batches.expand((b) => b).toList();

    if (items.isNotEmpty || (_addons.isEmpty && _repositories.isEmpty)) {
      await _storage.saveCachedAddonItems(items);
    }

    if (!mounted) return;
    setState(() {
      if (items.isNotEmpty || _addons.isEmpty) {
        _addonItems = items;
      }
      _syncing = false;
    });
  }

  Future<void> _toggleStreamingMode() async {
    final next = !_streamingMode;
    await _storage.saveStreamingMode(next);
    if (!mounted) return;
    setState(() => _streamingMode = next);
  }

  Future<String> _installAddonUrl(String url) async {
    final (addon, items) = await _addonService.installFromUrl(url);
    final filtered = _addons.where((a) => a.url != addon.url).toList()..insert(0, addon);
    final merged = [...items, ..._addonItems.where((i) => i.addonId != addon.id)];
    await Future.wait([
      _storage.saveAddons(filtered),
      _storage.saveCachedAddonItems(merged),
    ]);
    if (mounted) {
      setState(() {
        _addons = filtered;
        _addonItems = merged;
        if (items.isNotEmpty) _tabIndex = 0;
      });
    }
    return items.isNotEmpty
        ? 'Installed "${addon.name}" • ${items.length} title(s) loaded!'
        : 'Installed "${addon.name}" (${addon.capabilities.join(", ")})';
  }

  Future<String> _checkAddon(InstalledAddon addon) => _addonService.checkAddonHealth(addon);

  Future<void> _installRawJson(String rawText) async {
    final decoded = jsonDecode(rawText);
    final url = 'local://${DateTime.now().millisecondsSinceEpoch}';
    final (addon, items) = await _addonService.parseManifest(
      decoded,
      sourceUrl: url,
      isLocal: true,
      rawText: rawText,
    );
    final next = [addon, ..._addons];
    final merged = [...items, ..._addonItems];
    await Future.wait([
      _storage.saveAddons(next),
      _storage.saveCachedAddonItems(merged),
    ]);
    if (!mounted) return;
    setState(() {
      _addons = next;
      _addonItems = merged;
      if (items.isNotEmpty) _tabIndex = 0;
    });
  }

  Future<void> _toggleAddon(String id) async {
    final next = _addons.map((a) => a.id == id ? a.copyWith(enabled: !a.enabled) : a).toList();
    await _storage.saveAddons(next);
    if (!mounted) return;
    setState(() => _addons = next);
    await _syncAllAddons();
  }

  Future<void> _removeAddon(String id) async {
    final target = _addons.firstWhere((a) => a.id == id);
    final next = _addons.where((a) => a.id != id).toList();
    final remaining = _addonItems.where((i) => i.addonId != target.id && !i.sourceLabel.startsWith(target.name)).toList();
    await Future.wait([
      _storage.saveAddons(next),
      _storage.saveCachedAddonItems(remaining),
    ]);
    if (!mounted) return;
    setState(() {
      _addons = next;
      _addonItems = remaining;
    });
  }

  Future<void> _addRepository(String url) async {
    final repo = await _addonService.fetchCloudRepository(url);
    final filtered = _repositories.where((r) => r.url != repo.url).toList()..insert(0, repo);
    await _storage.saveRepos(filtered);
    if (!mounted) return;
    setState(() => _repositories = filtered);
  }

  Future<void> _addRawRepository(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    final sourceUrl = 'local-repo://${DateTime.now().millisecondsSinceEpoch}';
    final repo = await _addonService.parseCloudRepository(decoded, sourceUrl: sourceUrl);
    final next = [repo, ..._repositories];
    await _storage.saveRepos(next);
    if (!mounted) return;
    setState(() => _repositories = next);
  }

  Future<void> _syncRepository(String repoId) async {
    final idx = _repositories.indexWhere((r) => r.id == repoId);
    if (idx == -1) return;
    final current = _repositories[idx];
    if (current.url.startsWith('local-repo://')) return;

    try {
      final fresh = await _addonService.fetchCloudRepository(current.url);
      final installedSet = current.plugins.where((p) => p.installed).map((p) => p.internalName).toSet();
      final mergedPlugins = fresh.plugins
          .map((p) => p.copyWith(installed: installedSet.contains(p.internalName)))
          .toList();
      final updated = fresh.copyWith(plugins: mergedPlugins, enabled: current.enabled, clearError: true);
      final next = [..._repositories];
      next[idx] = updated;
      await _storage.saveRepos(next);
      if (!mounted) return;
      setState(() => _repositories = next);
      await _syncAllAddons();
    } catch (e) {
      final next = [..._repositories];
      next[idx] = current.copyWith(lastError: e.toString());
      await _storage.saveRepos(next);
      if (!mounted) return;
      setState(() => _repositories = next);
    }
  }

  Future<void> _toggleRepository(String repoId) async {
    final next = _repositories.map((r) => r.id == repoId ? r.copyWith(enabled: !r.enabled) : r).toList();
    await _storage.saveRepos(next);
    if (!mounted) return;
    setState(() => _repositories = next);
    await _syncAllAddons();
  }

  Future<void> _removeRepository(String repoId) async {
    final next = _repositories.where((r) => r.id != repoId).toList();
    await _storage.saveRepos(next);
    if (!mounted) return;
    setState(() => _repositories = next);
    await _syncAllAddons();
  }

  Future<void> _toggleRepoPlugin(String repoId, String pluginInternalName) async {
    final next = _repositories.map((r) {
      if (r.id != repoId) return r;
      final updatedPlugins = r.plugins
          .map((p) => p.internalName == pluginInternalName ? p.copyWith(installed: !p.installed) : p)
          .toList();
      return r.copyWith(plugins: updatedPlugins);
    }).toList();
    await _storage.saveRepos(next);
    if (!mounted) return;
    setState(() => _repositories = next);
    await _syncAllAddons();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        addonItems: _addonItems,
        addons: _addons,
        progressList: _progressList,
        watchlistIds: _watchlistIds,
        streamingMode: _streamingMode,
        syncingAddons: _syncing,
        addonService: _addonService,
        onOpenAddons: () => setState(() => _tabIndex = 2),
        onSyncAddons: _syncAllAddons,
        onSaveProgress: _saveProgress,
        onToggleWatchlist: _toggleWatchlist,
      ),
      CloudScreen(
        addonService: _addonService,
        addons: _addons,
        progressList: _progressList,
        watchlistIds: _watchlistIds,
        streamingMode: _streamingMode,
        onSaveProgress: _saveProgress,
        onToggleWatchlist: _toggleWatchlist,
      ),
      AddonsScreen(
        addons: _addons,
        repositories: _repositories,
        streamingMode: _streamingMode,
        syncing: _syncing,
        onToggleStreamingMode: _toggleStreamingMode,
        onInstallUrl: _installAddonUrl,
        onInstallRawJson: _installRawJson,
        onCheckAddon: _checkAddon,
        onSyncAll: _syncAllAddons,
        onToggleAddon: _toggleAddon,
        onRemoveAddon: _removeAddon,
        onAddRepository: _addRepository,
        onAddRawRepository: _addRawRepository,
        onSyncRepository: _syncRepository,
        onToggleRepository: _toggleRepository,
        onRemoveRepository: _removeRepository,
        onToggleRepoPlugin: _toggleRepoPlugin,
      ),
      DirectScreen(storage: _storage),
    ];

    return Scaffold(
      body: IndexedStack(index: _tabIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF0D0D15),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.cloud_outlined), selectedIcon: Icon(Icons.cloud), label: 'Cloud'),
          NavigationDestination(icon: Icon(Icons.extension_outlined), selectedIcon: Icon(Icons.extension), label: 'Addons'),
          NavigationDestination(icon: Icon(Icons.link_outlined), selectedIcon: Icon(Icons.link), label: 'Direct'),
        ],
      ),
    );
  }
}
