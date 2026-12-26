import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:intl/intl.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../voucher/domain/voucher_models.dart';
import 'voucher_template.dart';

class EscPosPt210Driver {
  const EscPosPt210Driver();

  static Future<List<int>> buildReceiptBytes(
    VoucherItem voucher, {
    String? shopName,
    VoucherTemplateConfig? template,
  }) async {
    final cfg =
        template ??
        VoucherTemplateConfig(
          shopName: shopName ?? VoucherTemplateConfig.defaultShopName,
        );
    final profile = await CapabilityProfile.load();
    final gen = Generator(PaperSize.mm58, profile);
    final expFmt = DateFormat('MMM d, yyyy').format(voucher.expiresAt.toLocal());

    final (amountSize, codeSize) = switch (cfg.textSize) {
      VoucherTextSize.small => (PosTextSize.size1, PosTextSize.size1),
      VoucherTextSize.medium => (PosTextSize.size2, PosTextSize.size1),
      VoucherTextSize.large => (PosTextSize.size2, PosTextSize.size2),
    };
    final codeWidth = cfg.textSize == VoucherTextSize.large
        ? PosTextSize.size1
        : PosTextSize.size1;

    final bytes = <int>[];
    bytes.addAll(gen.reset());

    if (cfg.showShopName) {
      bytes.addAll(
        gen.text(
          cfg.safeShopName,
          styles: const PosStyles(
            align: PosAlign.center,
            bold: true,
            height: PosTextSize.size1,
            width: PosTextSize.size1,
          ),
        ),
      );
      bytes.addAll(gen.hr());
    }

    bytes.addAll(
      gen.text(
        'PHP ${voucher.amountPiso}',
        styles: PosStyles(
          align: PosAlign.center,
          bold: true,
          height: amountSize,
          width: amountSize,
        ),
      ),
    );

    if (cfg.preset != VoucherPreset.tipidPapel) {
      bytes.addAll(gen.feed(1));
    }

    bytes.addAll(
      gen.text(
        voucher.code,
        styles: PosStyles(
          align: PosAlign.center,
          bold: true,
          height: codeSize,
          width: codeWidth,
        ),
      ),
    );

    if (cfg.showQr) {
      bytes.addAll(gen.feed(1));
      final qrSize =
          (cfg.preset == VoucherPreset.katamtaman ||
              cfg.textSize == VoucherTextSize.small)
          ? QRSize.size4
          : QRSize.size6;
      bytes.addAll(
        gen.qrcode(voucher.qrPayload, size: qrSize, align: PosAlign.center),
      );
      bytes.addAll(gen.feed(1));
    }

    if (cfg.safeFooter.isNotEmpty) {
      bytes.addAll(
        gen.text(
          cfg.safeFooter,
          styles: const PosStyles(align: PosAlign.center),
        ),
      );
    }

    if (cfg.showExpiry) {
      final expLabel = cfg.preset == VoucherPreset.tipidPapel
          ? 'Exp: $expFmt'
          : 'Valid until $expFmt';
      bytes.addAll(
        gen.text(
          expLabel,
          styles: const PosStyles(align: PosAlign.center),
        ),
      );
    }

    bytes.addAll(gen.feed(cfg.thermalFeedLines));
    return bytes;
  }

  Future<List<BluetoothInfo>> pairedDevices() {
    return PrintBluetoothThermal.pairedBluetooths;
  }

  Future<bool> printVouchers(
    List<VoucherItem> vouchers, {
    required String macAddress,
    String? shopName,
    VoucherTemplateConfig? template,
  }) async {
    if (macAddress.isEmpty) {
      throw StateError('Pumili muna ng PT-210 Bluetooth printer sa Settings.');
    }
    var connected = await PrintBluetoothThermal.connect(
      macPrinterAddress: macAddress,
    );
    if (!connected) {
      connected = await PrintBluetoothThermal.connectionStatus;
    }
    if (!connected) {
      throw StateError('Hindi maka-connect sa PT-210 ($macAddress).');
    }
    for (final v in vouchers) {
      final bytes = await buildReceiptBytes(
        v,
        shopName: shopName,
        template: template,
      );
      final ok = await PrintBluetoothThermal.writeBytes(bytes);
      if (!ok) {
        throw StateError('Nabigo ang pag-print sa PT-210.');
      }
    }
    return true;
  }
}
