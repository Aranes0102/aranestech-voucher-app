import 'dart:typed_data';

import 'package:aranestech_voucher/core/router/app_router.dart';
import 'package:aranestech_voucher/features/auth/domain/operator_session.dart';
import 'package:aranestech_voucher/features/auth/presentation/auth_controller.dart';
import 'package:aranestech_voucher/features/billing/data/billing_repository.dart';
import 'package:aranestech_voucher/features/billing/data/device_images.dart';
import 'package:aranestech_voucher/features/billing/domain/billing_models.dart';
import 'package:aranestech_voucher/features/billing/presentation/billing_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'billing_fakes.dart';

OperatorSession _session({required bool active, bool frozen = false}) =>
    OperatorSession.fromMeJson({
      'user': {'username': 'opA'},
      'eligibility': {'enabled': true, 'frozen': frozen, 'hasRouter': true},
      'credits': {'aktibo': active, 'kredito': active ? 600 : 0},
    });

class _Auth extends AuthController {
  _Auth(this.current, {this.afterRefresh});
  final OperatorSession current;
  final OperatorSession? afterRefresh;
  int refreshes = 0;

  @override
  AuthState build() => AuthState(initialized: true, session: current);

  @override
  Future<void> refreshSession() async {
    refreshes += 1;
    state = AuthState(initialized: true, session: afterRefresh ?? current);
  }
}

void _phone(WidgetTester tester, {Size size = const Size(400, 1600)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _open(
  WidgetTester tester,
  FakeBillingRepo repo, {
  Uint8List? receipt,
  Future<void> Function(Uint8List)? save,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        billingRepositoryProvider.overrideWithValue(repo),
        receiptPickerProvider.overrideWithValue(() async => receipt),
        saveToGalleryProvider.overrideWithValue(save ?? (_) async {}),
      ],
      child: MaterialApp(
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const BillingScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _submitReceipt(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('pickReceiptBtn')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('last4Field')), '1234');
  await tester.tap(find.byKey(const Key('submitReceiptBtn')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows balance, days left and a filterable ledger', (t) async {
    _phone(t);
    await _open(t, FakeBillingRepo());
    expect(find.text('420'), findsOneWidget);
    expect(find.text('12 credits per day for 2 routers'), findsOneWidget);
    expect(find.text('About 35 days left'), findsOneWidget);
    expect(find.text('Daily use'), findsOneWidget);
    expect(find.text('Top-up ₱50'), findsOneWidget);

    await t.tap(find.widgetWithText(ChoiceChip, 'Top-ups'));
    await t.pumpAndSettle();
    expect(find.text('Daily use'), findsNothing);
    expect(find.text('+600'), findsOneWidget);

    await t.tap(find.widgetWithText(ChoiceChip, 'Used'));
    await t.pumpAndSettle();
    expect(find.text('Daily use'), findsOneWidget);
    expect(find.text('Top-up ₱50'), findsNothing);
  });

  testWidgets('amount outside the limits cannot be paid', (t) async {
    _phone(t);
    final repo = FakeBillingRepo();
    await _open(t, repo);
    final field = find.byKey(const Key('topupAmountField'));
    for (final bad in ['', '19', '5001']) {
      await t.enterText(field, bad);
      await t.pump();
      await t.tap(find.byKey(const Key('payBtn')));
      await t.pumpAndSettle();
    }
    expect(find.text('Enter ₱20 to ₱5,000.'), findsOneWidget);
    expect(repo.created, isEmpty);

    await t.enterText(field, '100');
    await t.pump();
    expect(find.text('You get 1,500 credits, about 125 days.'), findsOneWidget);
  });

  testWidgets('pays, sends the receipt and shows it was accepted', (t) async {
    _phone(t);
    final repo = FakeBillingRepo();
    Uint8List? saved;
    await _open(t, repo, receipt: tinyPng, save: (b) async => saved = b);
    await t.tap(find.widgetWithText(ChoiceChip, '₱50 = 600'));
    await t.pump();
    await t.tap(find.byKey(const Key('payBtn')));
    await t.pumpAndSettle();
    expect(repo.created, [50]);
    expect(find.text('Pay ₱50'), findsOneWidget);
    expect(find.textContaining('09170000000'), findsOneWidget);

    await t.tap(find.byKey(const Key('saveQrBtn')));
    await t.pumpAndSettle();
    expect(saved, tinyPng);

    await t.tap(find.byKey(const Key('submitReceiptBtn')));
    await t.pumpAndSettle();
    expect(find.text('Add your GCash receipt first.'), findsOneWidget);
    expect(repo.submitted, isEmpty);

    await _submitReceipt(t);
    expect(repo.submitted, [('qr_new', '1234', tinyPng.length)]);
    expect(find.text('Payment accepted'), findsOneWidget);

    repo.json = billingJson(balance: 1020);
    await t.tap(find.text('Back to Billing'));
    await t.pumpAndSettle();
    expect(find.text('1,020'), findsOneWidget);
  });

  testWidgets('manual review never claims credits were added', (t) async {
    _phone(t);
    final repo = FakeBillingRepo()..submitResult = PaymentStatus.checking;
    await _open(t, repo, receipt: tinyPng);
    await t.tap(find.byKey(const Key('payBtn')));
    await t.pumpAndSettle();
    await _submitReceipt(t);
    expect(find.text('Receipt received'), findsOneWidget);
    expect(find.text('Payment accepted'), findsNothing);
  });

  testWidgets('lost connection checks the real status before saying anything', (
    t,
  ) async {
    _phone(t);
    final repo = FakeBillingRepo()
      ..submitError = const BillingException('lost', outcomeUnknown: true);
    await _open(t, repo, receipt: tinyPng);
    await t.tap(find.byKey(const Key('payBtn')));
    await t.pumpAndSettle();
    await _submitReceipt(t);
    expect(find.textContaining('Do not pay again'), findsOneWidget);

    repo.json = billingJson(orders: [orderJson('verified', id: 'qr_new')]);
    await t.tap(find.byKey(const Key('submitReceiptBtn')));
    await t.pumpAndSettle();
    expect(find.text('Payment accepted'), findsOneWidget);
  });

  testWidgets('image over 5 MB is refused before sending', (t) async {
    _phone(t);
    final repo = FakeBillingRepo();
    await _open(t, repo, receipt: Uint8List(5 * 1024 * 1024 + 1));
    await t.tap(find.byKey(const Key('payBtn')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pickReceiptBtn')));
    await t.pumpAndSettle();
    expect(find.textContaining('over 5 MB'), findsOneWidget);
  });

  testWidgets('unfinished payment continues instead of making another', (
    t,
  ) async {
    _phone(t);
    final repo = FakeBillingRepo(
      billingJson(
        orders: [
          orderJson('awaiting_receipt'),
          orderJson('pending_verification', id: 'qr_2'),
          orderJson('rejected', id: 'qr_3', reason: 'Wrong amount'),
          orderJson('expired', id: 'qr_4', piso: 777),
        ],
      ),
    );
    await _open(t, repo, receipt: tinyPng);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Not accepted: Wrong amount'), findsOneWidget);
    expect(find.textContaining('₱777'), findsNothing);

    await t.tap(find.widgetWithText(ChoiceChip, '₱50 = 600'));
    await t.pump();
    await t.tap(find.byKey(const Key('payBtn')));
    await t.pumpAndSettle();
    expect(repo.created, isEmpty);
    await _submitReceipt(t);
    expect(repo.submitted.single.$1, 'qr_1');
  });

  testWidgets('load error offers a retry; closed top-up hides Pay', (t) async {
    _phone(t);
    final repo = FakeBillingRepo(billingJson(enabled: false))
      ..fetchError = const BillingException('No internet');
    await _open(t, repo);
    expect(find.text('No internet'), findsOneWidget);
    repo.fetchError = null;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.textContaining('Top-up is closed'), findsOneWidget);
    expect(find.byKey(const Key('payBtn')), findsNothing);
  });

  testWidgets('fits a small phone with large text', (t) async {
    _phone(t, size: const Size(320, 640));
    final repo = FakeBillingRepo(
      billingJson(orders: [orderJson('awaiting_receipt')]),
    );
    await _open(t, repo, receipt: tinyPng, textScale: 1.5);
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.text('Continue'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('Pay ₱50'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  group('router', () {
    Future<_Auth> start(
      WidgetTester t,
      FakeBillingRepo repo,
      _Auth auth,
    ) async {
      _phone(t);
      final c = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => auth),
          billingRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(c.dispose);
      final router = c.read(appRouterProvider);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await t.pumpAndSettle();
      return auth;
    }

    testWidgets('out of credits: gate opens Billing, then unlocks', (t) async {
      final repo = FakeBillingRepo(
        billingJson(balance: 0, active: false, daysLeft: 0),
      );
      final auth = await start(
        t,
        repo,
        _Auth(_session(active: false), afterRefresh: _session(active: true)),
      );
      await t.tap(find.text('Top Up Credits'));
      await t.pumpAndSettle();
      expect(find.text('Out of credits'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(auth.refreshes, 0);

      repo.json = billingJson(balance: 600);
      await t.drag(find.byType(CustomScrollView), const Offset(0, 400));
      await t.pumpAndSettle();
      expect(auth.refreshes, 1);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('600'), findsOneWidget);
    });

    testWidgets('a frozen account cannot reach Billing', (t) async {
      final auth = _Auth(_session(active: false, frozen: true));
      await start(t, FakeBillingRepo(), auth);
      final ctx = t.element(find.text('Account Frozen'));
      ProviderScope.containerOf(ctx)
          .read(appRouterProvider)
          .go('/gate/billing');
      await t.pumpAndSettle();
      expect(find.text('Account Frozen'), findsOneWidget);
      expect(find.byType(BillingScreen), findsNothing);
    });

    testWidgets('Billing tab opens from the bottom bar', (t) async {
      await start(t, FakeBillingRepo(), _Auth(_session(active: true)));
      await t.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Billing'),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Ledger'), findsOneWidget);
    });
  });
}
