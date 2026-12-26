import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/token_storage.dart';
import '../../../main.dart';
import '../../history/presentation/history_controller.dart';
import '../../sales/presentation/sales_controller.dart';
import '../../voucher/presentation/voucher_controller.dart';
import '../data/auth_repository.dart';
import '../domain/operator_session.dart';

final authTokenStorageProvider = Provider<TokenStorage>(
  (ref) => ref.watch(tokenStorageProvider),
);

final authSessionCacheProvider = Provider<SessionCache>(
  (ref) => ref.watch(sessionCacheProvider),
);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return GoogleAuthRepository(
    apiClient: ref.watch(apiClientProvider),
    tokenStorage: ref.watch(authTokenStorageProvider),
    sessionCache: ref.watch(authSessionCacheProvider),
  );
});

class AuthState {
  const AuthState({
    this.isLoading = false,
    this.initialized = false,
    this.session,
    this.errorMessage,
  });

  final bool isLoading;
  final bool initialized;
  final OperatorSession? session;
  final String? errorMessage;

  AuthState copyWith({
    bool? isLoading,
    bool? initialized,
    OperatorSession? session,
    bool clearSession = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      initialized: initialized ?? this.initialized,
      session: clearSession ? null : (session ?? this.session),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    ref.listen<int>(unauthorizedSignalProvider, (prev, next) {
      if (prev != null && next != prev) {
        ref.read(authSessionCacheProvider).clear().catchError((_) {});
        state = const AuthState(
          initialized: true,
          errorMessage: 'Nag-expire ang session. Mag-sign in ulit.',
        );
      }
    });
    return const AuthState();
  }

  Future<void> restoreSession() async {
    state = state.copyWith(isLoading: true, clearError: true);
    OperatorSession? cachedSession;
    try {
      final token = await ref.read(authTokenStorageProvider).read();
      if (token == null || token.isEmpty) {
        state = const AuthState(initialized: true);
        return;
      }

      try {
        final cachedJson = await ref.read(authSessionCacheProvider).read();
        if (cachedJson != null) {
          cachedSession = OperatorSession.fromMeJson(cachedJson);
          state = AuthState(
            initialized: true,
            isLoading: true,
            session: cachedSession,
          );
        }
      } catch (_) {
        cachedSession = null;
      }

      final fresh = await ref.read(authRepositoryProvider).fetchMe();
      state = AuthState(initialized: true, session: fresh);
    } catch (e) {
      final msg = _cleanError(e);
      bool stillHasToken = false;
      try {
        final t = await ref.read(authTokenStorageProvider).read();
        stillHasToken = t != null && t.isNotEmpty;
      } catch (_) {
        stillHasToken = false;
      }
      final isDisabled = msg.toLowerCase().contains('disable');
      if (!stillHasToken || isDisabled) {
        await ref.read(authSessionCacheProvider).clear().catchError((_) {});
        state = AuthState(initialized: true, errorMessage: msg);
      } else if (cachedSession != null) {
        // Keep the operator logged in offline/during transient network glitches.
        state = AuthState(initialized: true, session: cachedSession);
      } else {
        state = AuthState(initialized: true, errorMessage: msg);
      }
    }
  }

  Future<void> signIn() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await ref.read(authRepositoryProvider).signInWithGoogle();
      state = AuthState(initialized: true, session: session);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        initialized: true,
        errorMessage: _cleanError(e),
      );
    }
  }

  Future<void> refreshSession() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await ref.read(authRepositoryProvider).fetchMe();
      state = AuthState(initialized: true, session: session);
    } catch (e) {
      final msg = _cleanError(e);
      final isDisabled = msg.toLowerCase().contains('disable');
      if (isDisabled) {
        await ref.read(authSessionCacheProvider).clear().catchError((_) {});
        state = AuthState(initialized: true, errorMessage: msg);
      } else {
        state = state.copyWith(isLoading: false, errorMessage: msg);
      }
    }
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    await ref.read(authSessionCacheProvider).clear().catchError((_) {});
    ref.invalidate(historyControllerProvider);
    ref.invalidate(salesControllerProvider);
    ref.invalidate(voucherControllerProvider);
    state = const AuthState(initialized: true);
  }

  String _cleanError(Object e) {
    final s = e.toString();
    return s.startsWith('Bad state: ') ? s.substring(11) : s;
  }
}
