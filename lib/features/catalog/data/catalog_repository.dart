import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;

import '../../../core/storage/local_cache_storage.dart';
import '../models/catalog_data.dart';
import '../models/category.dart';
import '../models/channel.dart';
import '../models/country.dart';
import '../models/language.dart';
import '../models/stream_source.dart';
import 'iptv_api_service.dart';

class _ParseCatalogInput {
  const _ParseCatalogInput({
    required this.channelsJson,
    required this.streamsJson,
    required this.categoriesJson,
    required this.countriesJson,
    required this.blocklistJson,
    required this.feedsJson,
    required this.languagesJson,
    required this.lastSyncedAtMillis,
    required this.isFromCache,
  });

  final String channelsJson;
  final String streamsJson;
  final String categoriesJson;
  final String countriesJson;
  final String blocklistJson;
  final String feedsJson;
  final String languagesJson;
  final int lastSyncedAtMillis;
  final bool isFromCache;
}

const Set<String> _englishPrimaryCountries = {
  'US',
  'GB',
  'UK',
  'CA',
  'AU',
  'NZ',
  'IE',
  'SG',
  'ZA',
  'NG',
  'KE',
  'UG',
  'GH',
};

/// Pure top-level function executed in a background isolate via [compute].
CatalogData _parseCatalogInIsolate(_ParseCatalogInput input) {
  List<dynamic> decodeList(String raw) {
    final decoded = jsonDecode(raw);
    return decoded is List ? decoded : const [];
  }

  // 1. Parse blocklist into a Set of blocked channel IDs.
  final blockedIds = <String>{};
  for (final item in decodeList(input.blocklistJson)) {
    if (item is Map<String, dynamic>) {
      final id = item['channel']?.toString().trim();
      if (id != null && id.isNotEmpty) {
        blockedIds.add(id);
      }
    }
  }

  // 2. Parse feeds.json to map channel IDs -> ISO 639-3 language codes.
  final languagesByChannel = <String, Set<String>>{};
  for (final item in decodeList(input.feedsJson)) {
    if (item is! Map<String, dynamic>) continue;
    final channelId = item['channel']?.toString().trim();
    final rawLangs = item['languages'];
    if (channelId == null || channelId.isEmpty || rawLangs is! List) continue;
    final bucket = languagesByChannel.putIfAbsent(channelId, () => <String>{});
    for (final lang in rawLangs) {
      final code = lang?.toString().trim().toLowerCase();
      if (code != null && code.isNotEmpty) {
        bucket.add(code);
      }
    }
  }

  // 3. Parse streams and index by channel ID (deduplicating identical URLs).
  final streamsByChannel = <String, List<StreamSource>>{};
  final seenUrlsByChannel = <String, Set<String>>{};
  for (final item in decodeList(input.streamsJson)) {
    if (item is! Map<String, dynamic>) continue;
    final stream = StreamSource.fromJson(item);
    if (stream.channel.isEmpty || !stream.hasValidScheme) continue;
    if (blockedIds.contains(stream.channel)) continue;

    final seen = seenUrlsByChannel.putIfAbsent(stream.channel, () => <String>{});
    if (seen.add(stream.url)) {
      streamsByChannel
          .putIfAbsent(stream.channel, () => <StreamSource>[])
          .add(stream);
    }
  }

  // 4. Parse channels, filtering out blocked, NSFW, and zero-stream channels.
  final playableChannels = <Channel>[];
  final channelsById = <String, Channel>{};
  final usedCountries = <String>{};
  final usedCategories = <String>{};
  final usedLanguages = <String>{};

  for (final item in decodeList(input.channelsJson)) {
    if (item is! Map<String, dynamic>) continue;
    var channel = Channel.fromJson(item);
    if (channel.id.isEmpty || channel.name.isEmpty) continue;
    if (channel.isNsfw) continue;
    if (blockedIds.contains(channel.id)) continue;

    final streams = streamsByChannel[channel.id];
    if (streams == null || streams.isEmpty) continue;

    final langSet = <String>{
      ...channel.languages,
      ...?languagesByChannel[channel.id],
    };

    // Infer English when feeds.json is absent or lacks language metadata for
    // English-primary countries or explicitly English-titled channels.
    if (langSet.isEmpty) {
      if (_englishPrimaryCountries.contains(channel.country) ||
          channel.name.toLowerCase().contains('english')) {
        langSet.add('eng');
      }
    }

    if (langSet.isNotEmpty) {
      channel = channel.copyWith(
        languages: List<String>.unmodifiable(langSet),
      );
      usedLanguages.addAll(langSet);
    }

    playableChannels.add(channel);
    channelsById[channel.id] = channel;
    if (channel.country.isNotEmpty) {
      usedCountries.add(channel.country);
    }
    for (final cat in channel.categories) {
      usedCategories.add(cat);
    }
  }

  // Sort English channels first, then alphabetically by channel name.
  playableChannels.sort((a, b) {
    final aEng = a.languages.contains('eng') ? 0 : 1;
    final bEng = b.languages.contains('eng') ? 0 : 1;
    if (aEng != bEng) return aEng.compareTo(bEng);
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

  // 5. Parse categories (only keep those represented in playable channels).
  final categories = <Category>[];
  final categoriesById = <String, Category>{};
  for (final item in decodeList(input.categoriesJson)) {
    if (item is! Map<String, dynamic>) continue;
    final category = Category.fromJson(item);
    if (category.id.isEmpty || !usedCategories.contains(category.id)) continue;
    categories.add(category);
    categoriesById[category.id] = category;
  }
  categories.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  // 6. Parse countries (only keep those represented in playable channels).
  final countries = <Country>[];
  final countriesByCode = <String, Country>{};
  for (final item in decodeList(input.countriesJson)) {
    if (item is! Map<String, dynamic>) continue;
    final country = Country.fromJson(item);
    if (country.code.isEmpty || !usedCountries.contains(country.code)) continue;
    countries.add(country);
    countriesByCode[country.code] = country;
  }
  countries.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  // 7. Parse languages (pin English first if present).
  final languages = <Language>[];
  final languagesByCode = <String, Language>{};
  for (final item in decodeList(input.languagesJson)) {
    if (item is! Map<String, dynamic>) continue;
    final lang = Language.fromJson(item);
    if (lang.code.isEmpty || !usedLanguages.contains(lang.code)) continue;
    languages.add(lang);
    languagesByCode[lang.code] = lang;
  }
  if (usedLanguages.contains('eng') && !languagesByCode.containsKey('eng')) {
    const english = Language(code: 'eng', name: 'English');
    languages.add(english);
    languagesByCode['eng'] = english;
  }
  languages.sort((a, b) {
    if (a.code == 'eng') return -1;
    if (b.code == 'eng') return 1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

  return CatalogData(
    channels: List<Channel>.unmodifiable(playableChannels),
    channelsById: Map<String, Channel>.unmodifiable(channelsById),
    streamsByChannel: Map<String, List<StreamSource>>.unmodifiable(
      streamsByChannel.map(
        (key, value) => MapEntry(key, List<StreamSource>.unmodifiable(value)),
      ),
    ),
    categories: List<Category>.unmodifiable(categories),
    categoriesById: Map<String, Category>.unmodifiable(categoriesById),
    countries: List<Country>.unmodifiable(countries),
    countriesByCode: Map<String, Country>.unmodifiable(countriesByCode),
    languages: List<Language>.unmodifiable(languages),
    languagesByCode: Map<String, Language>.unmodifiable(languagesByCode),
    lastSyncedAt: DateTime.fromMillisecondsSinceEpoch(input.lastSyncedAtMillis),
    isFromCache: input.isFromCache,
  );
}

class CatalogRepository {
  CatalogRepository({
    required IptvApiService apiService,
    required LocalCacheStorage cacheStorage,
  })  : _apiService = apiService,
        _cacheStorage = cacheStorage;

  final IptvApiService _apiService;
  final LocalCacheStorage _cacheStorage;

  /// Offline-first catalog loader:
  /// - When [forceRefresh] is false, returns locally cached data immediately
  ///   if available.
  /// - Otherwise fetches fresh JSON from `iptv-org`, updates the local cache,
  ///   and returns the parsed [CatalogData].
  Future<CatalogData> loadCatalog({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = await _cacheStorage.loadCatalogBundle();
      if (cached != null) {
        return compute(
          _parseCatalogInIsolate,
          _ParseCatalogInput(
            channelsJson: cached.channelsJson,
            streamsJson: cached.streamsJson,
            categoriesJson: cached.categoriesJson,
            countriesJson: cached.countriesJson,
            blocklistJson: cached.blocklistJson,
            feedsJson: cached.feedsJson,
            languagesJson: cached.languagesJson,
            lastSyncedAtMillis: cached.lastSyncedAt.millisecondsSinceEpoch,
            isFromCache: true,
          ),
        );
      }
    }

    final raw = await _apiService.fetchAll();
    final syncedAt = DateTime.now();

    await _cacheStorage.saveCatalogBundle(
      channelsJson: raw.channelsJson,
      streamsJson: raw.streamsJson,
      categoriesJson: raw.categoriesJson,
      countriesJson: raw.countriesJson,
      blocklistJson: raw.blocklistJson,
      feedsJson: raw.feedsJson,
      languagesJson: raw.languagesJson,
      syncedAt: syncedAt,
    );

    return compute(
      _parseCatalogInIsolate,
      _ParseCatalogInput(
        channelsJson: raw.channelsJson,
        streamsJson: raw.streamsJson,
        categoriesJson: raw.categoriesJson,
        countriesJson: raw.countriesJson,
        blocklistJson: raw.blocklistJson,
        feedsJson: raw.feedsJson,
        languagesJson: raw.languagesJson,
        lastSyncedAtMillis: syncedAt.millisecondsSinceEpoch,
        isFromCache: false,
      ),
    );
  }
}
