import 'package:shared_preferences/shared_preferences.dart';

import '../../features/printing/voucher_template.dart';

class PrinterPrefsData {
  const PrinterPrefsData({
    this.template = const VoucherTemplateConfig(),
    this.defaultMode = 'pt210EscPos',
    this.pt210Mac = '',
    this.pt210Name = '',
    this.funPrintId = '',
    this.funPrintName = '',
    this.funPrintVariant = 'gb01Mx06',
  });

  final VoucherTemplateConfig template;
  final String defaultMode;
  final String pt210Mac;
  final String pt210Name;
  final String funPrintId;
  final String funPrintName;
  final String funPrintVariant;

  String get shopName => template.shopName;

  PrinterPrefsData copyWith({
    VoucherTemplateConfig? template,
    String? shopName,
    String? defaultMode,
    String? pt210Mac,
    String? pt210Name,
    String? funPrintId,
    String? funPrintName,
    String? funPrintVariant,
  }) {
    final baseTemplate = template ?? this.template;
    return PrinterPrefsData(
      template: shopName != null
          ? baseTemplate.copyWith(shopName: shopName)
          : baseTemplate,
      defaultMode: defaultMode ?? this.defaultMode,
      pt210Mac: pt210Mac ?? this.pt210Mac,
      pt210Name: pt210Name ?? this.pt210Name,
      funPrintId: funPrintId ?? this.funPrintId,
      funPrintName: funPrintName ?? this.funPrintName,
      funPrintVariant: funPrintVariant ?? this.funPrintVariant,
    );
  }
}

class PrinterPrefs {
  static const _kShopName = 'printer_shop_name';
  static const _kDefaultMode = 'printer_default_mode';
  static const _kPt210Mac = 'printer_pt210_mac';
  static const _kPt210Name = 'printer_pt210_name';
  static const _kFunPrintId = 'printer_funprint_id';
  static const _kFunPrintName = 'printer_funprint_name';
  static const _kFunPrintVariant = 'printer_funprint_variant';

  static const _kVoucherPreset = 'voucher_preset';
  static const _kVoucherPrefix = 'voucher_prefix';
  static const _kVoucherShowShopName = 'voucher_show_shop_name';
  static const _kVoucherShowQr = 'voucher_show_qr';
  static const _kVoucherTextSize = 'voucher_text_size';
  static const _kVoucherFooterText = 'voucher_footer_text';
  static const _kVoucherShowExpiry = 'voucher_show_expiry';
  static const _kVoucherBottomFeedLines = 'voucher_bottom_feed_lines';

  Future<PrinterPrefsData> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedShop =
        prefs.getString(_kShopName) ?? VoucherTemplateConfig.defaultShopName;
    final hasPreset = prefs.containsKey(_kVoucherPreset);
    final preset = parseVoucherPreset(prefs.getString(_kVoucherPreset));
    final defaults = VoucherTemplateConfig.forPreset(
      preset,
      shopName: savedShop,
      voucherPrefix:
          prefs.getString(_kVoucherPrefix) ??
          VoucherTemplateConfig.defaultPrefix,
    );

    final template = hasPreset
        ? defaults.copyWith(
            showShopName:
                prefs.getBool(_kVoucherShowShopName) ?? defaults.showShopName,
            showQr: prefs.getBool(_kVoucherShowQr) ?? defaults.showQr,
            textSize: prefs.containsKey(_kVoucherTextSize)
                ? parseVoucherTextSize(prefs.getString(_kVoucherTextSize))
                : defaults.textSize,
            footerText:
                prefs.getString(_kVoucherFooterText) ?? defaults.footerText,
            showExpiry:
                prefs.getBool(_kVoucherShowExpiry) ?? defaults.showExpiry,
            bottomFeedLines:
                prefs.getInt(_kVoucherBottomFeedLines) ??
                defaults.bottomFeedLines,
          )
        : VoucherTemplateConfig.forPreset(
            VoucherPreset.defaultFull,
            shopName: savedShop,
            voucherPrefix:
                prefs.getString(_kVoucherPrefix) ??
                VoucherTemplateConfig.defaultPrefix,
          );

    return PrinterPrefsData(
      template: template,
      defaultMode: prefs.getString(_kDefaultMode) ?? 'pt210EscPos',
      pt210Mac: prefs.getString(_kPt210Mac) ?? '',
      pt210Name: prefs.getString(_kPt210Name) ?? '',
      funPrintId: prefs.getString(_kFunPrintId) ?? '',
      funPrintName: prefs.getString(_kFunPrintName) ?? '',
      funPrintVariant: prefs.getString(_kFunPrintVariant) ?? 'gb01Mx06',
    );
  }

  Future<void> save(PrinterPrefsData data) async {
    final prefs = await SharedPreferences.getInstance();
    final t = data.template;
    await prefs.setString(_kShopName, t.shopName);
    await prefs.setString(_kDefaultMode, data.defaultMode);
    await prefs.setString(_kPt210Mac, data.pt210Mac);
    await prefs.setString(_kPt210Name, data.pt210Name);
    await prefs.setString(_kFunPrintId, data.funPrintId);
    await prefs.setString(_kFunPrintName, data.funPrintName);
    await prefs.setString(_kFunPrintVariant, data.funPrintVariant);

    await prefs.setString(_kVoucherPreset, t.preset.name);
    await prefs.setString(_kVoucherPrefix, t.safePrefix);
    await prefs.setBool(_kVoucherShowShopName, t.showShopName);
    await prefs.setBool(_kVoucherShowQr, t.showQr);
    await prefs.setString(_kVoucherTextSize, t.textSize.name);
    await prefs.setString(_kVoucherFooterText, t.footerText);
    await prefs.setBool(_kVoucherShowExpiry, t.showExpiry);
    await prefs.setInt(_kVoucherBottomFeedLines, t.thermalFeedLines);
  }
}
