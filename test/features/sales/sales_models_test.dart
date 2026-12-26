import 'package:aranestech_voucher/features/sales/domain/sales_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SalesAnalyticsData parses totals, series, routers, gcashSummary, and recent logs', () {
    final data = SalesAnalyticsData.fromJson({
      'period': {'name': 'month', 'label': 'Dec 2026'},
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
        'coins': [0, 60],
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
          'redeemedCount': 3,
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
      'recent': {
        'coins': [
          {'timestamp': '2026-12-26T02:00:00Z', 'amount': 10, 'vendoName': 'V1', 'routerLabel': 'IrigaMT'},
        ],
        'gcash': [
          {'at': '2026-12-26T03:00:00Z', 'hiningi': 100, 'uri': 'cashout', 'status': 'hinihintay'},
        ],
        'voucher': [
          {'timestamp': '2026-12-26T04:00:00Z', 'amount': 20, 'vendoName': 'Voucher', 'routerLabel': 'IrigaMT'},
        ],
      },
    });

    expect(data.totals.totalAmount, 330);
    expect(data.series.hasAnyValue, isTrue);
    expect(data.routers.single.routerLabel, 'IrigaMT');
    expect(data.routers.single.redeemedCount, 3);
    expect(data.gcashSummary.canRequestCashout, isTrue);
    expect(data.recentCoins.length, 1);
    expect(data.recentGcash.single.isCashout, isTrue);
    expect(data.recentVoucher.single.amount, 20);
  });
}
