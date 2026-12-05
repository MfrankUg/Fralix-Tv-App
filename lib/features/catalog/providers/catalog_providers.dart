import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../favorites/providers/favorites_providers.dart';
import '../data/catalog_repository.dart';
import '../data/iptv_api_service.dart';
import '../models/catalog_data.dart';
import '../models/channel.dart';

final iptvApiServiceProvider = Provider<IptvApiService>((ref) {
  return IptvApiService(ref.watch(dioProvider));
});

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(
    apiService: ref.watch(iptvApiServiceProvider),
    cacheStorage: ref.watch(localCacheStorageProvider),
  );
});

class CatalogNotifier extends AsyncNotifier<CatalogData> {
  @override
  Future<CatalogData> build() {
    return ref.read(catalogRepositoryProvider).loadCatalog(forceRefresh: false);
  }

  /// Manually refreshes the catalog from `iptv-org`.
  /// If a refresh fails while cached data is already loaded, keeps the cached
  /// data intact and returns the error message so the UI can show a SnackBar.
  Future<String?> refreshCatalog() async {
    final previous = state.valueOrNull;
    if (previous == null) {
      state = const AsyncLoading();
    }

    try {
      final fresh = await ref
          .read(catalogRepositoryProvider)
          .loadCatalog(forceRefresh: true);
      state = AsyncData(fresh);
      return null;
    } catch (error, stackTrace) {
      if (previous != null) {
        state = AsyncData(previous);
        return error.toString();
      }
      state = AsyncError(error, stackTrace);
      return error.toString();
    }
  }
}

final catalogProvider = AsyncNotifierProvider<CatalogNotifier, CatalogData>(
  CatalogNotifier.new,
);

final searchQueryProvider = StateProvider<String>((ref) => '');
final selectedLanguageProvider = StateProvider<String?>((ref) => null);
final selectedCountryProvider = StateProvider<String?>((ref) => null);
final selectedCategoryProvider = StateProvider<String?>((ref) => null);

final filteredChannelsProvider = Provider<List<Channel>>((ref) {
  final catalog = ref.watch(catalogProvider).valueOrNull;
  if (catalog == null) return const [];

  final query = ref.watch(searchQueryProvider).trim().toLowerCase();
  final language = ref.watch(selectedLanguageProvider);
  final country = ref.watch(selectedCountryProvider);
  final category = ref.watch(selectedCategoryProvider);

  if (query.isEmpty &&
      language == null &&
      country == null &&
      category == null) {
    return catalog.channels;
  }

  return catalog.channels
      .where((channel) {
        if (language != null && !channel.languages.contains(language)) {
          return false;
        }
        if (country != null && channel.country != country) {
          return false;
        }
        if (category != null && !channel.categories.contains(category)) {
          return false;
        }
        if (query.isNotEmpty) {
          final matchesName = channel.name.toLowerCase().contains(query);
          final matchesCountry =
              channel.country.toLowerCase().contains(query) ||
              (catalog
                      .countryFor(channel.country)
                      ?.name
                      .toLowerCase()
                      .contains(query) ??
                  false);
          final matchesLanguage = channel.languages.any((code) {
            final langName = catalog.languageFor(code)?.name.toLowerCase();
            return code.contains(query) ||
                (langName != null && langName.contains(query));
          });
          if (!matchesName && !matchesCountry && !matchesLanguage) return false;
        }
        return true;
      })
      .toList(growable: false);
});

final favoriteChannelsProvider = Provider<List<Channel>>((ref) {
  final catalog = ref.watch(catalogProvider).valueOrNull;
  final favoriteIds = ref.watch(favoritesProvider);
  if (catalog == null || favoriteIds.isEmpty) return const [];

  final channels = <Channel>[];
  for (final id in favoriteIds) {
    final channel = catalog.channelById(id);
    if (channel != null) {
      channels.add(channel);
    }
  }
  return List<Channel>.unmodifiable(channels);
});

final recentChannelsProvider = Provider<List<Channel>>((ref) {
  final catalog = ref.watch(catalogProvider).valueOrNull;
  final recentIds = ref.watch(recentsProvider);
  if (catalog == null || recentIds.isEmpty) return const [];

  final channels = <Channel>[];
  for (final id in recentIds) {
    final channel = catalog.channelById(id);
    if (channel != null) {
      channels.add(channel);
    }
  }
  return List<Channel>.unmodifiable(channels);
});
