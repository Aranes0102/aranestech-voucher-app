import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../voucher/domain/voucher_models.dart';

class BondPdfGenerator {
  const BondPdfGenerator._();

  static const int columnsPerPage = 3;
  static const int rowsPerPage = 8;
  static const int cardsPerPage = columnsPerPage * rowsPerPage; // 24

  static Future<Uint8List> buildBatchPdf(
    List<VoucherItem> vouchers, {
    required String shopName,
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    final doc = pw.Document(title: 'AranesTech Vouchers');
    final dateFmt = DateFormat('MMM d, yyyy');

    final safeShop = shopName.trim().isEmpty ? 'AranesTech WiFi' : shopName.trim();
    final pageCount = vouchers.isEmpty
        ? 1
        : (vouchers.length / cardsPerPage).ceil();

    for (var p = 0; p < pageCount; p++) {
      final start = p * cardsPerPage;
      final end = (start + cardsPerPage).clamp(0, vouchers.length);
      final slice = vouchers.isEmpty
          ? const <VoucherItem>[]
          : vouchers.sublist(start, end);

      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(14),
          build: (_) {
            final rows = <pw.Widget>[];
            for (var r = 0; r < rowsPerPage; r++) {
              final cells = <pw.Widget>[];
              for (var c = 0; c < columnsPerPage; c++) {
                final idx = r * columnsPerPage + c;
                if (idx < slice.length) {
                  cells.add(
                    pw.Expanded(
                      child: _buildCard(slice[idx], safeShop, dateFmt),
                    ),
                  );
                } else {
                  cells.add(pw.Expanded(child: pw.SizedBox()));
                }
                if (c < columnsPerPage - 1) {
                  cells.add(pw.SizedBox(width: 6));
                }
              }
              rows.add(pw.Expanded(child: pw.Row(children: cells)));
              if (r < rowsPerPage - 1) {
                rows.add(pw.SizedBox(height: 6));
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
    String shopName,
    DateFormat dateFmt,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(5),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(
          color: PdfColors.grey600,
          width: 0.7,
          style: pw.BorderStyle.dashed,
        ),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: v.qrPayload,
            width: 50,
            height: 50,
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Text(
                  shopName,
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                  style: pw.TextStyle(
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'PHP ${v.amountPiso}',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  v.code,
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Exp: ${dateFmt.format(v.expiresAt.toLocal())}',
                  style: const pw.TextStyle(
                    fontSize: 6.5,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> printPdf(
    List<VoucherItem> vouchers, {
    required String shopName,
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    await Printing.layoutPdf(
      name: 'aranestech-vouchers.pdf',
      format: format,
      onLayout: (fmt) => buildBatchPdf(vouchers, shopName: shopName, format: fmt),
    );
  }

  static Future<void> sharePdf(
    List<VoucherItem> vouchers, {
    required String shopName,
    PdfPageFormat format = PdfPageFormat.a4,
  }) async {
    final bytes = await buildBatchPdf(vouchers, shopName: shopName, format: format);
    await Printing.sharePdf(bytes: bytes, filename: 'aranestech-vouchers.pdf');
  }
}
