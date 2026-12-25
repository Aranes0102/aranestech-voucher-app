import 'package:shared_preferences/shared_preferences.dart';

class PrinterPrefsData {
  const PrinterPrefsData({
    this.shopName = 'AranesTech WiFi',
    this.defaultMode = 'pt210EscPos',
    this.pt210Mac = '',
    this.pt210Name = '',
    this.funPrintId = '',
    this.funPrintName = '',
    this.funPrintVariant = 'gb01Mx06',
  });

  final String shopName;
  final String defaultMode;
  final String pt210Mac;
  final String pt210Name;
  final String funPrintId;
  final String funPrintName;
  final String funPrintVariant;

  PrinterPrefsData copyWith({
    String? shopName,
    String? defaultMode,
    String? pt210Mac,
    String? pt210Name,
    String? funPrintId,
    String? funPrintName,
    String? funPrintVariant,
  }) {
    return PrinterPrefsData(
      shopName: shopName ?? this.shopName,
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

  Future<PrinterPrefsData> load() async {
    final prefs = await SharedPreferences.getInstance();
    return PrinterPrefsData(
      shopName: prefs.getString(_kShopName) ?? 'AranesTech WiFi',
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
    await prefs.setString(_kShopName, data.shopName);
    await prefs.setString(_kDefaultMode, data.defaultMode);
    await prefs.setString(_kPt210Mac, data.pt210Mac);
    await prefs.setString(_kPt210Name, data.pt210Name);
    await prefs.setString(_kFunPrintId, data.funPrintId);
    await prefs.setString(_kFunPrintName, data.funPrintName);
    await prefs.setString(_kFunPrintVariant, data.funPrintVariant);
  }
}
