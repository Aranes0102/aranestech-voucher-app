import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:intl/intl.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../voucher/domain/voucher_models.dart';

class EscPosPt210Driver {
  const EscPosPt210Driver();

  static Future<List<int>> buildReceiptBytes(
    VoucherItem voucher, {
    required String shopName,
  }) async {
    final profile = await CapabilityProfile.load();
    final gen = Generator(PaperSize.mm58, profile);
    final expFmt = DateFormat('MMM d, yyyy').format(voucher.expiresAt.toLocal());
    final safeShop = shopName.trim().isEmpty ? 'AranesTech WiFi' : shopName.trim();

    final bytes = <int>[];
    bytes.addAll(gen.reset());
    bytes.addAll(
      gen.text(
        safeShop,
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size1,
          width: PosTextSize.size1,
        ),
      ),
    );
    bytes.addAll(gen.hr());
    bytes.addAll(
      gen.text(
        'PHP ${voucher.amountPiso}',
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size2,
          width: PosTextSize.size2,
        ),
      ),
    );
    bytes.addAll(gen.feed(1));
    bytes.addAll(
      gen.text(
        voucher.code,
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size2,
          width: PosTextSize.size1,
        ),
      ),
    );
    bytes.addAll(gen.feed(1));
    bytes.addAll(
      gen.qrcode(voucher.qrPayload, size: QRSize.size6, align: PosAlign.center),
    );
    bytes.addAll(gen.feed(1));
    bytes.addAll(
      gen.text(
        'Redeem sa AranesTech Pitaka',
        styles: const PosStyles(align: PosAlign.center),
      ),
    );
    bytes.addAll(
      gen.text(
        'Valid until $expFmt',
        styles: const PosStyles(align: PosAlign.center),
      ),
    );
    bytes.addAll(gen.feed(3));
    return bytes;
  }

  Future<List<BluetoothInfo>> pairedDevices() {
    return PrintBluetoothThermal.pairedBluetooths;
  }

  Future<bool> printVouchers(
    List<VoucherItem> vouchers, {
    required String macAddress,
    required String shopName,
  }) async {
    if (macAddress.isEmpty) {
      throw StateError('Pumili muna ng PT-210 Bluetooth printer sa Settings.');
    }
    final connected = await PrintBluetoothThermal.connect(
      macPrinterAddress: macAddress,
    );
    if (!connected) {
      throw StateError('Hindi maka-connect sa PT-210 ($macAddress).');
    }
    for (final v in vouchers) {
      final bytes = await buildReceiptBytes(v, shopName: shopName);
      final ok = await PrintBluetoothThermal.writeBytes(bytes);
      if (!ok) {
        throw StateError('Nabigo ang pag-print sa PT-210.');
      }
    }
    return true;
  }
}
