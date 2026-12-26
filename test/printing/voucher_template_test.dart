import 'package:aranestech_voucher/core/storage/printer_prefs.dart';
import 'package:aranestech_voucher/features/printing/voucher_template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('forPreset configures tipidPapel, katamtaman, and defaultFull accurately', () {
    final tipid = VoucherTemplateConfig.forPreset(
      VoucherPreset.tipidPapel,
      shopName: 'Juan WiFi',
      voucherPrefix: 'jp',
    );
    expect(tipid.showShopName, isFalse);
    expect(tipid.showQr, isFalse);
    expect(tipid.textSize, VoucherTextSize.small);
    expect(tipid.footerText, '');
    expect(tipid.showExpiry, isTrue);
    expect(tipid.isCompactBondGrid, isTrue);
    expect(tipid.bondCardsPerPage, 40);
    expect(tipid.safePrefix, 'JP');
    expect(tipid.thermalFeedLines, 3);
    expect(tipid.funPrintFeedDots, 84);

    final katamtaman = VoucherTemplateConfig.forPreset(
      VoucherPreset.katamtaman,
      shopName: 'Juan WiFi',
      voucherPrefix: 'JP',
    );
    expect(katamtaman.showShopName, isTrue);
    expect(katamtaman.showQr, isTrue);
    expect(katamtaman.textSize, VoucherTextSize.medium);
    expect(katamtaman.footerText, '');
    expect(katamtaman.showExpiry, isTrue);
    expect(katamtaman.isCompactBondGrid, isFalse);
    expect(katamtaman.bondCardsPerPage, 24);
    expect(katamtaman.qrPixelSize, 128);
    expect(katamtaman.thermalFeedLines, 4);
    expect(katamtaman.funPrintFeedDots, 112);

    final def = VoucherTemplateConfig.forPreset(VoucherPreset.defaultFull);
    expect(def.showShopName, isTrue);
    expect(def.showQr, isTrue);
    expect(def.textSize, VoucherTextSize.large);
    expect(def.footerText, 'Redeem sa AranesTech Wallet');
    expect(def.showExpiry, isTrue);
    expect(def.isCompactBondGrid, isFalse);
    expect(def.qrPixelSize, 176);
    expect(def.thermalFeedLines, 5);
    expect(def.funPrintFeedDots, 140);
  });

  test('prefix validation and normalization accept only 2 ASCII letters', () {
    expect(VoucherTemplateConfig.isValidPrefix('AT'), isTrue);
    expect(VoucherTemplateConfig.isValidPrefix('jp'), isTrue);
    expect(VoucherTemplateConfig.isValidPrefix('A'), isFalse);
    expect(VoucherTemplateConfig.isValidPrefix('ABC'), isFalse);
    expect(VoucherTemplateConfig.isValidPrefix('12'), isFalse);
    expect(VoucherTemplateConfig.isValidPrefix('A1'), isFalse);
    expect(VoucherTemplateConfig.normalizePrefix('  zw '), 'ZW');
    expect(VoucherTemplateConfig.normalizePrefix('1A'), 'AT');
  });

  test('PrinterPrefs preserves legacy shop name and round-trips voucher template', () async {
    SharedPreferences.setMockInitialValues({'printer_shop_name': 'Legacy Hub'});
    final prefs = PrinterPrefs();
    final initial = await prefs.load();
    expect(initial.shopName, 'Legacy Hub');
    expect(initial.template.preset, VoucherPreset.defaultFull);
    expect(initial.template.footerText, 'Redeem sa AranesTech Wallet');

    final updated = initial.copyWith(
      template: VoucherTemplateConfig.forPreset(
        VoucherPreset.tipidPapel,
        shopName: 'New Hub',
        voucherPrefix: 'NH',
      ).copyWith(showExpiry: false, footerText: 'Thanks', bottomFeedLines: 7),
    );
    await prefs.save(updated);

    final reloaded = await prefs.load();
    expect(reloaded.shopName, 'New Hub');
    expect(reloaded.template.preset, VoucherPreset.tipidPapel);
    expect(reloaded.template.safePrefix, 'NH');
    expect(reloaded.template.showQr, isFalse);
    expect(reloaded.template.showShopName, isFalse);
    expect(reloaded.template.showExpiry, isFalse);
    expect(reloaded.template.footerText, 'Thanks');
    expect(reloaded.template.thermalFeedLines, 7);
  });
}
