import 'dart:convert';

import 'package:aranestech_voucher/features/printing/escpos_pt210_driver.dart';
import 'package:aranestech_voucher/features/voucher/domain/voucher_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buildReceiptBytes includes ESC/POS init, voucher code ASCII, QR payload, and feed bytes', () async {
    final v = VoucherItem(
      id: 'v_pt',
      code: 'AT-XY23-ZW45',
      batchId: 'BAT-PT',
      ownerUsername: 'opA',
      amountPiso: 50,
      status: VoucherStatus.active,
      createdAt: DateTime(2026, 12, 25),
      expiresAt: DateTime(2027, 1, 24),
    );
    final bytes = await EscPosPt210Driver.buildReceiptBytes(
      v,
      shopName: 'AranesTech WiFi',
    );
    final rawLatin = latin1.decode(bytes);
    expect(bytes[0], 0x1B);
    expect(bytes[1], 0x40);
    expect(rawLatin.contains('AT-XY23-ZW45'), isTrue);
    expect(rawLatin.contains(v.qrPayload), isTrue);
    expect(bytes.length, greaterThan(40));
  });
}
