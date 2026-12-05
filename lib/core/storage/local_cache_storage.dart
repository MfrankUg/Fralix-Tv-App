import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CachedCatalogBundle {
  const CachedCatalogBundle({
    required this.channelsJson,
    required this.streamsJson,
    required this.categoriesJson,
    required this.countriesJson,
    required this.blocklistJson,
    this.feedsJson = '[]',
    this.languagesJson = '[]',
    required this.lastSyncedAt,
  });

  final String channelsJson;
  final String streamsJson;
  final String categoriesJson;
  final String countriesJson;
  final String blocklistJson;
  final String feedsJson;
  final String languagesJson;
  final DateTime lastSyncedAt;
}

class LocalCacheStorage {
  LocalCacheStorage(
    this._prefs, {
    Directory? cacheDirectoryOverride,
  }) : _cacheDirectoryOverride = cacheDirectoryOverride;

  final SharedPreferences _prefs;
  final Directory? _cacheDirectoryOverride;

  static const String _keyLastSyncedAt = 'iptv_last_synced_at';
  static const String _keyFavorites = 'iptv_favorite_channel_ids';
  static const String _keyRecents = 'iptv_recent_channel_ids';
  static const int maxRecents = 20;

  static const String _fileChannels = 'channels.json';
  static const String _fileStreams = 'streams.json';
  static const String _fileCategories = 'categories.json';
  static const String _fileCountries = 'countries.json';
  static const String _fileBlocklist = 'blocklist.json';
  static const String _fileFeeds = 'feeds.json';
  static const String _fileLanguages = 'languages.json';

  Future<Directory> _resolveCacheDir() async {
    if (_cacheDirectoryOverride != null) {
      if (!await _cacheDirectoryOverride.exists()) {
        await _cacheDirectoryOverride.create(recursive: true);
      }
      return _cacheDirectoryOverride;
    }
    final baseDir = await getApplicationSupportDirectory();
    final cacheDir =
        Directory('${baseDir.path}${Platform.pathSeparator}iptv_cache');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  File _fileIn(Directory dir, String name) =>
      File('${dir.path}${Platform.pathSeparator}$name');

  Future<void> saveCatalogBundle({
    required String channelsJson,
    required String streamsJson,
    required String categoriesJson,
    required String countriesJson,
    required String blocklistJson,
    String feedsJson = '[]',
    String languagesJson = '[]',
    required DateTime syncedAt,
  }) async {
    final dir = await _resolveCacheDir();
    await Future.wait([
      _fileIn(dir, _fileChannels).writeAsString(channelsJson, flush: true),
      _fileIn(dir, _fileStreams).writeAsString(streamsJson, flush: true),
      _fileIn(dir, _fileCategories).writeAsString(categoriesJson, flush: true),
      _fileIn(dir, _fileCountries).writeAsString(countriesJson, flush: true),
      _fileIn(dir, _fileBlocklist).writeAsString(blocklistJson, flush: true),
      _fileIn(dir, _fileFeeds).writeAsString(feedsJson, flush: true),
      _fileIn(dir, _fileLanguages).writeAsString(languagesJson, flush: true),
    ]);
    await _prefs.setString(_keyLastSyncedAt, syncedAt.toUtc().toIso8601String());
  }

  Future<CachedCatalogBundle?> loadCatalogBundle() async {
    final lastSyncedAt = getLastSyncedAt();
    if (lastSyncedAt == null) return null;

    final dir = await _resolveCacheDir();
    final requiredFiles = [
      _fileIn(dir, _fileChannels),
      _fileIn(dir, _fileStreams),
      _fileIn(dir, _fileCategories),
      _fileIn(dir, _fileCountries),
      _fileIn(dir, _fileBlocklist),
    ];

    for (final file in requiredFiles) {
      if (!await file.exists()) {
        return null;
      }
    }

    try {
      final contents =
          await Future.wait(requiredFiles.map((f) => f.readAsString()));
      final feedsFile = _fileIn(dir, _fileFeeds);
      final languagesFile = _fileIn(dir, _fileLanguages);

      final feedsJson =
          await feedsFile.exists() ? await feedsFile.readAsString() : '[]';
      final languagesJson = await languagesFile.exists()
          ? await languagesFile.readAsString()
          : '[]';

      return CachedCatalogBundle(
        channelsJson: contents[0],
        streamsJson: contents[1],
        categoriesJson: contents[2],
        countriesJson: contents[3],
        blocklistJson: contents[4],
        feedsJson: feedsJson,
        languagesJson: languagesJson,
        lastSyncedAt: lastSyncedAt,
      );
    } catch (_) {
      return null;
    }
  }

  DateTime? getLastSyncedAt() {
    final raw = _prefs.getString(_keyLastSyncedAt);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  List<String> getFavoriteIds() {
    return List<String>.unmodifiable(
      _prefs.getStringList(_keyFavorites) ?? const [],
    );
  }

  Future<void> saveFavoriteIds(List<String> ids) async {
    await _prefs.setStringList(_keyFavorites, ids);
  }

  List<String> getRecentIds() {
    return List<String>.unmodifiable(
      _prefs.getStringList(_keyRecents) ?? const [],
    );
  }

  Future<void> saveRecentIds(List<String> ids) async {
    final trimmed = ids.take(maxRecents).toList(growable: false);
    await _prefs.setStringList(_keyRecents, trimmed);
  }
}
