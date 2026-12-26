import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

class ApiClient {
  ApiClient({
    required String baseUrl,
    required this._tokenStorage,
    HttpClientAdapter? adapter,
    this._onUnauthorized,
  }) : dio = Dio(
         BaseOptions(
           baseUrl: baseUrl,
           connectTimeout: const Duration(seconds: 15),
           receiveTimeout: const Duration(seconds: 20),
           headers: const {
             'Accept': 'application/json',
             'Content-Type': 'application/json',
           },
         ),
       ) {
    if (adapter != null) {
      dio.httpClientAdapter = adapter;
    }
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokenStorage.read();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onResponse: (response, handler) async {
          final renewed = response.headers.value('x-renewed-token')?.trim();
          if (renewed != null && renewed.isNotEmpty) {
            await _tokenStorage.save(renewed);
          }
          handler.next(response);
        },
        onError: (err, handler) async {
          final isAuthLogin =
              err.requestOptions.path.contains('/api/mobile/auth/google');
          if (err.response?.statusCode == 401 && !isAuthLogin) {
            await _tokenStorage.clear();
            _onUnauthorized?.call();
          }
          handler.next(err);
        },
      ),
    );
  }

  final Dio dio;
  final TokenStorage _tokenStorage;
  final void Function()? _onUnauthorized;
}
