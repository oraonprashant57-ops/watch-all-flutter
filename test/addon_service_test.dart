import 'package:flutter_test/flutter_test.dart';
import 'package:watch_all/models/models.dart';
import 'package:watch_all/services/addon_service.dart';

void main() {
  final service = AddonService();

  group('URL normalization', () {
    test('converts stremio:// to https:// and appends manifest.json if missing', () {
      expect(
        AddonService.normalizeAddonUrl('stremio://example.org/manifest.json'),
        'https://example.org/manifest.json',
      );
      expect(
        AddonService.normalizeAddonUrl('https://example.org/my-addon'),
        'https://example.org/my-addon/manifest.json',
      );
    });

    test('converts GitHub blob URL to raw URL', () {
      expect(
        AddonService.normalizeRepoUrl('https://github.com/user/repo/blob/main/repo.json'),
        'https://raw.githubusercontent.com/user/repo/main/repo.json',
      );
    });
  });

  group('Search relevance filtering', () {
    test('drops unrelated popular shows when searching doomsday', () {
      final raw = [
        MediaItem(id: '1', title: 'Beast Games', type: 'series'),
        MediaItem(id: '2', title: 'Dark', type: 'series'),
        MediaItem(id: '3', title: 'Doomsday', type: 'movie'),
        MediaItem(id: '4', title: 'Avengers: Doomsday', type: 'movie'),
      ];
      final ranked = AddonService.filterAndRankSearch(raw, 'doomsday');
      expect(ranked.map((m) => m.title).toList(), ['Doomsday', 'Avengers: Doomsday']);
    });
  });

  group('Stream headers parsing', () {
    test('extracts behaviorHints.proxyHeaders.request into headers', () {
      final src = StreamSource.fromJson({
        'name': 'CDN',
        'url': 'https://example.org/master.m3u8',
        'behaviorHints': {
          'proxyHeaders': {
            'request': {'Referer': 'https://example.org/'}
          }
        }
      });
      expect(src.isHls, isTrue);
      expect(src.headers['Referer'], 'https://example.org/');
    });
  });

  group('Manifest parsing', () {
    test('parses Stremio manifest with search-only and home catalogs', () async {
      final manifest = {
        'id': 'org.example.catalog',
        'name': 'Example Catalog',
        'resources': ['catalog', 'meta', 'stream', 'subtitles'],
        'catalogs': [
          {
            'type': 'movie',
            'id': 'featured',
            'name': 'Featured Movies',
            'extra': [
              {'name': 'search', 'isRequired': false}
            ],
          },
          {
            'type': 'movie',
            'id': 'search_only',
            'name': 'Search',
            'extra': [
              {'name': 'search', 'isRequired': true}
            ],
          },
        ],
      };

      final (addon, _) = await service.parseManifest(
        manifest,
        sourceUrl: 'local://stremio-test',
        isLocal: true,
      );

      expect(addon.kind, 'STREMIO');
      expect(addon.hasCatalog, isTrue);
      expect(addon.hasMeta, isTrue);
      expect(addon.hasStream, isTrue);
      expect(addon.hasSubtitles, isTrue);
      expect(addon.catalogs.length, 2);
      expect(addon.catalogs[0].supportsSearch, isTrue);
      expect(addon.catalogs[0].searchRequired, isFalse);
      expect(addon.catalogs[1].searchRequired, isTrue);
    });

    test('parses direct manifest.json items list', () async {
      final manifest = {
        'name': 'Test List',
        'items': [
          {
            'id': 'm1',
            'title': 'Sample Film',
            'type': 'movie',
            'year': 2025,
            'genres': ['Sci-Fi'],
            'servers': [
              {'name': 'S1', 'url': 'https://example.org/video.mp4', 'quality': '1080p'}
            ],
          }
        ],
      };

      final (addon, items) = await service.parseManifest(
        manifest,
        sourceUrl: 'local://direct-test',
        isLocal: true,
      );

      expect(addon.kind, 'MANIFEST');
      expect(items.length, 1);
      expect(items.first.title, 'Sample Film');
      expect(items.first.servers.first.quality, '1080p');
    });

    test('parses CloudStream repo.json structure', () async {
      final repoJson = {
        'name': 'Demo Repo',
        'manifestVersion': 1,
        'pluginLists': ['local://empty'],
      };

      final repo = await service.parseCloudRepository(
        repoJson,
        sourceUrl: 'https://example.org/repo.json',
      );

      expect(repo.kind, 'CS3 REPO');
      expect(repo.name, 'Demo Repo');
    });
  });
}
