import 'dart:convert';
import 'dart:typed_data';

import 'package:aranestech_voucher/core/network/api_client.dart';
import 'package:aranestech_voucher/core/storage/token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTokenStorage implements TokenStorage {
  String? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> save(String token) async => value = token;
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;
  RequestOptions? lastOptions;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    return handler(options);
  }
}

void main() {
  test('attaches Bearer token when present and omits when null', () async {
    final storage = _FakeTokenStorage()..value = 'tok-123';
    final adapter = _FakeAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({'success': true}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    final client = ApiClient(
      baseUrl: 'https://remote.aranestech.com',
      tokenStorage: storage,
      adapter: adapter,
    );

    await client.dio.get('/api/voucher-app/me');
    expect(adapter.lastOptions?.headers['Authorization'], 'Bearer tok-123');

    storage.value = null;
    await client.dio.get('/api/voucher-app/public-info');
    expect(adapter.lastOptions?.headers['Authorization'], isNull);
  });

  test('clears token and triggers onUnauthorized on HTTP 401', () async {
    final storage = _FakeTokenStorage()..value = 'expired-tok';
    var unauthorizedCalls = 0;
    final adapter = _FakeAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({'success': false, 'error': 'Expired'}),
        401,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    final client = ApiClient(
      baseUrl: 'https://remote.aranestech.com',
      tokenStorage: storage,
      adapter: adapter,
      onUnauthorized: () => unauthorizedCalls += 1,
    );

    await expectLater(
      client.dio.get('/api/voucher-app/me'),
      throwsA(isA<DioException>()),
    );
    expect(storage.value, isNull);
    expect(unauthorizedCalls, 1);
  });

  test('does not clear token or trigger onUnauthorized on login 401', () async {
    final storage = _FakeTokenStorage()..value = 'existing-tok';
    var unauthorizedCalls = 0;
    final adapter = _FakeAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({'success': false, 'error': 'Invalid token'}),
        401,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    final client = ApiClient(
      baseUrl: 'https://remote.aranestech.com',
      tokenStorage: storage,
      adapter: adapter,
      onUnauthorized: () => unauthorizedCalls += 1,
    );

    await expectLater(
      client.dio.post('/api/mobile/auth/google', data: {'idToken': 'bad'}),
      throwsA(isA<DioException>()),
    );
    expect(storage.value, 'existing-tok');
    expect(unauthorizedCalls, 0);
  });

  test('saves X-Renewed-Token response header to TokenStorage', () async {
    final storage = _FakeTokenStorage()..value = 'old-tok';
    final adapter = _FakeAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({'success': true}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'x-renewed-token': ['renewed-tok-999'],
        },
      ),
    );
    final client = ApiClient(
      baseUrl: 'https://remote.aranestech.com',
      tokenStorage: storage,
      adapter: adapter,
    );

    await client.dio.get('/api/voucher-app/me');
    expect(storage.value, 'renewed-tok-999');
  });
}
