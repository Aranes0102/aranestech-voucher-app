import 'package:aranestech_voucher/features/auth/domain/operator_session.dart';
import 'package:aranestech_voucher/features/auth/presentation/auth_controller.dart';
import 'package:aranestech_voucher/features/voucher/data/voucher_repository.dart';
import 'package:aranestech_voucher/features/voucher/domain/voucher_models.dart';
import 'package:aranestech_voucher/features/voucher/presentation/home_create_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthController extends AuthController {
  _StubAuthController(this._session);
  final OperatorSession _session;

  @override
  AuthState build() => AuthState(initialized: true, session: _session);
}

class _FakeVoucherRepo implements VoucherRepository {
  int? lastAmount;
  int? lastQuantity;

  @override
  Future<VoucherBatch> createVouchers({
    required int amountPiso,
    required int quantity,
    String note = '',
    String prefix = 'AT',
  }) async {
    lastAmount = amountPiso;
    lastQuantity = quantity;
    return VoucherBatch(
      batchId: 'BAT-1',
      createdAt: DateTime(2026, 12, 25),
      amountPiso: amountPiso,
      quantity: quantity,
      note: note,
      vouchers: [
        VoucherItem(
          id: 'v_1',
          code: 'AT-ABCD-EFGH',
          batchId: 'BAT-1',
          ownerUsername: 'opA',
          amountPiso: amountPiso,
          note: note,
          status: VoucherStatus.active,
          createdAt: DateTime(2026, 12, 25),
          expiresAt: DateTime(2027, 1, 24),
        ),
      ],
    );
  }

  @override
  Future<List<BatchSummary>> listBatches() async => const [];

  @override
  Future<List<VoucherItem>> listVouchers({String status = 'all', String? batchId}) async => const [];

  @override
  Future<BatchVoidResult> voidBatch(String batchId) async =>
      const BatchVoidResult(batchId: 'BAT-1', voidedCount: 0, skippedRedeemedCount: 0);

  @override
  Future<void> voidVoucher(String id) async {}
}

OperatorSession _session({int araw = 10}) => OperatorSession.fromMeJson({
  'user': {'username': 'opA', 'fullName': 'Alpha', 'email': 'a@x.com', 'role': 'viewer'},
  'eligibility': {
    'enabled': true,
    'frozen': false,
    'hasRouter': true,
    'routerCount': 1,
    'canMint': true,
    'lockReason': '',
  },
  'routers': [
    {'id': 'r1', 'name': 'MainRouter', 'port': 18728, 'status': 'provisioned'},
  ],
  'credits': {
    'aktibo': true,
    'kredito': 90,
    'arawNatitira': araw,
    'mungkahiPiso': 300,
    'topupUrl': 'https://remote.aranestech.com/vpn-dashboard.html',
  },
  'sales': {
    'issuedPiso': 150,
    'issuedCount': 3,
    'redeemedPiso': 100,
    'redeemedCount': 2,
    'spentPiso': 40,
    'spentCount': 1,
    'todayIssuedPiso': 50,
    'todayIssuedCount': 1,
  },
  'limits': {'minPiso': 5, 'maxPiso': 1000, 'maxBatchSize': 100, 'maxDailyVouchers': 500, 'expiryDays': 30},
});

void main() {
  testWidgets('shows quick chips, sales metrics, low-credits banner at <=3 days, and hides at >=4 days', (tester) async {
    final repo = _FakeVoucherRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session(araw: 3))),
          voucherRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: HomeCreateScreen()),
      ),
    );

    expect(find.text('₱10'), findsOneWidget);
    expect(find.text('₱20'), findsOneWidget);
    expect(find.text('₱50'), findsOneWidget);
    expect(find.text('₱100'), findsWidgets);
    expect(find.textContaining('3 araw na lang'), findsOneWidget);
    expect(find.text('₱150'), findsOneWidget);
    expect(find.text('₱100'), findsWidgets);
    expect(find.text('₱40'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('high-credits'),
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session(araw: 4))),
          voucherRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: HomeCreateScreen()),
      ),
    );
    expect(find.textContaining('araw na lang'), findsNothing);
  });

  testWidgets('validates denomination bounds and batch size bounds before calling repository', (tester) async {
    final repo = _FakeVoucherRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _StubAuthController(_session(araw: 10))),
          voucherRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: HomeCreateScreen()),
      ),
    );

    await tester.enterText(find.byKey(const Key('amountField')), '4');
    await tester.ensureVisible(find.byKey(const Key('generateBtn')));
    await tester.tap(find.byKey(const Key('generateBtn')));
    await tester.pump();
    expect(repo.lastAmount, isNull);
    expect(find.textContaining('₱5 hanggang ₱1000'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('amountField')), '1001');
    await tester.ensureVisible(find.byKey(const Key('generateBtn')));
    await tester.tap(find.byKey(const Key('generateBtn')));
    await tester.pump();
    expect(repo.lastAmount, isNull);

    await tester.enterText(find.byKey(const Key('amountField')), '20');
    await tester.tap(find.text('Batch'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('quantityField')), '101');
    await tester.ensureVisible(find.byKey(const Key('generateBtn')));
    await tester.tap(find.byKey(const Key('generateBtn')));
    await tester.pump();
    expect(repo.lastQuantity, isNull);
    expect(find.textContaining('1 hanggang 100'), findsOneWidget);
  });
}
