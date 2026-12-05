import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/core/health/stream_health_tracker.dart';
import 'package:iptv_player/core/storage/local_cache_storage.dart';
import 'package:iptv_player/features/catalog/data/catalog_repository.dart';
import 'package:iptv_player/features/catalog/data/iptv_api_service.dart';
import 'package:iptv_player/features/catalog/models/stream_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeIptvApiService extends IptvApiService {
  _FakeIptvApiService(this.payload) : super(Dio());

  final RawCatalogPayload payload;
  int fetchCount = 0;

  @override
  Future<RawCatalogPayload> fetchAll() async {
    fetchCount++;
    return payload;
  }
}

void main() {
  group('StreamSource.httpHeaders', () {
    test('returns null when neither user_agent nor http_referrer is set', () {
      const source = StreamSource(
        channel: 'ch1',
        url: 'https://example.com/live.m3u8',
      );
      expect(source.httpHeaders, isNull);
    });

    test('maps user_agent and http_referrer to HTTP header keys', () {
      const source = StreamSource(
        channel: 'ch1',
        url: 'https://example.com/live.m3u8',
        userAgent: 'CustomAgent/1.0',
        httpReferrer: 'https://origin.example.com/',
      );
      expect(source.httpHeaders, {
        'User-Agent': 'CustomAgent/1.0',
        'Referer': 'https://origin.example.com/',
      });
    });
  });

  group('StreamHealthTracker', () {
    test('prioritizes working streams first, unknown second, failed last', () {
      final tracker = StreamHealthTracker();
      const s1 = StreamSource(channel: 'c', url: 'https://a.example/1.m3u8');
      const s2 = StreamSource(channel: 'c', url: 'https://b.example/2.m3u8');
      const s3 = StreamSource(channel: 'c', url: 'https://c.example/3.m3u8');

      tracker.markFailed(s1.url, reason: 'timeout');
      tracker.markWorking(s3.url);

      final ordered = tracker.prioritize([s1, s2, s3], (s) => s.url);
      expect(ordered.map((s) => s.url).toList(), [s3.url, s2.url, s1.url]);
    });
  });

  group('CatalogRepository offline-first & filtering rules', () {
    test('filters NSFW, blocked, and zero-stream channels and caches locally', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tempDir = await Directory.systemTemp.createTemp('iptv_cache_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final api = _FakeIptvApiService(
        const RawCatalogPayload(
          channelsJson: '''
[
  {"id": "fr1", "name": "A France TV", "country": "FR", "categories": ["news"], "logo": null, "is_nsfw": false},
  {"id": "news1", "name": "Global News", "country": "US", "categories": ["news"], "logo": "https://img/news.png", "is_nsfw": false},
  {"id": "nsfw1", "name": "Adult TV", "country": "US", "categories": ["xxx"], "logo": null, "is_nsfw": true},
  {"id": "blocked1", "name": "Blocked TV", "country": "GB", "categories": ["news"], "logo": null, "is_nsfw": false},
  {"id": "nostream1", "name": "No Stream TV", "country": "US", "categories": ["news"], "logo": null, "is_nsfw": false}
]
''',
          streamsJson: '''
[
  {"channel": "fr1", "feed": "HD", "url": "https://stream.example/fr.m3u8"},
  {"channel": "news1", "feed": "HD", "url": "https://stream.example/hd.m3u8", "http_referrer": "https://ref.example", "user_agent": "UA/1"},
  {"channel": "news1", "feed": "SD", "url": "http://stream.example/sd.m3u8"},
  {"channel": "news1", "feed": "Dup", "url": "https://stream.example/hd.m3u8"},
  {"channel": "nsfw1", "url": "https://stream.example/nsfw.m3u8"},
  {"channel": "blocked1", "url": "https://stream.example/blocked.m3u8"}
]
''',
          categoriesJson: '''
[
  {"id": "news", "name": "News"},
  {"id": "sports", "name": "Sports"}
]
''',
          countriesJson: '''
[
  {"code": "FR", "name": "France", "flag": "🇫🇷"},
  {"code": "US", "name": "United States", "flag": "🇺🇸"},
  {"code": "GB", "name": "United Kingdom", "flag": "🇬🇧"}
]
''',
          blocklistJson: '''
[
  {"channel": "blocked1", "reason": "dmca"}
]
''',
          feedsJson: '''
[
  {"channel": "fr1", "languages": ["fra"]},
  {"channel": "news1", "languages": ["eng"]}
]
''',
          languagesJson: '''
[
  {"code": "fra", "name": "French"},
  {"code": "eng", "name": "English"}
]
''',
        ),
      );

      final storage = LocalCacheStorage(prefs, cacheDirectoryOverride: tempDir);
      final repo = CatalogRepository(apiService: api, cacheStorage: storage);

      // First load fetches from API and writes local cache.
      final first = await repo.loadCatalog();
      expect(api.fetchCount, 1);
      expect(first.isFromCache, isFalse);
      // English channels are sorted ahead of non-English channels.
      expect(first.channels.map((c) => c.id).toList(), ['news1', 'fr1']);
      expect(first.languages.map((l) => l.code).toList(), ['eng', 'fra']);
      expect(first.streamsFor('news1').length, 2); // deduplicated
      expect(first.countries.map((c) => c.code).toList(), ['FR', 'US']);
      expect(first.categories.map((c) => c.id).toList(), ['news']);

      // Second load reads instantly from local cache without hitting API.
      final second = await repo.loadCatalog();
      expect(api.fetchCount, 1);
      expect(second.isFromCache, isTrue);
      expect(second.channels.length, 2);
      expect(storage.getLastSyncedAt(), isNotNull);
    });
  });
}
