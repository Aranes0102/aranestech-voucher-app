import 'dart:typed_data';

import 'package:aranestech_voucher/features/printing/funprint_ble_driver.dart';
import 'package:aranestech_voucher/features/printing/printer_models.dart';
import 'package:aranestech_voucher/features/printing/voucher_template.dart';
import 'package:aranestech_voucher/features/voucher/domain/voucher_models.dart';
import 'package:flutter_test/flutter_test.dart';

VoucherItem _sampleVoucher() => VoucherItem(
  id: 'v_fp',
  code: 'AT-123456',
  batchId: 'BAT-FP',
  ownerUsername: 'opA',
  amountPiso: 1000,
  status: VoucherStatus.active,
  createdAt: DateTime(2026, 12, 25),
  expiresAt: DateTime(2027, 1, 24),
);

void main() {
  test('renderVoucherBitmap384 stays strictly 384px wide (48 bytes/row) with long shop name and ₱1,000', () {
    final bmp = FunPrintBleDriver.renderVoucherBitmap384(
      _sampleVoucher(),
      shopName: 'Super Ultra Mega Long AranesTech PisoWiFi Hub Branch #999',
    );
    expect(bmp.widthPx, 384);
    expect(bmp.bytesPerRow, 48);
    expect(bmp.monoBytes.length, bmp.heightPx * 48);
    expect(bmp.heightPx, greaterThan(100));
  });

  test('gb01Mx06 packets start with 0x51 0x78 and valid CRC8', () {
    final bmp = FunPrintBleDriver.renderVoucherBitmap384(
      _sampleVoucher(),
      shopName: 'AranesTech',
    );
    final packets = FunPrintBleDriver.encodePackets(
      bmp.monoBytes,
      bmp.heightPx,
      FunPrintProtocolVariant.gb01Mx06,
    );
    expect(packets, isNotEmpty);
    for (final p in packets) {
      expect(p[0], 0x51);
      expect(p[1], 0x78);
      final len = p[4] | (p[5] << 8);
      final payload = p.sublist(6, 6 + len);
      expect(p[6 + len], FunPrintBleDriver.crc8(payload));
      expect(p.last, 0xFF);
    }
  });

  test('mxw01 packets start with 0x22 0x21', () {
    final bmp = FunPrintBleDriver.renderVoucherBitmap384(
      _sampleVoucher(),
      shopName: 'AranesTech',
    );
    final packets = FunPrintBleDriver.encodePackets(
      bmp.monoBytes,
      bmp.heightPx,
      FunPrintProtocolVariant.mxw01,
    );
    expect(packets, isNotEmpty);
    expect(packets.first[0], 0x22);
    expect(packets.first[1], 0x21);
  });

  test('Tipid Papel bitmap is strictly 384px wide and much shorter than Default', () {
    final defBmp = FunPrintBleDriver.renderVoucherBitmap384(
      _sampleVoucher(),
      template: VoucherTemplateConfig.forPreset(VoucherPreset.defaultFull),
    );
    final tipidCfg = VoucherTemplateConfig.forPreset(VoucherPreset.tipidPapel);
    final tipidBmp = FunPrintBleDriver.renderVoucherBitmap384(
      _sampleVoucher(),
      template: tipidCfg,
    );
    expect(tipidBmp.widthPx, 384);
    expect(tipidBmp.bytesPerRow, 48);
    expect(tipidBmp.monoBytes.length, tipidBmp.heightPx * 48);
    expect(tipidBmp.heightPx, lessThan(180));
    expect(defBmp.heightPx, greaterThan(300));
    expect(tipidBmp.heightPx, lessThan(defBmp.heightPx));

    final packets = FunPrintBleDriver.encodePackets(
      tipidBmp.monoBytes,
      tipidBmp.heightPx,
      FunPrintProtocolVariant.gb01Mx06,
      feedDots: tipidCfg.funPrintFeedDots,
    );
    expect(packets.last[6], 0x20);
  });

  test('chunkFrame splits 56-byte frame into <=20-byte chunks preserving all bytes', () {
    final frame = Uint8List.fromList(List.generate(56, (i) => i));
    final chunks = FunPrintBleDriver.chunkFrame(frame, 20);
    expect(chunks.length, 3);
    expect(chunks.every((c) => c.length <= 20), isTrue);
    expect(chunks.expand((c) => c).toList(), frame.toList());
  });
}
