import 'dart:convert';

import 'package:aranestech_voucher/features/printing/escpos_pt210_driver.dart';
import 'package:aranestech_voucher/features/printing/voucher_template.dart';
import 'package:aranestech_voucher/features/voucher/domain/voucher_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buildReceiptBytes includes ESC/POS init, voucher code ASCII, QR payload, and Wallet footer by default', () async {
    final v = VoucherItem(
      id: 'v_pt',
      code: 'AT-123456',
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
    expect(rawLatin.contains('AT-123456'), isTrue);
    expect(rawLatin.contains(v.qrPayload), isTrue);
    expect(rawLatin.contains('Redeem sa AranesTech Wallet'), isTrue);
    expect(rawLatin.contains('Pitaka'), isFalse);
    expect(bytes.length, greaterThan(40));
  });

  test('Tipid Papel omits QR and shop name and produces fewer bytes than Default', () async {
    final v = VoucherItem(
      id: 'v_pt2',
      code: 'JP-654321',
      batchId: 'BAT-PT',
      ownerUsername: 'opA',
      amountPiso: 20,
      status: VoucherStatus.active,
      createdAt: DateTime(2026, 12, 25),
      expiresAt: DateTime(2027, 1, 24),
    );
    final defaultBytes = await EscPosPt210Driver.buildReceiptBytes(
      v,
      template: VoucherTemplateConfig.forPreset(
        VoucherPreset.defaultFull,
        shopName: 'Juan WiFi',
      ),
    );
    final tipidBytes = await EscPosPt210Driver.buildReceiptBytes(
      v,
      template: VoucherTemplateConfig.forPreset(
        VoucherPreset.tipidPapel,
        shopName: 'Juan WiFi',
      ),
    );
    final rawTipid = latin1.decode(tipidBytes);
    expect(rawTipid.contains('JP-654321'), isTrue);
    expect(rawTipid.contains(v.qrPayload), isFalse);
    expect(rawTipid.contains('Juan WiFi'), isFalse);
    expect(tipidBytes.length, lessThan(defaultBytes.length));
  });
}
