import 'dart:typed_data';

import 'package:aranestech_voucher/features/printing/bond_pdf_generator.dart';
import 'package:aranestech_voucher/features/printing/voucher_template.dart';
import 'package:aranestech_voucher/features/voucher/domain/voucher_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

List<VoucherItem> _makeVouchers(int count) => List.generate(
  count,
  (i) => VoucherItem(
    id: 'v_$i',
    code: 'AT-${(2000 + i).toString().padLeft(4, '2')}-ABCD',
    batchId: 'BAT-PDF',
    ownerUsername: 'opA',
    amountPiso: 50,
    status: VoucherStatus.active,
    createdAt: DateTime(2026, 12, 25),
    expiresAt: DateTime(2027, 1, 24),
  ),
);

int _countPdfPages(Uint8List bytes) {
  final text = String.fromCharCodes(bytes);
  return RegExp(r'/Type\s*/Page\b(?!s)').allMatches(text).length;
}

void main() {
  test('1 voucher builds valid 1-page PDF', () async {
    final bytes = await BondPdfGenerator.buildBatchPdf(
      _makeVouchers(1),
      shopName: 'AranesTech WiFi',
      format: PdfPageFormat.a4,
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(_countPdfPages(bytes), 1);
  });

  test('100 vouchers builds valid 5-page A4 PDF (24+24+24+24+4) for Default', () async {
    final bytes = await BondPdfGenerator.buildBatchPdf(
      _makeVouchers(100),
      shopName: 'AranesTech WiFi Center',
      format: PdfPageFormat.a4,
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(_countPdfPages(bytes), 5);
  });

  test('100 vouchers builds valid 3-page A4 PDF (40+40+20) for Tipid Papel', () async {
    final bytes = await BondPdfGenerator.buildBatchPdf(
      _makeVouchers(100),
      template: VoucherTemplateConfig.forPreset(
        VoucherPreset.tipidPapel,
        shopName: 'AranesTech WiFi Center',
      ),
      format: PdfPageFormat.a4,
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(_countPdfPages(bytes), 3);
  });
}
