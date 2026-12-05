import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../health/stream_health_tracker.dart';
import '../network/dio_client.dart';
import '../storage/local_cache_storage.dart';

/// Must be overridden in ProviderScope at app startup.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden in main()');
});

final dioProvider = Provider<Dio>((ref) {
  final dio = DioClient.create();
  ref.onDispose(dio.close);
  return dio;
});

final localCacheStorageProvider = Provider<LocalCacheStorage>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return LocalCacheStorage(prefs);
});

final streamHealthTrackerProvider = ChangeNotifierProvider<StreamHealthTracker>((ref) {
  return StreamHealthTracker();
});
