import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../voucher/domain/voucher_models.dart';
import 'voucher_template.dart';

class BondPdfGenerator {
  const BondPdfGenerator._();

  static const int columnsPerPage = 3;
  static const int rowsPerPage = 8;
  static const int cardsPerPage = columnsPerPage * rowsPerPage; // 24

  static const int compactColumnsPerPage = 4;
  static const int compactRowsPerPage = 10;
  static const int compactCardsPerPage =
      compactColumnsPerPage * compactRowsPerPage; // 40

  static Future<Uint8List> buildBatchPdf(
    List<VoucherItem> vouchers, {
    String? shopName,
    VoucherTemplateConfig? template,
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    final cfg =
        template ??
        VoucherTemplateConfig(
          shopName: shopName ?? VoucherTemplateConfig.defaultShopName,
        );
    final doc = pw.Document(title: 'AranesTech Vouchers');
    final dateFmt = DateFormat('MMM d, yyyy');

    final isCompact = cfg.isCompactBondGrid;
    final cols = isCompact ? compactColumnsPerPage : columnsPerPage;
    final rowsCount = isCompact ? compactRowsPerPage : rowsPerPage;
    final perPage = cols * rowsCount;

    final pageCount = vouchers.isEmpty
        ? 1
        : (vouchers.length / perPage).ceil();

    for (var p = 0; p < pageCount; p++) {
      final start = p * perPage;
      final end = (start + perPage).clamp(0, vouchers.length);
      final slice = vouchers.isEmpty
          ? const <VoucherItem>[]
          : vouchers.sublist(start, end);

      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(14),
          build: (_) {
            final rows = <pw.Widget>[];
            for (var r = 0; r < rowsCount; r++) {
              final cells = <pw.Widget>[];
              for (var c = 0; c < cols; c++) {
                final idx = r * cols + c;
                if (idx < slice.length) {
                  cells.add(
                    pw.Expanded(
                      child: _buildCard(slice[idx], cfg, dateFmt),
                    ),
                  );
                } else {
                  cells.add(pw.Expanded(child: pw.SizedBox()));
                }
                if (c < cols - 1) {
                  cells.add(pw.SizedBox(width: isCompact ? 5 : 6));
                }
              }
              rows.add(pw.Expanded(child: pw.Row(children: cells)));
              if (r < rowsCount - 1) {
                rows.add(pw.SizedBox(height: isCompact ? 5 : 6));
              }
            }
            return pw.Column(children: rows);
          },
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _buildCard(
    VoucherItem v,
    VoucherTemplateConfig cfg,
    DateFormat dateFmt,
  ) {
    final (amountFontSize, codeFontSize) = switch (cfg.textSize) {
      VoucherTextSize.small => (9.5, 8.5),
      VoucherTextSize.medium => (11.0, 9.0),
      VoucherTextSize.large => (12.0, 9.5),
    };
    final qrDim = cfg.preset == VoucherPreset.katamtaman ? 42.0 : 50.0;
    final footer = cfg.safeFooter;

    final details = pw.Column(
      crossAxisAlignment: cfg.showQr
          ? pw.CrossAxisAlignment.start
          : pw.CrossAxisAlignment.center,
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        if (cfg.showShopName) ...[
          pw.Text(
            cfg.safeShopName,
            maxLines: 1,
            overflow: pw.TextOverflow.clip,
            style: pw.TextStyle(
              fontSize: 7,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blue900,
            ),
          ),
          pw.SizedBox(height: 1.5),
        ],
        pw.Text(
          'PHP ${v.amountPiso}',
          style: pw.TextStyle(
            fontSize: amountFontSize,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 1.5),
        pw.Text(
          v.code,
          style: pw.TextStyle(
            fontSize: codeFontSize,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 0.4,
          ),
        ),
        if (footer.isNotEmpty) ...[
          pw.SizedBox(height: 1.5),
          pw.Text(
            footer,
            maxLines: 1,
            overflow: pw.TextOverflow.clip,
            style: const pw.TextStyle(fontSize: 5.5, color: PdfColors.grey800),
          ),
        ],
        if (cfg.showExpiry) ...[
          pw.SizedBox(height: 1.5),
          pw.Text(
            'Exp: ${dateFmt.format(v.expiresAt.toLocal())}',
            style: const pw.TextStyle(fontSize: 6.2, color: PdfColors.grey700),
          ),
        ],
      ],
    );

    return pw.Container(
      padding: pw.EdgeInsets.all(cfg.isCompactBondGrid ? 4 : 5),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(
          color: PdfColors.grey600,
          width: 0.7,
          style: pw.BorderStyle.dashed,
        ),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: cfg.showQr
          ? pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: v.qrPayload,
                  width: qrDim,
                  height: qrDim,
                ),
                pw.SizedBox(width: 6),
                pw.Expanded(child: details),
              ],
            )
          : pw.Center(child: details),
    );
  }

  static Future<void> printPdf(
    List<VoucherItem> vouchers, {
    String? shopName,
    VoucherTemplateConfig? template,
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    await Printing.layoutPdf(
      name: 'aranestech-vouchers.pdf',
      format: format,
      onLayout: (fmt) => buildBatchPdf(
        vouchers,
        shopName: shopName,
        template: template,
        format: fmt,
      ),
    );
  }

  static Future<void> sharePdf(
    List<VoucherItem> vouchers, {
    String? shopName,
    VoucherTemplateConfig? template,
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    final bytes = await buildBatchPdf(
      vouchers,
      shopName: shopName,
      template: template,
      format: format,
    );
    await Printing.sharePdf(bytes: bytes, filename: 'aranestech-vouchers.pdf');
  }
}
