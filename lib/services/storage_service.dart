import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class StorageService {
  static const _kAddons = 'watch_all_addons_v1';
  static const _kRepos = 'watch_all_cloud_repos_v1';
  static const _kStreamingMode = 'watch_all_streaming_mode_v1';
  static const _kDirectHistory = 'watch_all_direct_history_v1';
  static const _kProgress = 'watch_all_progress_v1';
  static const _kWatchlist = 'watch_all_watchlist_v1';
  static const _kCachedItems = 'watch_all_cached_items_v1';

  Future<List<MediaItem>> loadCachedAddonItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCachedItems);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCachedAddonItems(List<MediaItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    // Cap cache to keep startup instant & SharedPreferences lightweight
    final trimmed = items.take(250).map((e) => e.toJson()).toList();
    await prefs.setString(_kCachedItems, jsonEncode(trimmed));
  }

  Future<List<CloudRepository>> loadRepos() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRepos);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(CloudRepository.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveRepos(List<CloudRepository> repos) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRepos, jsonEncode(repos.map((r) => r.toJson()).toList()));
  }

  Future<List<InstalledAddon>> loadAddons() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAddons);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(InstalledAddon.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAddons(List<InstalledAddon> addons) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAddons, jsonEncode(addons.map((a) => a.toJson()).toList()));
  }

  Future<bool> loadStreamingMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kStreamingMode) ?? false;
  }

  Future<void> saveStreamingMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kStreamingMode, value);
  }

  Future<List<String>> loadDirectHistory() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_kDirectHistory) ?? [];
  }

  Future<void> addDirectHistory(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final list = (prefs.getStringList(_kDirectHistory) ?? []).where((e) => e != url).toList();
    list.insert(0, url);
    if (list.length > 12) list.removeRange(12, list.length);
    await prefs.setStringList(_kDirectHistory, list);
  }

  Future<List<WatchProgress>> loadProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kProgress);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(WatchProgress.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProgress(WatchProgress entry) async {
    final prefs = await SharedPreferences.getInstance();
    final list = (await loadProgress()).where((e) => e.itemId != entry.itemId).toList();
    if (entry.durationMs > 0 && entry.positionMs > 3000 && entry.fraction < 0.96) {
      list.insert(0, entry);
      if (list.length > 20) list.removeRange(20, list.length);
    }
    await prefs.setString(_kProgress, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  Future<List<String>> loadWatchlistIds() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_kWatchlist) ?? [];
  }

  Future<void> saveWatchlistIds(List<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kWatchlist, ids);
  }
}
