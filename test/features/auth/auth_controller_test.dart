import 'package:aranestech_voucher/core/storage/token_storage.dart';
import 'package:aranestech_voucher/features/auth/data/auth_repository.dart';
import 'package:aranestech_voucher/features/auth/domain/operator_session.dart';
import 'package:aranestech_voucher/features/auth/presentation/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemStorage implements TokenStorage {
  String? token;
  @override
  Future<void> clear() async => token = null;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> save(String t) async => token = t;
}

class _FakeAuthRepo implements AuthRepository {
  _FakeAuthRepo(this.sessionFactory);
  OperatorSession Function() sessionFactory;
  bool signedIn = false;
  var signOutCalls = 0;

  @override
  Future<OperatorSession> fetchMe() async => sessionFactory();

  @override
  Future<OperatorSession> signInWithGoogle() async {
    signedIn = true;
    return sessionFactory();
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
    signOutCalls += 1;
  }
}

Map<String, dynamic> _meJson({
  bool enabled = true,
  bool frozen = false,
  bool hasRouter = true,
  bool creditsActive = true,
  int araw = 10,
}) => {
  'user': {
    'username': 'owner1',
    'fullName': 'Juan Owner',
    'email': 'juan@example.com',
    'role': 'viewer',
  },
  'eligibility': {
    'enabled': enabled,
    'frozen': frozen,
    'hasRouter': hasRouter,
    'routerCount': hasRouter ? 1 : 0,
    'canMint': enabled && !frozen && hasRouter && creditsActive,
    'lockReason': frozen
        ? 'frozen'
        : (!enabled
            ? 'pending_approval'
            : (!hasRouter ? 'no_router' : (!creditsActive ? 'credits_expired' : ''))),
  },
  'routers': hasRouter
      ? [
          {'id': 'r1', 'name': 'MainRouter', 'port': 18728, 'status': 'provisioned'},
        ]
      : [],
  'credits': {
    'aktibo': creditsActive,
    'kredito': creditsActive ? 300 : 0,
    'arawNatitira': araw,
    'mungkahiPiso': 300,
    'topupUrl': 'https://remote.aranestech.com/vpn-dashboard.html',
  },
  'sales': {
    'issuedPiso': 100,
    'issuedCount': 2,
    'redeemedPiso': 50,
    'redeemedCount': 1,
    'spentPiso': 20,
    'spentCount': 1,
    'todayIssuedPiso': 50,
    'todayIssuedCount': 1,
  },
  'limits': {
    'minPiso': 5,
    'maxPiso': 1000,
    'maxBatchSize': 100,
    'maxDailyVouchers': 500,
    'expiryDays': 30,
  },
};

void main() {
  test('maps /api/voucher-app/me JSON to all 5 EligibilityStatus states', () {
    expect(
      OperatorSession.fromMeJson(_meJson(frozen: true)).status,
      EligibilityStatus.frozen,
    );
    expect(
      OperatorSession.fromMeJson(_meJson(enabled: false)).status,
      EligibilityStatus.pendingApproval,
    );
    expect(
      OperatorSession.fromMeJson(_meJson(hasRouter: false)).status,
      EligibilityStatus.noRouter,
    );
    expect(
      OperatorSession.fromMeJson(_meJson(creditsActive: false, araw: 0)).status,
      EligibilityStatus.creditsExpired,
    );
    expect(
      OperatorSession.fromMeJson(_meJson()).status,
      EligibilityStatus.ready,
    );
  });

  test('signIn loads session and signOut clears state and token', () async {
    final storage = _MemStorage()..token = 'tok';
    final repo = _FakeAuthRepo(() => OperatorSession.fromMeJson(_meJson()));
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        authTokenStorageProvider.overrideWithValue(storage),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signIn();
    expect(container.read(authControllerProvider).session?.status, EligibilityStatus.ready);

    await container.read(authControllerProvider.notifier).signOut();
    expect(container.read(authControllerProvider).session, isNull);
    expect(repo.signOutCalls, 1);
  });
}
