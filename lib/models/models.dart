class StreamSource {
  final String name;
  final String url;
  final String quality;
  final String description;
  final String addonName;
  final bool isHls;
  final Map<String, String> headers;

  const StreamSource({
    required this.name,
    required this.url,
    this.quality = 'HD',
    this.description = '',
    this.addonName = '',
    this.isHls = false,
    this.headers = const {},
  });

  factory StreamSource.fromJson(Map<String, dynamic> json, {String addonName = ''}) {
    final url = (json['url'] ?? '').toString().trim();
    final desc = (json['title'] ?? json['description'] ?? '').toString().replaceAll('\n', ' • ').trim();
    final rawName = json['name']?.toString().trim() ?? '';
    final name = (rawName.isNotEmpty ? rawName : (addonName.isNotEmpty ? addonName : 'HTTPS Stream'))
        .replaceAll('\n', ' ')
        .trim();
    final q = (json['quality'] ?? _detectQuality('$name $desc $url')).toString();

    final parsedHeaders = <String, String>{};
    final bh = json['behaviorHints'];
    if (bh is Map && bh['proxyHeaders'] is Map && bh['proxyHeaders']['request'] is Map) {
      (bh['proxyHeaders']['request'] as Map).forEach((k, v) {
        if (k != null && v != null) parsedHeaders[k.toString()] = v.toString();
      });
    }
    if (json['headers'] is Map) {
      (json['headers'] as Map).forEach((k, v) {
        if (k != null && v != null) parsedHeaders[k.toString()] = v.toString();
      });
    }

    return StreamSource(
      name: name.isEmpty ? 'HTTPS Stream' : name,
      url: url,
      quality: q,
      description: desc,
      addonName: addonName,
      isHls: (json['type'] ?? '').toString().toLowerCase() == 'hls' ||
          RegExp(r'\.m3u8(\?|$)', caseSensitive: false).hasMatch(url),
      headers: parsedHeaders,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'url': url,
        'quality': quality,
        'description': description,
        'addonName': addonName,
        'type': isHls ? 'hls' : 'mp4',
        if (headers.isNotEmpty) 'headers': headers,
      };

  static String _detectQuality(String text) {
    final m = RegExp(r'(2160p|4k|1440p|1080p|720p|480p|360p|240p)', caseSensitive: false).firstMatch(text);
    return m?.group(1)?.toUpperCase() ?? 'HD';
  }
}

class SubtitleSource {
  final String lang;
  final String url;
  final String addonName;

  const SubtitleSource({
    required this.lang,
    required this.url,
    this.addonName = '',
  });
}

class EpisodeItem {
  final int season;
  final int number;
  final String title;
  final String overview;
  final String? stremioId;
  final List<StreamSource> servers;

  const EpisodeItem({
    required this.season,
    required this.number,
    required this.title,
    this.overview = '',
    this.stremioId,
    this.servers = const [],
  });
}

class MediaItem {
  final String id;
  final String title;
  final String type; // 'movie' | 'series'
  final String? year;
  final String rating;
  String quality;
  String synopsis;
  final String poster;
  final String backdrop;
  final List<String> genres;
  final List<String> cast;
  final String sourceLabel;
  final String addonId;
  final String? stremioId;
  final String? archiveId;
  List<StreamSource> servers;
  List<SubtitleSource> subtitles;
  List<EpisodeItem> episodes;

  MediaItem({
    required this.id,
    required this.title,
    this.type = 'movie',
    this.year,
    this.rating = '8.0',
    this.quality = 'HD',
    this.synopsis = '',
    this.poster = '',
    this.backdrop = '',
    this.genres = const [],
    this.cast = const [],
    this.sourceLabel = 'Watch all',
    this.addonId = '',
    this.stremioId,
    this.archiveId,
    List<StreamSource>? servers,
    List<SubtitleSource>? subtitles,
    List<EpisodeItem>? episodes,
  })  : servers = servers ?? [],
        subtitles = subtitles ?? [],
        episodes = episodes ?? [];

  bool get isSeries => type == 'series';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'year': year,
        'rating': rating,
        'quality': quality,
        'synopsis': synopsis,
        'poster': poster,
        'backdrop': backdrop,
        'genres': genres,
        'cast': cast,
        'sourceLabel': sourceLabel,
        'addonId': addonId,
        'stremioId': stremioId,
        'archiveId': archiveId,
        'servers': servers.map((s) => s.toJson()).toList(),
      };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? 'Untitled').toString(),
        type: (json['type'] ?? 'movie').toString(),
        year: json['year']?.toString(),
        rating: (json['rating'] ?? '8.0').toString(),
        quality: (json['quality'] ?? 'HD').toString(),
        synopsis: (json['synopsis'] ?? '').toString(),
        poster: (json['poster'] ?? '').toString(),
        backdrop: (json['backdrop'] ?? '').toString(),
        genres: json['genres'] is List ? (json['genres'] as List).map((e) => e.toString()).toList() : const [],
        cast: json['cast'] is List ? (json['cast'] as List).map((e) => e.toString()).toList() : const [],
        sourceLabel: (json['sourceLabel'] ?? 'Addon').toString(),
        addonId: (json['addonId'] ?? '').toString(),
        stremioId: json['stremioId']?.toString(),
        archiveId: json['archiveId']?.toString(),
        servers: json['servers'] is List
            ? (json['servers'] as List)
                .whereType<Map<String, dynamic>>()
                .map((s) => StreamSource.fromJson(s))
                .where((s) => s.url.isNotEmpty)
                .toList()
            : const [],
      );
}

class AddonCatalogRef {
  final String type;
  final String id;
  final String name;
  final bool supportsSearch;
  final bool searchRequired;

  const AddonCatalogRef({
    required this.type,
    required this.id,
    required this.name,
    this.supportsSearch = false,
    this.searchRequired = false,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'id': id,
        'name': name,
        'supportsSearch': supportsSearch,
        'searchRequired': searchRequired,
      };

  factory AddonCatalogRef.fromJson(Map<String, dynamic> json) => AddonCatalogRef(
        type: (json['type'] ?? 'movie').toString(),
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? json['id'] ?? 'Catalog').toString(),
        supportsSearch: json['supportsSearch'] == true,
        searchRequired: json['searchRequired'] == true,
      );
}

class WatchProgress {
  final String itemId;
  final String title;
  final String poster;
  final String backdrop;
  final String sourceLabel;
  final int positionMs;
  final int durationMs;
  final int updatedAtMs;
  final List<StreamSource> servers;

  const WatchProgress({
    required this.itemId,
    required this.title,
    this.poster = '',
    this.backdrop = '',
    this.sourceLabel = 'Watch all',
    required this.positionMs,
    required this.durationMs,
    required this.updatedAtMs,
    this.servers = const [],
  });

  double get fraction => durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toJson() => {
        'itemId': itemId,
        'title': title,
        'poster': poster,
        'backdrop': backdrop,
        'sourceLabel': sourceLabel,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'updatedAtMs': updatedAtMs,
        'servers': servers.map((s) => s.toJson()).toList(),
      };

  factory WatchProgress.fromJson(Map<String, dynamic> json) => WatchProgress(
        itemId: (json['itemId'] ?? '').toString(),
        title: (json['title'] ?? 'Video').toString(),
        poster: (json['poster'] ?? '').toString(),
        backdrop: (json['backdrop'] ?? '').toString(),
        sourceLabel: (json['sourceLabel'] ?? 'Watch all').toString(),
        positionMs: int.tryParse('${json['positionMs'] ?? 0}') ?? 0,
        durationMs: int.tryParse('${json['durationMs'] ?? 0}') ?? 0,
        updatedAtMs: int.tryParse('${json['updatedAtMs'] ?? 0}') ?? 0,
        servers: json['servers'] is List
            ? (json['servers'] as List)
                .whereType<Map<String, dynamic>>()
                .map((s) => StreamSource.fromJson(s))
                .where((s) => s.url.isNotEmpty)
                .toList()
            : const [],
      );
}

class InstalledAddon {
  final String id;
  final String name;
  final String url; // manifest URL or local://...
  final String kind; // 'STREMIO' | 'MANIFEST' | 'REPO' | 'CS3'
  final String description;
  final List<String> capabilities;
  final List<AddonCatalogRef> catalogs;
  final bool enabled;
  final bool isLocal;
  final String? rawJson;

  const InstalledAddon({
    required this.id,
    required this.name,
    required this.url,
    required this.kind,
    this.description = '',
    this.capabilities = const [],
    this.catalogs = const [],
    this.enabled = true,
    this.isLocal = false,
    this.rawJson,
  });

  bool get hasCatalog => capabilities.contains('catalog');
  bool get hasMeta => capabilities.contains('meta');
  bool get hasStream => capabilities.contains('stream');
  bool get hasSubtitles => capabilities.contains('subtitles');

  String get baseUrl =>
      url.startsWith('http') ? url.replaceFirst(RegExp(r'/manifest\.json(\?.*)?$', caseSensitive: false), '').replaceAll(RegExp(r'/+$'), '') : '';

  InstalledAddon copyWith({bool? enabled, List<AddonCatalogRef>? catalogs}) => InstalledAddon(
        id: id,
        name: name,
        url: url,
        kind: kind,
        description: description,
        capabilities: capabilities,
        catalogs: catalogs ?? this.catalogs,
        enabled: enabled ?? this.enabled,
        isLocal: isLocal,
        rawJson: rawJson,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'kind': kind,
        'description': description,
        'capabilities': capabilities,
        'catalogs': catalogs.map((c) => c.toJson()).toList(),
        'enabled': enabled,
        'isLocal': isLocal,
        'rawJson': rawJson,
      };

  factory InstalledAddon.fromJson(Map<String, dynamic> json) => InstalledAddon(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? 'Addon').toString(),
        url: (json['url'] ?? '').toString(),
        kind: (json['kind'] ?? 'MANIFEST').toString(),
        description: (json['description'] ?? '').toString(),
        capabilities: (json['capabilities'] is List)
            ? (json['capabilities'] as List).map((e) => e.toString()).toList()
            : const [],
        catalogs: (json['catalogs'] is List)
            ? (json['catalogs'] as List)
                .whereType<Map<String, dynamic>>()
                .map(AddonCatalogRef.fromJson)
                .toList()
            : const [],
        enabled: json['enabled'] != false,
        isLocal: json['isLocal'] == true,
        rawJson: json['rawJson']?.toString(),
      );
}

class RepoPlugin {
  final String internalName;
  final String name;
  final String description;
  final String url; // .cs3 download URL or JSON catalogUrl
  final String iconUrl;
  final int version;
  final String language;
  final List<String> tvTypes;
  final int status; // 0: Down, 1: Ok, 2: Slow, 3: Beta
  final List<String> authors;
  final bool isJsonProvider;
  final bool installed;

  const RepoPlugin({
    required this.internalName,
    required this.name,
    this.description = '',
    this.url = '',
    this.iconUrl = '',
    this.version = 1,
    this.language = 'en',
    this.tvTypes = const [],
    this.status = 1,
    this.authors = const [],
    this.isJsonProvider = false,
    this.installed = false,
  });

  String get statusLabel => switch (status) {
        1 => 'OK',
        2 => 'SLOW',
        3 => 'BETA',
        _ => 'DOWN',
      };

  RepoPlugin copyWith({bool? installed}) => RepoPlugin(
        internalName: internalName,
        name: name,
        description: description,
        url: url,
        iconUrl: iconUrl,
        version: version,
        language: language,
        tvTypes: tvTypes,
        status: status,
        authors: authors,
        isJsonProvider: isJsonProvider,
        installed: installed ?? this.installed,
      );

  Map<String, dynamic> toJson() => {
        'internalName': internalName,
        'name': name,
        'description': description,
        'url': url,
        'iconUrl': iconUrl,
        'version': version,
        'language': language,
        'tvTypes': tvTypes,
        'status': status,
        'authors': authors,
        'isJsonProvider': isJsonProvider,
        'installed': installed,
      };

  factory RepoPlugin.fromJson(Map<String, dynamic> json) => RepoPlugin(
        internalName: (json['internalName'] ?? json['id'] ?? json['name'] ?? '').toString(),
        name: (json['name'] ?? json['internalName'] ?? 'Plugin').toString(),
        description: (json['description'] ?? '').toString(),
        url: (json['url'] ?? json['catalogUrl'] ?? '').toString(),
        iconUrl: (json['iconUrl'] ?? '').toString(),
        version: int.tryParse('${json['version'] ?? 1}') ?? 1,
        language: (json['language'] ?? 'en').toString(),
        tvTypes: json['tvTypes'] is List
            ? (json['tvTypes'] as List).map((e) => e.toString()).toList()
            : const [],
        status: int.tryParse('${json['status'] ?? 1}') ?? 1,
        authors: json['authors'] is List
            ? (json['authors'] as List).map((e) => e.toString()).toList()
            : const [],
        isJsonProvider: json['isJsonProvider'] == true ||
            (json['catalogUrl'] != null && json['catalogUrl'].toString().startsWith('http')),
        installed: json['installed'] == true,
      );
}

class CloudRepository {
  final String id;
  final String name;
  final String url;
  final String description;
  final int manifestVersion;
  final String kind; // 'CS3 REPO' | 'JSON REPO'
  final List<String> pluginLists;
  final List<RepoPlugin> plugins;
  final bool enabled;
  final String? lastSyncedAt;
  final String? lastError;

  const CloudRepository({
    required this.id,
    required this.name,
    required this.url,
    this.description = '',
    this.manifestVersion = 1,
    this.kind = 'CS3 REPO',
    this.pluginLists = const [],
    this.plugins = const [],
    this.enabled = true,
    this.lastSyncedAt,
    this.lastError,
  });

  int get installedCount => plugins.where((p) => p.installed).length;

  CloudRepository copyWith({
    String? name,
    String? description,
    List<RepoPlugin>? plugins,
    bool? enabled,
    String? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) =>
      CloudRepository(
        id: id,
        name: name ?? this.name,
        url: url,
        description: description ?? this.description,
        manifestVersion: manifestVersion,
        kind: kind,
        pluginLists: pluginLists,
        plugins: plugins ?? this.plugins,
        enabled: enabled ?? this.enabled,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'description': description,
        'manifestVersion': manifestVersion,
        'kind': kind,
        'pluginLists': pluginLists,
        'plugins': plugins.map((p) => p.toJson()).toList(),
        'enabled': enabled,
        'lastSyncedAt': lastSyncedAt,
        'lastError': lastError,
      };

  factory CloudRepository.fromJson(Map<String, dynamic> json) => CloudRepository(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? 'Repository').toString(),
        url: (json['url'] ?? '').toString(),
        description: (json['description'] ?? '').toString(),
        manifestVersion: int.tryParse('${json['manifestVersion'] ?? 1}') ?? 1,
        kind: (json['kind'] ?? 'CS3 REPO').toString(),
        pluginLists: json['pluginLists'] is List
            ? (json['pluginLists'] as List).map((e) => e.toString()).toList()
            : const [],
        plugins: json['plugins'] is List
            ? (json['plugins'] as List)
                .whereType<Map<String, dynamic>>()
                .map(RepoPlugin.fromJson)
                .toList()
            : const [],
        enabled: json['enabled'] != false,
        lastSyncedAt: json['lastSyncedAt']?.toString(),
        lastError: json['lastError']?.toString(),
      );
}
