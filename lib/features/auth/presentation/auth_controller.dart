import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/token_storage.dart';
import '../../../main.dart';
import '../../history/presentation/history_controller.dart';
import '../../voucher/presentation/voucher_controller.dart';
import '../data/auth_repository.dart';
import '../domain/operator_session.dart';

final authTokenStorageProvider = Provider<TokenStorage>(
  (ref) => ref.watch(tokenStorageProvider),
);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return GoogleAuthRepository(
    apiClient: ref.watch(apiClientProvider),
    tokenStorage: ref.watch(authTokenStorageProvider),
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
    try {
      final token = await ref.read(authTokenStorageProvider).read();
      if (token == null || token.isEmpty) {
        state = const AuthState(initialized: true);
        return;
      }
      final session = await ref.read(authRepositoryProvider).fetchMe();
      state = AuthState(initialized: true, session: session);
    } catch (e) {
      state = AuthState(initialized: true, errorMessage: _cleanError(e));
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
      state = isDisabled
          ? AuthState(initialized: true, errorMessage: msg)
          : state.copyWith(isLoading: false, errorMessage: msg);
    }
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    ref.invalidate(historyControllerProvider);
    ref.invalidate(voucherControllerProvider);
    state = const AuthState(initialized: true);
  }

  String _cleanError(Object e) {
    final s = e.toString();
    return s.startsWith('Bad state: ') ? s.substring(11) : s;
  }
}
