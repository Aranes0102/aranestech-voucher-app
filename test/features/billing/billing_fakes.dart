import 'dart:convert';
import 'dart:typed_data';

import 'package:aranestech_voucher/features/billing/data/billing_repository.dart';
import 'package:aranestech_voucher/features/billing/domain/billing_models.dart';

/// 1x1 PNG.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Map<String, dynamic> billingJson({
  int balance = 420,
  bool active = true,
  int? daysLeft = 35,
  bool enabled = true,
  List<Map<String, dynamic>> orders = const [],
}) => {
  'credits': {
    'balance': balance,
    'active': active,
    'perDay': 12,
    'routers': 2,
    'daysLeft': daysLeft,
    'lowDays': 3,
  },
  'topup': {
    'enabled': enabled,
    'minPiso': 20,
    'maxPiso': 5000,
    'suggestedPiso': 40,
    'tiers': [
      {'piso': 20, 'credits': 200, 'rate': 10},
      {'piso': 50, 'credits': 600, 'rate': 12},
      {'piso': 100, 'credits': 1500, 'rate': 15},
    ],
  },
  'ledger': [
    {
      'date': '2026-12-28',
      'type': 'kaltas',
      'credits': -12,
      'balance': 420,
      'routers': 2,
      'days': 1,
    },
    {
      'date': '2026-12-27',
      'type': 'topup',
      'credits': 600,
      'balance': 432,
      'piso': 50,
    },
  ],
  'orders': orders,
};

Map<String, dynamic> orderJson(
  String status, {
  String id = 'qr_1',
  int piso = 50,
  int credits = 600,
  Duration left = const Duration(hours: 20),
  String reason = '',
}) => {
  'id': id,
  'piso': piso,
  'credits': credits,
  'status': status,
  'createdAt': DateTime.now().toUtc().toIso8601String(),
  'expiresAt': DateTime.now().add(left).toUtc().toIso8601String(),
  'reason': reason,
};

class FakeBillingRepo implements BillingRepository {
  FakeBillingRepo([Map<String, dynamic>? json]) : json = json ?? billingJson();

  Map<String, dynamic> json;
  BillingException? fetchError;
  BillingException? submitError;
  PaymentStatus submitResult = PaymentStatus.accepted;
  final created = <int>[];
  final submitted = <(String, String, int)>[];

  @override
  Future<BillingData> fetchBilling() async {
    if (fetchError != null) throw fetchError!;
    return BillingData.fromJson(json);
  }

  @override
  Future<GcashQr> fetchQr() async => GcashQr(
    number: '09170000000',
    name: 'TEST SHOP',
    qrDataUrl: 'data:image/png;base64,${base64Encode(tinyPng)}',
  );

  @override
  Future<TopupOrder> createOrder(int piso) async {
    created.add(piso);
    return TopupOrder.fromJson(
      orderJson('awaiting_receipt', id: 'qr_new', piso: piso),
    );
  }

  @override
  Future<PaymentStatus> submitReceipt({
    required String orderId,
    required String last4Ref,
    required Uint8List receipt,
  }) async {
    submitted.add((orderId, last4Ref, receipt.length));
    if (submitError != null) throw submitError!;
    return submitResult;
  }
}
