class StreamSource {
  final String name;
  final String url;
  final String quality;
  final String description;
  final String addonName;
  final bool isHls;

  const StreamSource({
    required this.name,
    required this.url,
    this.quality = 'HD',
    this.description = '',
    this.addonName = '',
    this.isHls = false,
  });

  factory StreamSource.fromJson(Map<String, dynamic> json, {String addonName = ''}) {
    final url = (json['url'] ?? '').toString().trim();
    final desc = (json['title'] ?? json['description'] ?? '').toString().replaceAll('\n', ' • ').trim();
    final rawName = json['name']?.toString().trim() ?? '';
    final name = (rawName.isNotEmpty ? rawName : (addonName.isNotEmpty ? addonName : 'HTTPS Stream'))
        .replaceAll('\n', ' ')
        .trim();
    final q = (json['quality'] ?? _detectQuality('$name $desc $url')).toString();
    return StreamSource(
      name: name.isEmpty ? 'HTTPS Stream' : name,
      url: url,
      quality: q,
      description: desc,
      addonName: addonName,
      isHls: (json['type'] ?? '').toString().toLowerCase() == 'hls' ||
          RegExp(r'\.m3u8(\?|$)', caseSensitive: false).hasMatch(url),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'url': url,
        'quality': quality,
        'description': description,
        'addonName': addonName,
        'type': isHls ? 'hls' : 'mp4',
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
  final String quality;
  final String synopsis;
  final String poster;
  final String backdrop;
  final List<String> genres;
  final List<String> cast;
  final String sourceLabel;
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
    this.stremioId,
    this.archiveId,
    List<StreamSource>? servers,
    List<SubtitleSource>? subtitles,
    List<EpisodeItem>? episodes,
  })  : servers = servers ?? [],
        subtitles = subtitles ?? [],
        episodes = episodes ?? [];

  bool get isSeries => type == 'series';
}

class InstalledAddon {
  final String id;
  final String name;
  final String url; // manifest URL or local://...
  final String kind; // 'STREMIO' | 'MANIFEST' | 'REPO' | 'CS3'
  final String description;
  final List<String> capabilities;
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

  InstalledAddon copyWith({bool? enabled}) => InstalledAddon(
        id: id,
        name: name,
        url: url,
        kind: kind,
        description: description,
        capabilities: capabilities,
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
        enabled: json['enabled'] != false,
        isLocal: json['isLocal'] == true,
        rawJson: json['rawJson']?.toString(),
      );
}
