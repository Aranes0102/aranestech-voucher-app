import 'package:aranestech_voucher/core/router/app_router.dart';
import 'package:aranestech_voucher/features/auth/domain/operator_session.dart';
import 'package:aranestech_voucher/features/auth/presentation/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MutableAuthController extends AuthController {
  @override
  AuthState build() => AuthState(initialized: true, session: _session(100));

  void setLoading(bool loading) => state = state.copyWith(isLoading: loading);
  void setIssued(double issued) => state = AuthState(
    initialized: true,
    session: _session(issued),
  );

  static OperatorSession _session(double issued) => OperatorSession.fromMeJson({
    'user': {'username': 'op1', 'fullName': 'Juan', 'email': 'j@x.com', 'role': 'viewer'},
    'eligibility': {
      'enabled': true,
      'frozen': false,
      'hasRouter': true,
      'routerCount': 1,
      'canMint': true,
      'lockReason': '',
    },
    'routers': [
      {'id': 'r1', 'name': 'Main', 'port': 18728, 'status': 'provisioned'},
    ],
    'credits': {'aktibo': true, 'kredito': 300, 'arawNatitira': 10, 'mungkahiPiso': 300},
    'sales': {'issuedPiso': issued},
    'limits': {},
  });
}

void main() {
  test('appRouterProvider keeps the same GoRouter instance across isLoading and sales refreshes', () {
    final container = ProviderContainer(
      overrides: [authControllerProvider.overrideWith(_MutableAuthController.new)],
    );
    addTearDown(container.dispose);

    final router1 = container.read(appRouterProvider);
    final ctrl = container.read(authControllerProvider.notifier) as _MutableAuthController;

    ctrl.setLoading(true);
    final router2 = container.read(appRouterProvider);
    ctrl.setIssued(250);
    final router3 = container.read(appRouterProvider);

    expect(identical(router1, router2), isTrue);
    expect(identical(router1, router3), isTrue);
  });
}
