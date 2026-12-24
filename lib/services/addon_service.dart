import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class AddonService {
  static const Map<String, String> _headers = {
    'User-Agent': 'WatchAll/2.0 (Android; Flutter)',
    'Accept': 'application/json',
  };

  Future<http.Response> _get(String url, {Duration timeout = const Duration(seconds: 12)}) {
    return http.get(Uri.parse(url), headers: _headers).timeout(timeout);
  }

  static final List<MediaItem> builtInDemos = [
    MediaItem(
      id: 'demo-tears-of-steel',
      title: 'Tears of Steel',
      year: '2012',
      rating: '8.4',
      quality: '1080p',
      genres: ['Sci-Fi', 'Action'],
      cast: ['Derek de Lint', 'Sergio Hasselbaink'],
      synopsis:
          'In a futuristic Amsterdam, a rogue scientist and a squad of soldiers revisit a fateful bridge to change the course of a devastating robot uprising.',
      sourceLabel: 'Open Cinema',
      servers: [
        StreamSource(
          name: 'Cloud MP4 (1080p)',
          url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
          quality: '1080p',
          addonName: 'Open Cinema',
        ),
        StreamSource(
          name: 'Backup Adaptive HLS',
          url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
          quality: 'Auto',
          isHls: true,
          addonName: 'Mux HLS',
        ),
      ],
    ),
    MediaItem(
      id: 'demo-sintel',
      title: 'Sintel',
      year: '2010',
      rating: '8.9',
      quality: '1080p',
      genres: ['Fantasy', 'Adventure', 'Animation'],
      cast: ['Halina Reijn', 'Thom Hoffman'],
      synopsis:
          'A lone warrior treks across frozen peaks and desert ruins searching for her missing baby dragon, Scales.',
      sourceLabel: 'Open Cinema',
      servers: [
        StreamSource(
          name: 'Cloud MP4 (1080p)',
          url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
          quality: '1080p',
          addonName: 'Open Cinema',
        ),
      ],
    ),
    MediaItem(
      id: 'demo-bbb',
      title: 'Big Buck Bunny (HLS)',
      year: '2008',
      rating: '8.1',
      quality: 'Auto HLS',
      genres: ['Animation', 'Comedy'],
      synopsis: 'Adaptive multi-quality HLS stream powered directly by native libmpv.',
      sourceLabel: 'Mux HLS',
      servers: [
        StreamSource(
          name: 'Adaptive HLS (.m3u8)',
          url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
          quality: 'Auto',
          isHls: true,
          addonName: 'Mux HLS',
        ),
        StreamSource(
          name: 'Direct MP4 (1080p)',
          url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
          quality: '1080p',
          addonName: 'Open Cinema',
        ),
      ],
    ),
    MediaItem(
      id: 'demo-elephants-dream',
      title: 'Elephants Dream',
      year: '2006',
      rating: '7.8',
      quality: '720p',
      genres: ['Sci-Fi', 'Animation', 'Drama'],
      synopsis:
          'Inside a colossal mechanical world, two travelers clash over whether the labyrinth around them is salvation or illusion.',
      sourceLabel: 'Open Cinema',
      servers: [
        StreamSource(
          name: 'Cloud MP4 (720p)',
          url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
          quality: '720p',
          addonName: 'Open Cinema',
        ),
      ],
    ),
  ];

  static String normalizeAddonUrl(String raw) {
    var url = raw.trim();
    if (url.toLowerCase().startsWith('stremio://')) {
      url = 'https://${url.substring('stremio://'.length)}';
    }
    return url;
  }

  static String normalizeRepoUrl(String raw) {
    var url = raw.trim();
    final ghBlob = RegExp(r'^https?://github\.com/([^/]+)/([^/]+)/blob/([^/]+)/(.+)$', caseSensitive: false).firstMatch(url);
    if (ghBlob != null) {
      url = 'https://raw.githubusercontent.com/${ghBlob.group(1)}/${ghBlob.group(2)}/${ghBlob.group(3)}/${ghBlob.group(4)}';
    }
    return url;
  }

  /// Fetch Trending / Popular Anime metadata from official AniList GraphQL API (legal, public).
  Future<List<MediaItem>> fetchAniListTrending({String query = '', int perPage = 16}) async {
    final q = query.trim();
    final gql = q.isEmpty
        ? '''
query {
  Page(page: 1, perPage: $perPage) {
    media(type: ANIME, sort: TRENDING_DESC) {
      id
      title { english romaji }
      seasonYear
      averageScore
      description(asHtml: false)
      genres
      coverImage { large extraLarge }
      bannerImage
      episodes
    }
  }
}'''
        : '''
query (\$search: String) {
  Page(page: 1, perPage: $perPage) {
    media(type: ANIME, search: \$search, sort: POPULARITY_DESC) {
      id
      title { english romaji }
      seasonYear
      averageScore
      description(asHtml: false)
      genres
      coverImage { large extraLarge }
      bannerImage
      episodes
    }
  }
}''';

    final res = await http
        .post(
          Uri.parse('https://graphql.anilist.co'),
          headers: {'Content-Type': 'application/json', 'Accept': 'application/json', 'User-Agent': 'WatchAll/2.0'},
          body: jsonEncode({'query': gql, if (q.isNotEmpty) 'variables': {'search': q}}),
        )
        .timeout(const Duration(seconds: 12));

    if (res.statusCode != 200) throw Exception('AniList HTTP ${res.statusCode}');
    final data = jsonDecode(res.body);
    final list = (data is Map && data['data'] is Map && data['data']['Page'] is Map && data['data']['Page']['media'] is List)
        ? data['data']['Page']['media'] as List
        : const [];

    return list.whereType<Map<String, dynamic>>().map((m) {
      final tMap = m['title'] is Map ? m['title'] as Map : const {};
      final title = ((tMap['english'] ?? '').toString().trim().isNotEmpty
              ? tMap['english']
              : (tMap['romaji'] ?? 'Anime'))
          .toString();
      final score = int.tryParse('${m['averageScore'] ?? 0}') ?? 0;
      final desc = (m['description'] ?? '')
          .toString()
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final cover = m['coverImage'] is Map ? m['coverImage'] as Map : const {};
      final poster = (cover['extraLarge'] ?? cover['large'] ?? '').toString();
      final backdrop = (m['bannerImage'] ?? poster).toString();
      final genres = m['genres'] is List
          ? (m['genres'] as List).map((e) => e.toString()).toList()
          : const ['Anime'];

      return MediaItem(
        id: 'anilist-${m['id']}',
        type: 'series',
        title: title,
        year: m['seasonYear']?.toString(),
        rating: score > 0 ? (score / 10).toStringAsFixed(1) : '8.0',
        quality: m['episodes'] != null ? '${m['episodes']} EPS' : 'ANIME',
        genres: ['Anime', ...genres.where((g) => g != 'Anime')],
        synopsis: desc.length > 320 ? '${desc.substring(0, 320)}...' : desc,
        poster: poster,
        backdrop: backdrop,
        sourceLabel: 'AniList',
      );
    }).toList();
  }

  /// Fetch & parse a CloudStream 3 `repo.json` (with `pluginLists`) or a JSON provider repo (`providers`).
  Future<CloudRepository> fetchCloudRepository(String rawUrl) async {
    final url = normalizeRepoUrl(rawUrl);
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      throw Exception('Enter a valid https:// repo.json URL');
    }
    final res = await _get(url, timeout: const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body);
    return parseCloudRepository(decoded, sourceUrl: url);
  }

  Future<CloudRepository> parseCloudRepository(dynamic decoded, {required String sourceUrl}) async {
    final now = DateTime.now().toIso8601String();

    if (decoded is List) {
      final plugins = decoded
          .whereType<Map<String, dynamic>>()
          .map(RepoPlugin.fromJson)
          .where((p) => p.name.isNotEmpty)
          .toList();
      if (plugins.isEmpty) throw Exception('Empty plugins.json list');
      return CloudRepository(
        id: 'repo-${sourceUrl.hashCode}',
        name: Uri.tryParse(sourceUrl)?.host ?? 'CloudStream Plugins',
        url: sourceUrl,
        description: 'Imported from plugins.json',
        kind: 'CS3 REPO',
        pluginLists: [sourceUrl],
        plugins: plugins,
        lastSyncedAt: now,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid repository JSON');
    }

    final name = (decoded['name'] ?? Uri.tryParse(sourceUrl)?.host ?? 'Cloud Repository').toString().trim();
    final desc = (decoded['description'] ?? '').toString().trim();
    final manifestVersion = int.tryParse('${decoded['manifestVersion'] ?? decoded['MANIFEST_VERSION'] ?? 1}') ?? 1;

    if (decoded['pluginLists'] is List) {
      final lists = (decoded['pluginLists'] as List)
          .map((e) => normalizeRepoUrl(e.toString()))
          .where((e) => e.startsWith('http://') || e.startsWith('https://'))
          .toList();

      final discovered = <RepoPlugin>[];
      String? fetchErr;
      for (final listUrl in lists) {
        try {
          final lRes = await _get(listUrl, timeout: const Duration(seconds: 15));
          if (lRes.statusCode >= 200 && lRes.statusCode < 300) {
            final lJson = jsonDecode(lRes.body);
            if (lJson is List) {
              for (final raw in lJson.whereType<Map<String, dynamic>>()) {
                discovered.add(RepoPlugin.fromJson(raw));
              }
            }
          } else {
            fetchErr = 'plugins.json HTTP ${lRes.statusCode}';
          }
        } catch (e) {
          fetchErr = 'Could not load plugin list: $e';
        }
      }

      return CloudRepository(
        id: 'repo-${sourceUrl.hashCode}',
        name: name,
        url: sourceUrl,
        description: desc,
        manifestVersion: manifestVersion,
        kind: 'CS3 REPO',
        pluginLists: lists,
        plugins: discovered,
        lastSyncedAt: now,
        lastError: discovered.isEmpty ? fetchErr : null,
      );
    }

    if (decoded['providers'] is List) {
      final plugins = (decoded['providers'] as List)
          .whereType<Map<String, dynamic>>()
          .map((p) => RepoPlugin(
                internalName: (p['id'] ?? p['name'] ?? '').toString(),
                name: (p['name'] ?? p['id'] ?? 'Provider').toString(),
                description: (p['description'] ?? p['type'] ?? 'JSON VOD Provider').toString(),
                url: (p['catalogUrl'] ?? p['url'] ?? '').toString(),
                iconUrl: (p['iconUrl'] ?? '').toString(),
                version: int.tryParse('${p['version'] ?? 1}') ?? 1,
                language: (p['language'] ?? 'Multi').toString(),
                tvTypes: p['tvTypes'] is List
                    ? (p['tvTypes'] as List).map((e) => e.toString()).toList()
                    : const ['Movie', 'TvSeries'],
                status: 1,
                isJsonProvider: true,
              ))
          .toList();

      return CloudRepository(
        id: 'repo-${sourceUrl.hashCode}',
        name: name,
        url: sourceUrl,
        description: desc,
        manifestVersion: manifestVersion,
        kind: 'JSON REPO',
        plugins: plugins,
        lastSyncedAt: now,
      );
    }

    throw Exception('repo.json me "pluginLists" ya "providers" nahi mila');
  }

  Future<List<MediaItem>> fetchJsonProviderCatalog(RepoPlugin plugin) async {
    if (!plugin.url.startsWith('http://') && !plugin.url.startsWith('https://')) return [];
    final res = await _get(plugin.url, timeout: const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final data = jsonDecode(res.body);
    final list = data is List
        ? data
        : (data is Map ? (data['items'] ?? data['movies'] ?? data['catalog'] ?? const []) : const []);
    if (list is! List) return [];
    return list
        .whereType<Map<String, dynamic>>()
        .map((e) => _normalizeDirectItem(e, plugin.name))
        .whereType<MediaItem>()
        .toList();
  }

  /// Install a Stremio addon manifest.json, CloudStream repo.json, or direct JSON catalog URL.
  Future<(InstalledAddon, List<MediaItem>)> installFromUrl(String rawUrl) async {
    final url = normalizeAddonUrl(rawUrl);
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      throw Exception('Enter a valid https:// or stremio:// URL');
    }
    final res = await _get(url, timeout: const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body);
    return parseManifest(decoded, sourceUrl: url, isLocal: false, rawText: res.body);
  }

  Future<(InstalledAddon, List<MediaItem>)> parseManifest(
    dynamic decoded, {
    required String sourceUrl,
    required bool isLocal,
    String? rawText,
  }) async {
    if (decoded is List) {
      final isCs3List = decoded.any((e) => e is Map && (e['internalName'] != null || (e['url']?.toString().endsWith('.cs3') ?? false)));
      if (isCs3List) {
        return (
          InstalledAddon(
            id: 'cs3-${sourceUrl.hashCode}',
            name: 'CloudStream Plugins (${decoded.length})',
            url: sourceUrl,
            kind: 'CS3',
            description: 'Plugin list imported from plugins.json',
            capabilities: const ['plugins'],
            isLocal: isLocal,
            rawJson: isLocal ? rawText : null,
          ),
          <MediaItem>[],
        );
      }
      final items = decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => _normalizeDirectItem(e, 'Manifest'))
          .whereType<MediaItem>()
          .toList();
      return (
        InstalledAddon(
          id: 'man-${sourceUrl.hashCode}',
          name: 'Custom Manifest (${items.length})',
          url: sourceUrl,
          kind: 'MANIFEST',
          capabilities: const ['catalog', 'stream'],
          isLocal: isLocal,
          rawJson: isLocal ? rawText : null,
        ),
        items,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid JSON format');
    }

    final name = (decoded['name'] ?? 'Custom Addon').toString().trim();
    final desc = (decoded['description'] ?? '').toString().trim();

    final isStremio = decoded['id'] is String &&
        decoded['name'] is String &&
        (decoded['resources'] is List || decoded['catalogs'] is List) &&
        decoded['providers'] == null &&
        decoded['pluginLists'] == null &&
        decoded['items'] == null;

    if (isStremio) {
      final resources = (decoded['resources'] as List? ?? [])
          .map((r) => r is String ? r : (r is Map ? r['name']?.toString() ?? '' : ''))
          .where((e) => e.isNotEmpty)
          .toSet();
      final catalogRefs = <AddonCatalogRef>[];
      if (decoded['catalogs'] is List) {
        for (final c in (decoded['catalogs'] as List).whereType<Map<String, dynamic>>()) {
          final cid = (c['id'] ?? '').toString();
          if (cid.isEmpty) continue;
          final ctype = (c['type'] ?? 'movie').toString();
          final cname = (c['name'] ?? '$cid ($ctype)').toString();
          catalogRefs.add(AddonCatalogRef(type: ctype, id: cid, name: cname));
        }
        if (catalogRefs.isNotEmpty) resources.add('catalog');
      }

      final addon = InstalledAddon(
        id: 'stremio-${decoded['id']}',
        name: name,
        url: sourceUrl,
        kind: 'STREMIO',
        description: desc,
        capabilities: resources.toList(),
        catalogs: catalogRefs,
        isLocal: isLocal,
        rawJson: isLocal ? rawText : null,
      );

      final items = await fetchStremioCatalog(addon);
      return (addon, items);
    }

    if (decoded['pluginLists'] is List) {
      return (
        InstalledAddon(
          id: 'repo-${sourceUrl.hashCode}',
          name: name,
          url: sourceUrl,
          kind: 'CS3',
          description: desc.isEmpty ? 'CloudStream repo.json' : desc,
          capabilities: const ['plugins'],
          isLocal: isLocal,
          rawJson: isLocal ? rawText : null,
        ),
        <MediaItem>[],
      );
    }

    final rawList = decoded['items'] ?? decoded['movies'] ?? decoded['catalog'] ?? decoded['videos'];
    if (rawList is List) {
      final items = rawList
          .whereType<Map<String, dynamic>>()
          .map((e) => _normalizeDirectItem(e, name))
          .whereType<MediaItem>()
          .toList();
      return (
        InstalledAddon(
          id: 'man-${sourceUrl.hashCode}',
          name: name,
          url: sourceUrl,
          kind: 'MANIFEST',
          description: desc,
          capabilities: const ['catalog', 'stream'],
          isLocal: isLocal,
          rawJson: isLocal ? rawText : null,
        ),
        items,
      );
    }

    throw Exception('JSON me "items", "movies", "resources", ya "pluginLists" nahi mila');
  }

  MediaItem? _normalizeDirectItem(Map<String, dynamic> raw, String label) {
    final title = (raw['title'] ?? raw['name'] ?? '').toString().trim();
    if (title.isEmpty) return null;
    final servers = <StreamSource>[];
    if (raw['servers'] is List) {
      for (final s in (raw['servers'] as List).whereType<Map<String, dynamic>>()) {
        final src = StreamSource.fromJson(s, addonName: label);
        if (src.url.isNotEmpty) servers.add(src);
      }
    }
    final directUrl = (raw['url'] ?? raw['streamUrl'] ?? raw['videoUrl'] ?? '').toString().trim();
    if (servers.isEmpty && directUrl.startsWith('http')) {
      servers.add(StreamSource(
        name: '$label Stream',
        url: directUrl,
        quality: (raw['quality'] ?? 'HD').toString(),
        addonName: label,
        isHls: RegExp(r'\.m3u8(\?|$)', caseSensitive: false).hasMatch(directUrl),
      ));
    }
    return MediaItem(
      id: (raw['id'] ?? '$label-$title').toString(),
      title: title,
      type: (raw['type'] ?? 'movie').toString(),
      year: raw['year']?.toString(),
      rating: (raw['rating'] ?? '8.0').toString(),
      quality: (raw['quality'] ?? (servers.isNotEmpty ? servers.first.quality : 'HD')).toString(),
      synopsis: (raw['synopsis'] ?? raw['description'] ?? '').toString(),
      poster: (raw['poster'] ?? raw['posterUrl'] ?? '').toString(),
      backdrop: (raw['backdrop'] ?? raw['poster'] ?? '').toString(),
      genres: raw['genres'] is List ? (raw['genres'] as List).map((e) => e.toString()).toList() : const [],
      sourceLabel: label,
      servers: servers,
    );
  }

  Future<List<MediaItem>> fetchStremioCatalog(InstalledAddon addon) async {
    if (addon.baseUrl.isEmpty || addon.catalogs.isEmpty) return [];
    final out = <MediaItem>[];
    for (final cat in addon.catalogs.take(3)) {
      try {
        final url = '${addon.baseUrl}/catalog/${Uri.encodeComponent(cat.type)}/${Uri.encodeComponent(cat.id)}.json';
        final res = await _get(url, timeout: const Duration(seconds: 12));
        if (res.statusCode != 200) continue;
        final data = jsonDecode(res.body);
        final metas = (data is Map && data['metas'] is List) ? (data['metas'] as List).take(20) : const [];
        for (final m in metas.whereType<Map<String, dynamic>>()) {
          final mid = (m['id'] ?? '').toString();
          final mname = (m['name'] ?? '').toString();
          if (mid.isEmpty || mname.isEmpty) continue;
          final rawType = (m['type'] ?? cat.type).toString();
          out.add(MediaItem(
            id: '${addon.id}-$mid',
            stremioId: mid,
            title: mname,
            type: rawType == 'series' ? 'series' : 'movie',
            year: (m['releaseInfo'] ?? m['year'])?.toString(),
            rating: (m['imdbRating'] ?? '8.0').toString(),
            quality: rawType == 'series' ? 'SERIES' : 'MOVIE',
            synopsis: (m['description'] ?? '').toString(),
            poster: (m['poster'] ?? '').toString(),
            backdrop: (m['background'] ?? m['poster'] ?? '').toString(),
            genres: m['genres'] is List ? (m['genres'] as List).map((e) => e.toString()).toList() : [cat.name],
            sourceLabel: '${addon.name} • ${cat.name}',
          ));
        }
      } catch (_) {}
    }
    return out;
  }

  /// Live search across ALL enabled Stremio catalog addons (`/catalog/{type}/{id}/search={query}.json`).
  Future<List<MediaItem>> searchStremioAddons(String query, List<InstalledAddon> addons) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final out = <MediaItem>[];
    final seen = <String>{};

    final active = addons.where((a) => a.enabled && a.hasCatalog && a.baseUrl.isNotEmpty);
    await Future.wait(active.expand((addon) {
      return addon.catalogs.take(2).map((cat) async {
        try {
          final url =
              '${addon.baseUrl}/catalog/${Uri.encodeComponent(cat.type)}/${Uri.encodeComponent(cat.id)}/search=${Uri.encodeComponent(q)}.json';
          final res = await _get(url, timeout: const Duration(seconds: 10));
          if (res.statusCode != 200) return;
          final data = jsonDecode(res.body);
          final metas = (data is Map && data['metas'] is List) ? (data['metas'] as List).take(16) : const [];
          for (final m in metas.whereType<Map<String, dynamic>>()) {
            final mid = (m['id'] ?? '').toString();
            final mname = (m['name'] ?? '').toString();
            if (mid.isEmpty || mname.isEmpty) continue;
            final key = '${addon.id}-$mid';
            if (!seen.add(key)) continue;
            final rawType = (m['type'] ?? cat.type).toString();
            out.add(MediaItem(
              id: key,
              stremioId: mid,
              title: mname,
              type: rawType == 'series' ? 'series' : 'movie',
              year: (m['releaseInfo'] ?? m['year'])?.toString(),
              rating: (m['imdbRating'] ?? '8.0').toString(),
              quality: 'ADDON',
              synopsis: (m['description'] ?? '').toString(),
              poster: (m['poster'] ?? '').toString(),
              backdrop: (m['background'] ?? m['poster'] ?? '').toString(),
              genres: m['genres'] is List ? (m['genres'] as List).map((e) => e.toString()).toList() : const [],
              sourceLabel: addon.name,
            ));
          }
        } catch (_) {}
      });
    }));

    return out;
  }

  Future<void> hydrateStremioMeta(MediaItem item, List<InstalledAddon> addons) async {
    final sid = item.stremioId;
    if (sid == null || sid.isEmpty) return;
    final metaAddons = addons.where((a) => a.enabled && a.hasMeta && a.baseUrl.isNotEmpty);
    for (final addon in metaAddons) {
      try {
        final url = '${addon.baseUrl}/meta/${Uri.encodeComponent(item.type)}/${Uri.encodeComponent(sid)}.json';
        final res = await _get(url, timeout: const Duration(seconds: 10));
        if (res.statusCode != 200) continue;
        final data = jsonDecode(res.body);
        final meta = data is Map ? data['meta'] : null;
        if (meta is! Map<String, dynamic>) continue;
        if ((meta['description'] ?? '').toString().isNotEmpty) {
          item.synopsis = meta['description'].toString();
        }
        if (meta['videos'] is List && item.isSeries) {
          final eps = <EpisodeItem>[];
          for (final v in (meta['videos'] as List).whereType<Map<String, dynamic>>()) {
            eps.add(EpisodeItem(
              season: int.tryParse('${v['season'] ?? 1}') ?? 1,
              number: int.tryParse('${v['episode'] ?? eps.length + 1}') ?? eps.length + 1,
              title: (v['title'] ?? v['name'] ?? 'Episode').toString(),
              overview: (v['overview'] ?? v['description'] ?? '').toString(),
              stremioId: v['id']?.toString(),
            ));
          }
          item.episodes = eps;
        }
        break;
      } catch (_) {}
    }
  }

  Future<(List<StreamSource>, List<SubtitleSource>)> fetchAddonStreamsAndSubs(
    String type,
    String stremioId,
    List<InstalledAddon> addons,
  ) async {
    final streams = <StreamSource>[];
    final subs = <SubtitleSource>[];

    final streamAddons = addons.where((a) => a.enabled && a.hasStream && a.baseUrl.isNotEmpty);
    final subAddons = addons.where((a) => a.enabled && a.hasSubtitles && a.baseUrl.isNotEmpty);

    await Future.wait([
      ...streamAddons.map((addon) async {
        try {
          final url = '${addon.baseUrl}/stream/${Uri.encodeComponent(type)}/${Uri.encodeComponent(stremioId)}.json';
          final res = await _get(url, timeout: const Duration(seconds: 12));
          if (res.statusCode != 200) return;
          final data = jsonDecode(res.body);
          final list = (data is Map && data['streams'] is List) ? data['streams'] as List : const [];
          for (final raw in list.whereType<Map<String, dynamic>>()) {
            final src = StreamSource.fromJson(raw, addonName: addon.name);
            if (src.url.startsWith('http://') || src.url.startsWith('https://')) {
              streams.add(src);
            }
          }
        } catch (_) {}
      }),
      ...subAddons.map((addon) async {
        try {
          final url = '${addon.baseUrl}/subtitles/${Uri.encodeComponent(type)}/${Uri.encodeComponent(stremioId)}.json';
          final res = await _get(url, timeout: const Duration(seconds: 10));
          if (res.statusCode != 200) return;
          final data = jsonDecode(res.body);
          final list = (data is Map && data['subtitles'] is List) ? data['subtitles'] as List : const [];
          for (final raw in list.whereType<Map<String, dynamic>>()) {
            final subUrl = (raw['url'] ?? '').toString().trim();
            if (subUrl.startsWith('http')) {
              subs.add(SubtitleSource(
                lang: (raw['lang'] ?? 'SUB').toString().toUpperCase(),
                url: subUrl,
                addonName: addon.name,
              ));
            }
          }
        } catch (_) {}
      }),
    ]);

    return (streams, subs);
  }

  /// Internet Archive public-domain HTTPS catalog (supports specific collections & live search).
  Future<List<MediaItem>> fetchArchiveMovies({
    String query = '',
    String collection = '',
    int rows = 20,
  }) async {
    final q = query.trim();
    final colClause = collection.isNotEmpty
        ? 'collection:($collection)'
        : '(collection:(feature_films) OR collection:(opensource_movies) OR collection:(SciFi_Horror) OR collection:(documentary))';
    final lucene = q.isEmpty
        ? 'mediatype:(movies) AND $colClause'
        : 'mediatype:(movies) AND $colClause AND ($q)';

    final url =
        'https://archive.org/advancedsearch.php?q=${Uri.encodeQueryComponent(lucene)}&fl[]=identifier&fl[]=title&fl[]=year&fl[]=description&fl[]=subject&sort[]=downloads+desc&rows=$rows&page=1&output=json';
    final res = await _get(url, timeout: const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final data = jsonDecode(res.body);
    final docs = (data is Map && data['response'] is Map && data['response']['docs'] is List)
        ? data['response']['docs'] as List
        : const [];

    final label = switch (collection) {
      'feature_films' => 'Feature Films',
      'SciFi_Horror' => 'Sci-Fi & Horror',
      'opensource_movies' => 'Open Source',
      'documentary' => 'Documentary',
      'animationandcartoons' => 'Animation',
      _ => 'HTTPS Cloud',
    };

    return docs.whereType<Map<String, dynamic>>().map((d) {
      final id = (d['identifier'] ?? '').toString();
      final titleRaw = d['title'];
      final title = titleRaw is List ? titleRaw.first.toString() : (titleRaw ?? id).toString();
      final descRaw = d['description'];
      final desc = (descRaw is List ? descRaw.join(' ') : (descRaw ?? '').toString())
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final subj = d['subject'];
      final genres = <String>[
        label,
        if (subj is List) ...subj.take(2).map((e) => e.toString())
        else if (subj is String && subj.isNotEmpty) subj,
      ];
      return MediaItem(
        id: 'ia-$id',
        archiveId: id,
        title: title,
        year: d['year']?.toString(),
        quality: 'ALL',
        genres: genres,
        synopsis: desc.length > 300 ? '${desc.substring(0, 300)}...' : desc,
        poster: 'https://archive.org/services/img/${Uri.encodeComponent(id)}',
        backdrop: 'https://archive.org/services/img/${Uri.encodeComponent(id)}',
        sourceLabel: label,
      );
    }).toList();
  }

  Future<void> hydrateArchiveItem(MediaItem item) async {
    final id = item.archiveId;
    if (id == null || item.servers.isNotEmpty) return;
    final res = await _get('https://archive.org/metadata/${Uri.encodeComponent(id)}', timeout: const Duration(seconds: 15));
    if (res.statusCode != 200) return;
    final data = jsonDecode(res.body);
    final files = (data is Map && data['files'] is List) ? data['files'] as List : const [];

    final subs = <SubtitleSource>[];
    final sources = <(int, StreamSource)>[];

    for (final f in files.whereType<Map<String, dynamic>>()) {
      final name = (f['name'] ?? '').toString();
      if (name.isEmpty) continue;
      final lower = name.toLowerCase();
      final encoded = name.split('/').map(Uri.encodeComponent).join('/');
      final fileUrl = 'https://archive.org/download/${Uri.encodeComponent(id)}/$encoded';

      if (lower.endsWith('.vtt') || lower.endsWith('.srt')) {
        subs.add(SubtitleSource(lang: 'SUB', url: fileUrl, addonName: 'Archive'));
        continue;
      }

      final playable = (lower.endsWith('.mp4') ||
              lower.endsWith('.mkv') ||
              lower.endsWith('.webm') ||
              lower.endsWith('.m3u8') ||
              lower.endsWith('.ogv')) &&
          !lower.contains('.ia.');
      if (!playable) continue;

      final h = int.tryParse('${f['height'] ?? ''}') ?? 0;
      final score = h > 0
          ? h
          : lower.contains('2160') || lower.contains('4k')
              ? 2160
              : lower.contains('1080')
                  ? 1080
                  : lower.contains('720')
                      ? 720
                      : lower.contains('480')
                          ? 480
                          : lower.contains('360')
                              ? 360
                              : 500;
      final q = score >= 2000
          ? '4K'
          : score >= 1000
              ? '1080p'
              : score >= 650
                  ? '720p'
                  : score >= 420
                      ? '480p'
                      : score >= 300
                          ? '360p'
                          : 'HD';
      final ext = name.split('.').last.toUpperCase();
      final bytes = int.tryParse('${f['size'] ?? ''}') ?? 0;
      final mb = bytes > 0 ? '${(bytes / (1024 * 1024)).round()} MB' : '';
      sources.add((
        score,
        StreamSource(
          name: 'Archive $ext${mb.isNotEmpty ? ' • $mb' : ''}',
          url: fileUrl,
          quality: q,
          addonName: 'Internet Archive',
          isHls: lower.endsWith('.m3u8'),
        ),
      ));
    }

    sources.sort((a, b) => b.$1.compareTo(a.$1));
    item.servers = sources.take(12).map((e) => e.$2).toList();
    item.subtitles = subs;
    if (item.servers.isNotEmpty) item.quality = item.servers.first.quality;
  }
}
