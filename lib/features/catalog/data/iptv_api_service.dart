import 'package:dio/dio.dart';

class RawCatalogPayload {
  const RawCatalogPayload({
    required this.channelsJson,
    required this.streamsJson,
    required this.categoriesJson,
    required this.countriesJson,
    required this.blocklistJson,
    this.feedsJson = '[]',
    this.languagesJson = '[]',
  });

  final String channelsJson;
  final String streamsJson;
  final String categoriesJson;
  final String countriesJson;
  final String blocklistJson;
  final String feedsJson;
  final String languagesJson;
}

class IptvApiException implements Exception {
  const IptvApiException(this.message, {this.isOffline = false});

  final String message;
  final bool isOffline;

  @override
  String toString() => message;
}

class IptvApiService {
  IptvApiService(this._dio);

  final Dio _dio;

  Future<String> _fetchOptional(String path) async {
    try {
      final response = await _dio.get<String>(path);
      return response.data ?? '[]';
    } catch (_) {
      return '[]';
    }
  }

  Future<RawCatalogPayload> fetchAll() async {
    try {
      final results = await Future.wait([
        _dio.get<String>('channels.json').then((r) => r.data ?? '[]'),
        _dio.get<String>('streams.json').then((r) => r.data ?? '[]'),
        _dio.get<String>('categories.json').then((r) => r.data ?? '[]'),
        _dio.get<String>('countries.json').then((r) => r.data ?? '[]'),
        _dio.get<String>('blocklist.json').then((r) => r.data ?? '[]'),
        _fetchOptional('feeds.json'),
        _fetchOptional('languages.json'),
      ]);

      return RawCatalogPayload(
        channelsJson: results[0],
        streamsJson: results[1],
        categoriesJson: results[2],
        countriesJson: results[3],
        blocklistJson: results[4],
        feedsJson: results[5],
        languagesJson: results[6],
      );
    } on DioException catch (e) {
      throw _mapDioException(e);
    } catch (e) {
      throw IptvApiException('Failed to load catalog: $e');
    }
  }

  IptvApiException _mapDioException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const IptvApiException(
          'Connection timed out while reaching iptv-org. Please try again.',
          isOffline: true,
        );
      case DioExceptionType.connectionError:
        return const IptvApiException(
          'No internet connection. Connect to sync the channel catalog.',
          isOffline: true,
        );
      case DioExceptionType.badResponse:
        final status = e.response?.statusCode;
        return IptvApiException(
          'Catalog server returned an error${status != null ? ' ($status)' : ''}.',
        );
      case DioExceptionType.cancel:
        return const IptvApiException('Catalog refresh was cancelled.');
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
      default:
        return const IptvApiException(
          'Unable to reach iptv-org catalog. Check your network connection.',
          isOffline: true,
        );
    }
  }
}
