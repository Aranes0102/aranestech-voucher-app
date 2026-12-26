import 'package:aranestech_voucher/features/sales/data/sales_repository.dart';
import 'package:aranestech_voucher/features/sales/domain/sales_models.dart';
import 'package:aranestech_voucher/features/sales/presentation/sales_chart_widget.dart';
import 'package:aranestech_voucher/features/sales/presentation/sales_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSalesRepo implements SalesRepository {
  int? lastCashoutAmt;
  String? lastVerifyOtp;

  @override
  Future<SalesAnalyticsData> fetchAnalytics({
    required SalesPeriod period,
    String? routerId,
  }) async {
    return SalesAnalyticsData.fromJson({
      'period': {'name': period.apiValue, 'label': 'Dec 2026'},
      'totals': {
        'totalAmount': 330,
        'coinsAmount': 60,
        'coinsCount': 2,
        'gcashAmount': 250,
        'gcashCount': 2,
        'voucherAmount': 20,
        'voucherCount': 1,
      },
      'series': {
        'granularity': 'day',
        'labels': ['Dec 25', 'Dec 26'],
        'coins': [10, 50],
        'gcash': [100, 150],
        'voucher': [0, 20],
      },
      'routers': [
        {
          'routerId': 'r1',
          'routerLabel': 'IrigaMT',
          'coinsAmount': 60,
          'coinsCount': 2,
          'gcashAmount': 250,
          'gcashCount': 2,
          'voucherAmount': 20,
          'voucherCount': 1,
          'redeemedCount': 2,
          'totalAmount': 330,
        },
      ],
      'voucherOverview': {
        'issuedPiso': 100,
        'redeemedPiso': 40,
        'spentPiso': 20,
      },
      'gcashSummary': {
        'incoming': 50,
        'withdrawable': 250,
        'pending': 0,
        'mayPin': true,
        'gcashNumber': '09171234567',
        'gcashName': 'Juan Owner',
        'mayEmail': true,
        'minCashout': 100,
        'cashoutFee': 15,
      },
      'recent': {'coins': [], 'gcash': [], 'voucher': []},
    });
  }

  @override
  Future<String> requestPinOtp() async => '***@example.com';

  @override
  Future<void> setGcashPin({required String code, required String pin}) async {}

  @override
  Future<CashoutRequestChallenge> requestCashout({
    required int amountPiso,
    required String pin,
    required String gcashNumber,
    required String gcashName,
  }) async {
    lastCashoutAmt = amountPiso;
    return CashoutRequestChallenge(
      email: '***@example.com',
      hiningi: amountPiso,
      bayad: 15,
      matatanggap: amountPiso - 15,
    );
  }

  @override
  Future<int> verifyCashout({required String code}) async {
    lastVerifyOtp = code;
    return (lastCashoutAmt ?? 100) - 15;
  }
}

void main() {
  testWidgets('SalesScreen renders Overview, Coins, GCash Cash Out flow, and Voucher per-router breakdown', (tester) async {
    tester.view.physicalSize = const Size(500, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repo = _FakeSalesRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [salesRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: SalesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Overview tab
    expect(find.text('₱330'), findsWidgets);
    expect(find.text('IrigaMT'), findsWidgets);
    expect(find.byType(SalesChartWidget), findsOneWidget);

    final seg = find.byType(SegmentedButton<SalesSubTab>);

    // Switch to Voucher sub-tab
    await tester.tap(find.descendant(of: seg, matching: find.text('Voucher')));
    await tester.pumpAndSettle();
    expect(find.text('Voucher per Router (Redeem & Spend)'), findsOneWidget);
    expect(find.textContaining('2 redeemed'), findsOneWidget);

    // Switch to Coins sub-tab
    await tester.tap(find.descendant(of: seg, matching: find.text('Coins')));
    await tester.pumpAndSettle();
    expect(find.text('Ranking per Router'), findsOneWidget);

    // Switch to GCash sub-tab and complete 2-step cashout
    await tester.tap(find.descendant(of: seg, matching: find.text('GCash')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('requestCashoutBtn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('requestCashoutBtn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cashoutAmountField')), '200');
    await tester.enterText(find.byKey(const Key('cashoutPinField')), '123456');
    await tester.tap(find.byKey(const Key('cashoutSubmitBtn')));
    await tester.pumpAndSettle();

    expect(repo.lastCashoutAmt, 200);
    expect(find.text('Verify Email OTP'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cashoutOtpField')), '654321');
    await tester.tap(find.byKey(const Key('cashoutVerifyBtn')));
    await tester.pumpAndSettle();
    expect(repo.lastVerifyOtp, '654321');
  });
}
