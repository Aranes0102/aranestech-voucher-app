import 'package:aranestech_voucher/features/voucher/domain/voucher_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('VoucherItem builds exact QR payload URL and maps status', () {
    final v = VoucherItem.fromJson({
      'id': 'v_1',
      'code': 'AT-AB23-CD45',
      'batchId': 'BAT-1',
      'ownerUsername': 'opA',
      'amountPiso': 50,
      'note': 'Counter',
      'status': 'active',
      'createdAt': '2026-12-25T10:00:00.000Z',
      'expiresAt': '2027-01-24T10:00:00.000Z',
    });

    expect(v.qrPayload, 'https://aranestech.com/suki-dashboard.html?voucher=AT-AB23-CD45');
    expect(v.status, VoucherStatus.active);
    expect(v.amountPiso, 50);
  });

  test('VoucherBatch parses batch create response', () {
    final b = VoucherBatch.fromCreateJson({
      'batchId': 'BAT-9',
      'createdAt': '2026-12-25T10:00:00.000Z',
      'amountPiso': 20,
      'quantity': 2,
      'note': 'Promo',
      'vouchers': [
        {
          'id': 'v_1',
          'code': 'AT-2222-3333',
          'batchId': 'BAT-9',
          'ownerUsername': 'opA',
          'amountPiso': 20,
          'status': 'active',
          'createdAt': '2026-12-25T10:00:00.000Z',
          'expiresAt': '2027-01-24T10:00:00.000Z',
        },
        {
          'id': 'v_2',
          'code': 'AT-4444-5555',
          'batchId': 'BAT-9',
          'ownerUsername': 'opA',
          'amountPiso': 20,
          'status': 'active',
          'createdAt': '2026-12-25T10:00:00.000Z',
          'expiresAt': '2027-01-24T10:00:00.000Z',
        },
      ],
    });

    expect(b.batchId, 'BAT-9');
    expect(b.vouchers.length, 2);
  });
}
