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
  List<MediaItem> _addonItems = [];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final mode = await _storage.loadStreamingMode();
    final addons = await _storage.loadAddons();
    if (!mounted) return;
    setState(() {
      _streamingMode = mode;
      _addons = addons;
    });
    if (addons.isNotEmpty) {
      await _syncAllAddons();
    }
  }

  Future<void> _syncAllAddons() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final items = <MediaItem>[];
    for (final addon in _addons.where((a) => a.enabled)) {
      try {
        if (addon.isLocal && addon.rawJson != null) {
          final (_, list) = await _addonService.parseManifest(
            jsonDecode(addon.rawJson!),
            sourceUrl: addon.url,
            isLocal: true,
            rawText: addon.rawJson,
          );
          items.addAll(list);
        } else if (!addon.isLocal) {
          final (_, list) = await _addonService.installFromUrl(addon.url);
          items.addAll(list);
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _addonItems = items;
      _syncing = false;
    });
  }

  Future<void> _toggleStreamingMode() async {
    final next = !_streamingMode;
    await _storage.saveStreamingMode(next);
    if (!mounted) return;
    setState(() => _streamingMode = next);
  }

  Future<void> _installAddonUrl(String url) async {
    final (addon, items) = await _addonService.installFromUrl(url);
    final filtered = _addons.where((a) => a.url != addon.url).toList()..insert(0, addon);
    await _storage.saveAddons(filtered);
    if (!mounted) return;
    setState(() {
      _addons = filtered;
      _addonItems = [...items, ..._addonItems.where((i) => i.sourceLabel != addon.name)];
    });
  }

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
    await _storage.saveAddons(next);
    if (!mounted) return;
    setState(() {
      _addons = next;
      _addonItems = [...items, ..._addonItems];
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
    await _storage.saveAddons(next);
    if (!mounted) return;
    setState(() {
      _addons = next;
      _addonItems = _addonItems.where((i) => i.sourceLabel != target.name).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        demoItems: AddonService.builtInDemos,
        addonItems: _addonItems,
        addons: _addons,
        streamingMode: _streamingMode,
        addonService: _addonService,
        onOpenAddons: () => setState(() => _tabIndex = 2),
      ),
      CloudScreen(
        addonService: _addonService,
        addons: _addons,
        streamingMode: _streamingMode,
      ),
      AddonsScreen(
        addons: _addons,
        streamingMode: _streamingMode,
        syncing: _syncing,
        onToggleStreamingMode: _toggleStreamingMode,
        onInstallUrl: _installAddonUrl,
        onInstallRawJson: _installRawJson,
        onSyncAll: _syncAllAddons,
        onToggleAddon: _toggleAddon,
        onRemoveAddon: _removeAddon,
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
