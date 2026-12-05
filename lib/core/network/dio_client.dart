import 'package:dio/dio.dart';

class DioClient {
  DioClient._();

  static const String baseUrl = 'https://iptv-org.github.io/api/';

  static Dio create() {
    return Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 15),
        responseType: ResponseType.plain,
        headers: const {
          'Accept': 'application/json',
        },
      ),
    );
  }
}
