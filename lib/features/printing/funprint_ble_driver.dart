import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:universal_ble/universal_ble.dart';

import '../voucher/domain/voucher_models.dart';
import 'printer_models.dart';
import 'voucher_template.dart';

class MonoBitmap384 {
  const MonoBitmap384({
    required this.widthPx,
    required this.heightPx,
    required this.bytesPerRow,
    required this.monoBytes,
  });

  final int widthPx;
  final int heightPx;
  final int bytesPerRow;
  final Uint8List monoBytes;
}

class FunPrintBleDriver {
  const FunPrintBleDriver();

  static const int widthPx = 384;
  static const int bytesPerRow = widthPx ~/ 8; // 48

  static const String gb01ServiceUuid = '0000ae30-0000-1000-8000-00805f9b34fb';
  static const String gb01WriteCharUuid = '0000ae01-0000-1000-8000-00805f9b34fb';

  static const List<int> _crc8Table = [
    0x00, 0x07, 0x0E, 0x09, 0x1C, 0x1B, 0x12, 0x15,
    0x38, 0x3F, 0x36, 0x31, 0x24, 0x23, 0x2A, 0x2D,
    0x70, 0x77, 0x7E, 0x79, 0x6C, 0x6B, 0x62, 0x65,
    0x48, 0x4F, 0x46, 0x41, 0x54, 0x53, 0x5A, 0x5D,
    0xE0, 0xE7, 0xEE, 0xE9, 0xFC, 0xFB, 0xF2, 0xF5,
    0xD8, 0xDF, 0xD6, 0xD1, 0xC4, 0xC3, 0xCA, 0xCD,
    0x90, 0x97, 0x9E, 0x99, 0x8C, 0x8B, 0x82, 0x85,
    0xA8, 0xAF, 0xA6, 0xA1, 0xB4, 0xB3, 0xBA, 0xBD,
    0xC7, 0xC0, 0xC9, 0xCE, 0xDB, 0xDC, 0xD5, 0xD2,
    0xFF, 0xF8, 0xF1, 0xF6, 0xE3, 0xE4, 0xED, 0xEA,
    0xB7, 0xB0, 0xB9, 0xBE, 0xAB, 0xAC, 0xA5, 0xA2,
    0x8F, 0x88, 0x81, 0x86, 0x93, 0x94, 0x9D, 0x9A,
    0x27, 0x20, 0x29, 0x2E, 0x3B, 0x3C, 0x35, 0x32,
    0x1F, 0x18, 0x11, 0x16, 0x03, 0x04, 0x0D, 0x0A,
    0x57, 0x50, 0x59, 0x5E, 0x4B, 0x4C, 0x45, 0x42,
    0x6F, 0x68, 0x61, 0x66, 0x73, 0x74, 0x7D, 0x7A,
    0x89, 0x8E, 0x87, 0x80, 0x95, 0x92, 0x9B, 0x9C,
    0xB1, 0xB6, 0xBF, 0xB8, 0xAD, 0xAA, 0xA3, 0xA4,
    0xF9, 0xFE, 0xF7, 0xF0, 0xE5, 0xE2, 0xEB, 0xEC,
    0xC1, 0xC6, 0xCF, 0xC8, 0xDD, 0xDA, 0xD3, 0xD4,
    0x69, 0x6E, 0x67, 0x60, 0x75, 0x72, 0x7B, 0x7C,
    0x51, 0x56, 0x5F, 0x58, 0x4D, 0x4A, 0x43, 0x44,
    0x19, 0x1E, 0x17, 0x10, 0x05, 0x02, 0x0B, 0x0C,
    0x21, 0x26, 0x2F, 0x28, 0x3D, 0x3A, 0x33, 0x34,
    0x4E, 0x49, 0x40, 0x47, 0x52, 0x55, 0x5C, 0x5B,
    0x76, 0x71, 0x78, 0x7F, 0x6A, 0x6D, 0x64, 0x63,
    0x3E, 0x39, 0x30, 0x37, 0x22, 0x25, 0x2C, 0x2B,
    0x06, 0x01, 0x08, 0x0F, 0x1A, 0x1D, 0x14, 0x13,
    0xAE, 0xA9, 0xA0, 0xA7, 0xB2, 0xB5, 0xBC, 0xBB,
    0x96, 0x91, 0x98, 0x9F, 0x8A, 0x8D, 0x84, 0x83,
    0xDE, 0xD9, 0xD0, 0xD7, 0xC2, 0xC5, 0xCC, 0xCB,
    0xE6, 0xE1, 0xE8, 0xEF, 0xFA, 0xFD, 0xF4, 0xF3,
  ];

  static int crc8(List<int> data) {
    var crc = 0;
    for (final b in data) {
      crc = _crc8Table[(crc ^ b) & 0xFF];
    }
    return crc & 0xFF;
  }

  static MonoBitmap384 renderVoucherBitmap384(
    VoucherItem voucher, {
    String? shopName,
    VoucherTemplateConfig? template,
  }) {
    final cfg =
        template ??
        VoucherTemplateConfig(
          shopName: shopName ?? VoucherTemplateConfig.defaultShopName,
        );

    final (amountFont, amountH, codeFont, codeH) = switch (cfg.textSize) {
      VoucherTextSize.small => (img.arial24, 28, img.arial14, 20),
      VoucherTextSize.medium => (img.arial24, 30, img.arial24, 30),
      VoucherTextSize.large => (img.arial48, 52, img.arial24, 30),
    };

    final trimmedShop = cfg.safeShopName;
    final safeShop = trimmedShop.length > 26
        ? '${trimmedShop.substring(0, 23)}...'
        : trimmedShop;

    // Pre-compute QR geometry if enabled so total canvas height fits tightly.
    QrImage? qrImage;
    var actualQrSize = 0;
    var qrScale = 2;
    if (cfg.showQr) {
      final qrCode = QrCode.fromData(
        data: voucher.qrPayload,
        errorCorrectLevel: QrErrorCorrectLevel.M,
      );
      qrImage = QrImage(qrCode);
      final modules = qrImage.moduleCount;
      qrScale = (cfg.qrPixelSize ~/ modules).clamp(2, 6);
      actualQrSize = modules * qrScale;
    }

    var yCursor = 10;
    final shopY = yCursor;
    if (cfg.showShopName) {
      yCursor += 38;
    }
    final amountY = yCursor;
    yCursor += amountH + 6;
    final codeY = yCursor;
    yCursor += codeH + 8;

    final qrY = yCursor;
    if (cfg.showQr && qrImage != null) {
      yCursor += actualQrSize + 10;
    }

    final footer = cfg.safeFooter;
    final footerY = yCursor;
    if (footer.isNotEmpty) {
      yCursor += 20;
    }

    final expY = yCursor;
    if (cfg.showExpiry) {
      yCursor += 20;
    }

    final heightPx = (yCursor + 10).clamp(72, 600);
    final canvas = img.Image(width: widthPx, height: heightPx);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    final black = img.ColorRgb8(0, 0, 0);

    if (cfg.showShopName) {
      img.drawString(
        canvas,
        safeShop,
        font: img.arial24,
        x: 16,
        y: shopY,
        color: black,
      );
      img.drawLine(
        canvas,
        x1: 12,
        y1: shopY + 30,
        x2: widthPx - 12,
        y2: shopY + 30,
        color: black,
        thickness: 2,
      );
    }

    img.drawString(
      canvas,
      'PHP ${voucher.amountPiso}',
      font: amountFont,
      x: 16,
      y: amountY,
      color: black,
    );
    img.drawString(
      canvas,
      voucher.code,
      font: codeFont,
      x: 16,
      y: codeY,
      color: black,
    );

    if (cfg.showQr && qrImage != null) {
      final modules = qrImage.moduleCount;
      final qrX = (widthPx - actualQrSize) ~/ 2;
      for (var y = 0; y < modules; y++) {
        for (var x = 0; x < modules; x++) {
          if (qrImage.isDark(y, x)) {
            img.fillRect(
              canvas,
              x1: qrX + x * qrScale,
              y1: qrY + y * qrScale,
              x2: qrX + (x + 1) * qrScale - 1,
              y2: qrY + (y + 1) * qrScale - 1,
              color: black,
            );
          }
        }
      }
    }

    if (footer.isNotEmpty) {
      final safeFooter = footer.length > 42
          ? '${footer.substring(0, 39)}...'
          : footer;
      img.drawString(
        canvas,
        safeFooter,
        font: img.arial14,
        x: 16,
        y: footerY,
        color: black,
      );
    }

    if (cfg.showExpiry) {
      final expStr = DateFormat('MMM d, yyyy').format(voucher.expiresAt.toLocal());
      img.drawString(
        canvas,
        'Exp: $expStr',
        font: img.arial14,
        x: 16,
        y: expY,
        color: black,
      );
    }

    // Pack strictly 384px -> 48 bytes per row (1 bit per pixel, 1 = black)
    final out = Uint8List(heightPx * bytesPerRow);
    for (var y = 0; y < heightPx; y++) {
      final rowOffset = y * bytesPerRow;
      for (var x = 0; x < widthPx; x++) {
        final px = canvas.getPixel(x, y);
        final luma = (px.r * 0.299) + (px.g * 0.587) + (px.b * 0.114);
        if (luma < 128) {
          out[rowOffset + (x >> 3)] |= (1 << (x & 7));
        }
      }
    }

    return MonoBitmap384(
      widthPx: widthPx,
      heightPx: heightPx,
      bytesPerRow: bytesPerRow,
      monoBytes: out,
    );
  }

  static Uint8List _gb01Frame(int cmd, List<int> payload) {
    final frame = BytesBuilder(copy: false);
    frame.addByte(0x51);
    frame.addByte(0x78);
    frame.addByte(cmd & 0xFF);
    frame.addByte(0x00);
    frame.addByte(payload.length & 0xFF);
    frame.addByte((payload.length >> 8) & 0xFF);
    frame.add(payload);
    frame.addByte(crc8(payload));
    frame.addByte(0xFF);
    return frame.toBytes();
  }

  static Uint8List _mxw01Frame(int cmd, List<int> payload) {
    final frame = BytesBuilder(copy: false);
    frame.addByte(0x22);
    frame.addByte(0x21);
    frame.addByte(cmd & 0xFF);
    frame.addByte(0x00);
    frame.addByte(payload.length & 0xFF);
    frame.addByte((payload.length >> 8) & 0xFF);
    frame.add(payload);
    frame.addByte(crc8(payload));
    frame.addByte(0xFF);
    return frame.toBytes();
  }

  static List<Uint8List> encodePackets(
    Uint8List monoBytes,
    int heightPx,
    FunPrintProtocolVariant variant, {
    int feedDots = 0x50,
  }) {
    final safeFeed = feedDots.clamp(0x10, 0xFF);
    final packets = <Uint8List>[];
    if (variant == FunPrintProtocolVariant.gb01Mx06) {
      // Set energy (0xAF) and drawing mode bitmap (0xBE)
      packets.add(_gb01Frame(0xAF, const [0xFF, 0xFF]));
      packets.add(_gb01Frame(0xBE, const [0x00]));
      for (var y = 0; y < heightPx; y++) {
        final start = y * bytesPerRow;
        final row = monoBytes.sublist(start, start + bytesPerRow);
        packets.add(_gb01Frame(0xA2, row));
      }
      // Feed paper
      packets.add(_gb01Frame(0xA1, [safeFeed, 0x00]));
      return packets;
    }

    // MXW01 variant framing (0x22 0x21)
    packets.add(_mxw01Frame(0xA2, [heightPx & 0xFF, (heightPx >> 8) & 0xFF]));
    for (var y = 0; y < heightPx; y++) {
      final start = y * bytesPerRow;
      final row = monoBytes.sublist(start, start + bytesPerRow);
      packets.add(_mxw01Frame(0xA4, row));
    }
    packets.add(_mxw01Frame(0xA5, [safeFeed, 0x00]));
    return packets;
  }

  static List<Uint8List> chunkFrame(Uint8List frame, int maxChunkSize) {
    final safeChunk = maxChunkSize < 1 ? 20 : maxChunkSize;
    final out = <Uint8List>[];
    for (var offset = 0; offset < frame.length; offset += safeChunk) {
      final end = (offset + safeChunk).clamp(0, frame.length);
      out.add(Uint8List.sublistView(frame, offset, end));
    }
    return out;
  }

  Future<void> printVouchers(
    List<VoucherItem> vouchers, {
    required String deviceId,
    String? shopName,
    VoucherTemplateConfig? template,
    required FunPrintProtocolVariant variant,
  }) async {
    if (deviceId.isEmpty) {
      throw StateError('Pumili muna ng Fun Print BLE printer sa Settings.');
    }
    final cfg =
        template ??
        VoucherTemplateConfig(
          shopName: shopName ?? VoucherTemplateConfig.defaultShopName,
        );
    await UniversalBle.connect(
      deviceId,
      timeout: const Duration(seconds: 12),
    );
    try {
      final services = await UniversalBle.discoverServices(deviceId);
      String? serviceUuid;
      String? charUuid;
      bool withoutResp = false;

      for (final svc in services) {
        if (svc.uuid.toLowerCase().contains('ae30')) {
          for (final ch in svc.characteristics) {
            if (ch.uuid.toLowerCase().contains('ae01')) {
              serviceUuid = svc.uuid;
              charUuid = ch.uuid;
              withoutResp = ch.properties.contains(
                CharacteristicProperty.writeWithoutResponse,
              );
              break;
            }
          }
        }
      }
      if (charUuid == null) {
        for (final svc in services) {
          for (final ch in svc.characteristics) {
            final canNoResp = ch.properties.contains(
              CharacteristicProperty.writeWithoutResponse,
            );
            final canWrite = ch.properties.contains(
              CharacteristicProperty.write,
            );
            if (canNoResp || canWrite) {
              serviceUuid = svc.uuid;
              charUuid = ch.uuid;
              withoutResp = canNoResp;
              break;
            }
          }
          if (charUuid != null) break;
        }
      }
      if (serviceUuid == null || charUuid == null) {
        throw StateError('Hindi mahanap ang writable BLE characteristic ng Fun Print.');
      }

      var chunkSize = 20;
      try {
        final negotiated = await UniversalBle.requestMtu(deviceId, 247);
        chunkSize = (negotiated - 3).clamp(20, 180);
      } catch (_) {
        chunkSize = 20;
      }

      for (final v in vouchers) {
        final bmp = renderVoucherBitmap384(v, template: cfg);
        final packets = encodePackets(
          bmp.monoBytes,
          bmp.heightPx,
          variant,
          feedDots: cfg.funPrintFeedDots,
        );
        for (final p in packets) {
          for (final chunk in chunkFrame(p, chunkSize)) {
            await UniversalBle.write(
              deviceId,
              serviceUuid,
              charUuid,
              chunk,
              withoutResponse: withoutResp,
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 6));
        }
      }
    } finally {
      try {
        await UniversalBle.disconnect(deviceId);
      } catch (_) {
        // Ignore disconnect errors after printing.
      }
    }
  }
}
