import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/storage/local_cache_storage.dart';

class FavoritesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    return ref.watch(localCacheStorageProvider).getFavoriteIds();
  }

  bool isFavorite(String channelId) => state.contains(channelId);

  Future<void> toggle(String channelId) async {
    final updated = List<String>.of(state);
    if (updated.contains(channelId)) {
      updated.remove(channelId);
    } else {
      updated.insert(0, channelId);
    }
    state = List<String>.unmodifiable(updated);
    await ref.read(localCacheStorageProvider).saveFavoriteIds(state);
  }

  Future<void> remove(String channelId) async {
    if (!state.contains(channelId)) return;
    final updated = state.where((id) => id != channelId).toList(growable: false);
    state = List<String>.unmodifiable(updated);
    await ref.read(localCacheStorageProvider).saveFavoriteIds(state);
  }
}

final favoritesProvider =
    NotifierProvider<FavoritesNotifier, List<String>>(FavoritesNotifier.new);

class RecentsNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    return ref.watch(localCacheStorageProvider).getRecentIds();
  }

  Future<void> recordWatch(String channelId) async {
    final updated = <String>[
      channelId,
      ...state.where((id) => id != channelId),
    ].take(LocalCacheStorage.maxRecents).toList(growable: false);

    state = List<String>.unmodifiable(updated);
    await ref.read(localCacheStorageProvider).saveRecentIds(state);
  }

  Future<void> clear() async {
    if (state.isEmpty) return;
    state = const [];
    await ref.read(localCacheStorageProvider).saveRecentIds(const []);
  }
}

final recentsProvider =
    NotifierProvider<RecentsNotifier, List<String>>(RecentsNotifier.new);
