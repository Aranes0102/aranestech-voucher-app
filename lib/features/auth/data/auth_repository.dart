import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/operator_session.dart';

abstract class AuthRepository {
  Future<OperatorSession> signInWithGoogle();
  Future<OperatorSession> fetchMe();
  Future<void> signOut();
}

class GoogleAuthRepository implements AuthRepository {
  GoogleAuthRepository({
    required this._apiClient,
    required this._tokenStorage,
    this._sessionCache,
    this._serverClientId = AppConfig.googleServerClientId,
  });

  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;
  final SessionCache? _sessionCache;
  final String _serverClientId;
  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: _serverClientId.isNotEmpty ? _serverClientId : null,
    );
    _initialized = true;
  }

  @override
  Future<OperatorSession> signInWithGoogle() async {
    await _ensureInitialized();
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw StateError(
        'Walang Google ID token. Siguraduhing tama ang GOOGLE_SERVER_CLIENT_ID.',
      );
    }

    try {
      final res = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/mobile/auth/google',
        data: {'idToken': idToken},
      );
      final body = res.data ?? const {};
      final data = (body['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      final token = data['token']?.toString() ?? '';
      if (token.isEmpty) {
        throw StateError(
          body['error']?.toString() ?? 'Walang natanggap na login token.',
        );
      }
      await _tokenStorage.save(token);
      return await fetchMe();
    } on DioException catch (e) {
      final msg =
          (e.response?.data is Map ? (e.response!.data as Map)['error'] : null)
              ?.toString() ??
          e.message ??
          'Nabigo ang pag-sign in.';
      throw StateError(msg);
    }
  }

  @override
  Future<OperatorSession> fetchMe() async {
    try {
      final res = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/voucher-app/me',
      );
      final body = res.data ?? const {};
      final data = (body['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      final session = OperatorSession.fromMeJson(data);
      try {
        await _sessionCache?.save(data);
      } catch (_) {
        // Storage failures must not break authentication.
      }
      return session;
    } on DioException catch (e) {
      final msg =
          (e.response?.data is Map ? (e.response!.data as Map)['error'] : null)
              ?.toString() ??
          e.message ??
          'Hindi maabot ang server.';
      throw StateError(msg);
    }
  }

  @override
  Future<void> signOut() async {
    await _tokenStorage.clear();
    try {
      await _sessionCache?.clear();
    } catch (_) {}
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Safe fallback when plugin is unavailable or already signed out.
    }
  }
}
