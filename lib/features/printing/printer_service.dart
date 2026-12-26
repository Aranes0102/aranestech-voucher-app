import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/storage/printer_prefs.dart';
import '../../main.dart';
import '../voucher/domain/voucher_models.dart';
import 'bond_pdf_generator.dart';
import 'escpos_pt210_driver.dart';
import 'funprint_ble_driver.dart';
import 'printer_models.dart';

class PrinterService {
  PrinterService(this._prefs);

  final PrinterPrefs _prefs;
  final EscPosPt210Driver pt210 = const EscPosPt210Driver();
  final FunPrintBleDriver funPrint = const FunPrintBleDriver();

  Future<void> _ensureBtPermissions() async {
    try {
      await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ].request();
    } catch (_) {
      // Safe fallback when plugin channel is unavailable in tests.
    }
  }

  Future<void> printWithMode(
    PrinterMode mode,
    List<VoucherItem> vouchers,
  ) async {
    final cfg = await _prefs.load();
    switch (mode) {
      case PrinterMode.pt210EscPos:
        await _ensureBtPermissions();
        await pt210.printVouchers(
          vouchers,
          macAddress: cfg.pt210Mac,
          template: cfg.template,
        );
      case PrinterMode.funPrintBle:
        await _ensureBtPermissions();
        await funPrint.printVouchers(
          vouchers,
          deviceId: cfg.funPrintId,
          template: cfg.template,
          variant: parseFunPrintVariant(cfg.funPrintVariant),
        );
      case PrinterMode.bondPaperPdf:
        await BondPdfGenerator.printPdf(vouchers, template: cfg.template);
    }
  }

  Future<void> showPrintPicker(
    BuildContext context,
    List<VoucherItem> vouchers,
  ) async {
    final cfg = await _prefs.load();
    if (!context.mounted) return;
    final cardsPerPage = cfg.template.bondCardsPerPage;
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Piliin ang Printer',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: const Text('Goojprt PT-210 (Orange 58mm)'),
              subtitle: Text(
                cfg.pt210Name.isNotEmpty
                    ? cfg.pt210Name
                    : 'I-configure muna sa Printer Settings',
              ),
              onTap: () => Navigator.pop(ctx, 'pt210'),
            ),
            ListTile(
              leading: const Icon(Icons.bluetooth_rounded),
              title: const Text('Fun Print Mini Printer (BLE)'),
              subtitle: Text(
                cfg.funPrintName.isNotEmpty
                    ? cfg.funPrintName
                    : 'I-configure muna sa Printer Settings',
              ),
              onTap: () => Navigator.pop(ctx, 'funprint'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded),
              title: const Text('Bond Paper (A4 PDF Print)'),
              subtitle: Text('${vouchers.length} voucher(s) • $cardsPerPage cards/page'),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded),
              title: const Text('Save / Share PDF'),
              onTap: () => Navigator.pop(ctx, 'share_pdf'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (selected == null || !context.mounted) return;

    try {
      switch (selected) {
        case 'pt210':
          await printWithMode(PrinterMode.pt210EscPos, vouchers);
        case 'funprint':
          await printWithMode(PrinterMode.funPrintBle, vouchers);
        case 'pdf':
          await printWithMode(PrinterMode.bondPaperPdf, vouchers);
        case 'share_pdf':
          await BondPdfGenerator.sharePdf(vouchers, template: cfg.template);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tapos na ang pag-print / PDF.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))),
        );
      }
    }
  }
}

final printerServiceProvider = Provider<PrinterService>((ref) {
  return PrinterService(ref.watch(printerPrefsProvider));
});
