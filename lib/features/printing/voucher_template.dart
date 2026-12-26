enum VoucherPreset { tipidPapel, katamtaman, defaultFull }

VoucherPreset parseVoucherPreset(String? raw) => switch (raw) {
  'tipidPapel' => VoucherPreset.tipidPapel,
  'katamtaman' => VoucherPreset.katamtaman,
  _ => VoucherPreset.defaultFull,
};

extension VoucherPresetX on VoucherPreset {
  String get label => switch (this) {
    VoucherPreset.tipidPapel => 'Tipid Papel',
    VoucherPreset.katamtaman => 'Katamtaman',
    VoucherPreset.defaultFull => 'Default',
  };
}

enum VoucherTextSize { small, medium, large }

VoucherTextSize parseVoucherTextSize(String? raw) => switch (raw) {
  'small' => VoucherTextSize.small,
  'medium' => VoucherTextSize.medium,
  _ => VoucherTextSize.large,
};

extension VoucherTextSizeX on VoucherTextSize {
  String get label => switch (this) {
    VoucherTextSize.small => 'Maliit',
    VoucherTextSize.medium => 'Katamtaman',
    VoucherTextSize.large => 'Malaki',
  };
}

class VoucherTemplateConfig {
  const VoucherTemplateConfig({
    this.preset = VoucherPreset.defaultFull,
    this.voucherPrefix = defaultPrefix,
    this.shopName = defaultShopName,
    this.showShopName = true,
    this.showQr = true,
    this.textSize = VoucherTextSize.large,
    this.footerText = defaultFooterText,
    this.showExpiry = true,
    this.bottomFeedLines = 5,
  });

  static const String defaultPrefix = 'AT';
  static const String defaultShopName = 'AranesTech WiFi';
  static const String defaultFooterText = 'Redeem sa AranesTech Wallet';

  static final RegExp _prefixRegex = RegExp(r'^[A-Z]{2}$');

  final VoucherPreset preset;
  final String voucherPrefix;
  final String shopName;
  final bool showShopName;
  final bool showQr;
  final VoucherTextSize textSize;
  final String footerText;
  final bool showExpiry;
  final int bottomFeedLines;

  static bool isValidPrefix(String raw) {
    return _prefixRegex.hasMatch(raw.trim().toUpperCase());
  }

  static String normalizePrefix(String raw) {
    final clean = raw.trim().toUpperCase();
    return _prefixRegex.hasMatch(clean) ? clean : defaultPrefix;
  }

  static VoucherTemplateConfig forPreset(
    VoucherPreset preset, {
    String shopName = defaultShopName,
    String voucherPrefix = defaultPrefix,
  }) {
    final safePfx = normalizePrefix(voucherPrefix);
    return switch (preset) {
      VoucherPreset.tipidPapel => VoucherTemplateConfig(
        preset: VoucherPreset.tipidPapel,
        voucherPrefix: safePfx,
        shopName: shopName,
        showShopName: false,
        showQr: false,
        textSize: VoucherTextSize.small,
        footerText: '',
        showExpiry: true,
        bottomFeedLines: 3,
      ),
      VoucherPreset.katamtaman => VoucherTemplateConfig(
        preset: VoucherPreset.katamtaman,
        voucherPrefix: safePfx,
        shopName: shopName,
        showShopName: true,
        showQr: true,
        textSize: VoucherTextSize.medium,
        footerText: '',
        showExpiry: true,
        bottomFeedLines: 4,
      ),
      VoucherPreset.defaultFull => VoucherTemplateConfig(
        preset: VoucherPreset.defaultFull,
        voucherPrefix: safePfx,
        shopName: shopName,
        showShopName: true,
        showQr: true,
        textSize: VoucherTextSize.large,
        footerText: defaultFooterText,
        showExpiry: true,
        bottomFeedLines: 5,
      ),
    };
  }

  String get safeShopName {
    final trimmed = shopName.trim();
    return trimmed.isEmpty ? defaultShopName : trimmed;
  }

  String get safePrefix => normalizePrefix(voucherPrefix);

  String get safeFooter => footerText.trim();

  bool get isCompactBondGrid => !showQr && textSize == VoucherTextSize.small;

  int get bondCardsPerPage => isCompactBondGrid ? 40 : 24;

  int get thermalFeedLines => bottomFeedLines.clamp(2, 8);

  int get funPrintFeedDots => (bottomFeedLines.clamp(2, 8) * 28).clamp(56, 224);

  int get qrPixelSize =>
      (preset == VoucherPreset.katamtaman || textSize == VoucherTextSize.small)
      ? 128
      : 176;

  VoucherTemplateConfig copyWith({
    VoucherPreset? preset,
    String? voucherPrefix,
    String? shopName,
    bool? showShopName,
    bool? showQr,
    VoucherTextSize? textSize,
    String? footerText,
    bool? showExpiry,
    int? bottomFeedLines,
  }) {
    return VoucherTemplateConfig(
      preset: preset ?? this.preset,
      voucherPrefix: voucherPrefix ?? this.voucherPrefix,
      shopName: shopName ?? this.shopName,
      showShopName: showShopName ?? this.showShopName,
      showQr: showQr ?? this.showQr,
      textSize: textSize ?? this.textSize,
      footerText: footerText ?? this.footerText,
      showExpiry: showExpiry ?? this.showExpiry,
      bottomFeedLines: bottomFeedLines ?? this.bottomFeedLines,
    );
  }
}
