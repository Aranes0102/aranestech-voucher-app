import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/storage/printer_prefs.dart';
import '../../main.dart';
import '../voucher/domain/voucher_models.dart';
import 'printer_service.dart';
import 'voucher_template.dart';

enum _PreviewMode { thermal, bond }

class VoucherDesignScreen extends ConsumerStatefulWidget {
  const VoucherDesignScreen({super.key});

  @override
  ConsumerState<VoucherDesignScreen> createState() =>
      _VoucherDesignScreenState();
}

class _VoucherDesignScreenState extends ConsumerState<VoucherDesignScreen> {
  final _prefixCtrl = TextEditingController(
    text: VoucherTemplateConfig.defaultPrefix,
  );
  final _shopCtrl = TextEditingController(
    text: VoucherTemplateConfig.defaultShopName,
  );
  final _footerCtrl = TextEditingController(
    text: VoucherTemplateConfig.defaultFooterText,
  );

  PrinterPrefsData _prefsData = const PrinterPrefsData();
  VoucherTemplateConfig _cfg = const VoucherTemplateConfig();
  _PreviewMode _previewMode = _PreviewMode.thermal;
  String? _prefixError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _prefixCtrl.dispose();
    _shopCtrl.dispose();
    _footerCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final loaded = await ref.read(printerPrefsProvider).load();
    if (!mounted) return;
    _prefixCtrl.text = loaded.template.safePrefix;
    _shopCtrl.text = loaded.template.shopName;
    _footerCtrl.text = loaded.template.footerText;
    setState(() {
      _prefsData = loaded;
      _cfg = loaded.template;
      _loading = false;
    });
  }

  VoucherItem _sampleVoucher() {
    final code = '${_cfg.safePrefix}-123456';
    return VoucherItem(
      id: 'preview',
      code: code,
      batchId: 'PREVIEW',
      ownerUsername: 'preview',
      amountPiso: 20,
      status: VoucherStatus.active,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(days: 30)),
    );
  }

  void _applyPreset(VoucherPreset preset) {
    final next = VoucherTemplateConfig.forPreset(
      preset,
      shopName: _shopCtrl.text.trim(),
      voucherPrefix: _prefixCtrl.text.trim().isEmpty
          ? VoucherTemplateConfig.defaultPrefix
          : _prefixCtrl.text.trim(),
    );
    _footerCtrl.text = next.footerText;
    setState(() {
      _cfg = next;
    });
  }

  bool _validatePrefix() {
    final raw = _prefixCtrl.text.trim().toUpperCase();
    if (!VoucherTemplateConfig.isValidPrefix(raw)) {
      setState(() {
        _prefixError = 'Dapat eksaktong 2 letra (A-Z), hal. AT o JP.';
      });
      return false;
    }
    setState(() => _prefixError = null);
    return true;
  }

  Future<bool> _persist({bool showToast = true}) async {
    if (!_validatePrefix()) return false;
    final cleanPrefix = _prefixCtrl.text.trim().toUpperCase();
    final updatedTemplate = _cfg.copyWith(
      voucherPrefix: cleanPrefix,
      shopName: _shopCtrl.text.trim(),
      footerText: _footerCtrl.text.trim(),
    );
    final nextPrefs = _prefsData.copyWith(template: updatedTemplate);
    await ref.read(printerPrefsProvider).save(nextPrefs);
    if (!mounted) return true;
    setState(() {
      _prefsData = nextPrefs;
      _cfg = updatedTemplate;
    });
    if (showToast) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Na-save ang voucher design settings.')),
      );
    }
    return true;
  }

  Future<void> _testPrint() async {
    final ok = await _persist(showToast: false);
    if (!ok || !mounted) return;
    await ref
        .read(printerServiceProvider)
        .showPrintPicker(context, [_sampleVoucher()]);
  }

  @override
  Widget build(BuildContext context) {
    final sample = _sampleVoucher();
    return Scaffold(
      appBar: AppBar(title: const Text('Voucher Design & Prefix')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Live Preview',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _cfg.showQr ? 'May QR' : 'Text-Only',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0369A1),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<_PreviewMode>(
                          segments: const [
                            ButtonSegment(
                              value: _PreviewMode.thermal,
                              label: Text('Thermal (58mm)'),
                            ),
                            ButtonSegment(
                              value: _PreviewMode.bond,
                              label: Text('Bond Card'),
                            ),
                          ],
                          selected: {_previewMode},
                          onSelectionChanged: (sel) {
                            setState(() => _previewMode = sel.first);
                          },
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: _previewMode == _PreviewMode.thermal
                              ? _ThermalPreviewBox(cfg: _cfg, voucher: sample)
                              : _BondCardPreviewBox(cfg: _cfg, voucher: sample),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _previewMode == _PreviewMode.bond
                              ? '${_cfg.bondCardsPerPage} cards/page (${_cfg.isCompactBondGrid ? '4×10' : '3×8'})'
                              : 'Preset: ${_cfg.preset.label} • Prefix: ${_cfg.safePrefix}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Ready-Made Presets',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<VoucherPreset>(
                          segments: const [
                            ButtonSegment(
                              value: VoucherPreset.tipidPapel,
                              label: Text('Tipid Papel'),
                            ),
                            ButtonSegment(
                              value: VoucherPreset.katamtaman,
                              label: Text('Katamtaman'),
                            ),
                            ButtonSegment(
                              value: VoucherPreset.defaultFull,
                              label: Text('Default'),
                            ),
                          ],
                          selected: {_cfg.preset},
                          onSelectionChanged: (sel) => _applyPreset(sel.first),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'I-edit ang Design & Code',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          key: const Key('prefixField'),
                          controller: _prefixCtrl,
                          maxLength: 2,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z]')),
                            _UpperCaseFormatter(),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Voucher Prefix (2 Letters)',
                            hintText: 'AT',
                            helperText: 'Halimbawa: ${_cfg.safePrefix}-123456',
                            errorText: _prefixError,
                            counterText: '',
                          ),
                          onChanged: (val) {
                            final upper = val.trim().toUpperCase();
                            setState(() {
                              if (VoucherTemplateConfig.isValidPrefix(upper)) {
                                _prefixError = null;
                                _cfg = _cfg.copyWith(voucherPrefix: upper);
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        SwitchListTile(
                          key: const Key('showQrSwitch'),
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show QR Code'),
                          subtitle: const Text('I-off para sa Text-Only na tipid papel'),
                          value: _cfg.showQr,
                          onChanged: (val) {
                            setState(() => _cfg = _cfg.copyWith(showQr: val));
                          },
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Text Size',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SegmentedButton<VoucherTextSize>(
                          segments: const [
                            ButtonSegment(
                              value: VoucherTextSize.small,
                              label: Text('Maliit'),
                            ),
                            ButtonSegment(
                              value: VoucherTextSize.medium,
                              label: Text('Katamtaman'),
                            ),
                            ButtonSegment(
                              value: VoucherTextSize.large,
                              label: Text('Malaki'),
                            ),
                          ],
                          selected: {_cfg.textSize},
                          onSelectionChanged: (sel) {
                            setState(
                              () => _cfg = _cfg.copyWith(textSize: sel.first),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show Shop Name'),
                          value: _cfg.showShopName,
                          onChanged: (val) {
                            setState(
                              () => _cfg = _cfg.copyWith(showShopName: val),
                            );
                          },
                        ),
                        TextField(
                          controller: _shopCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Shop Name',
                            hintText: 'Hal. Juan PisoWiFi',
                          ),
                          onChanged: (val) {
                            setState(() => _cfg = _cfg.copyWith(shopName: val));
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _footerCtrl,
                          maxLength: 50,
                          decoration: const InputDecoration(
                            labelText: 'Footer / Instruction',
                            hintText: 'Hal. Redeem sa AranesTech Wallet',
                            helperText: 'Iwanang blangko kung ayaw i-print',
                            counterText: '',
                          ),
                          onChanged: (val) {
                            setState(
                              () => _cfg = _cfg.copyWith(footerText: val),
                            );
                          },
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show Expiry Date'),
                          value: _cfg.showExpiry,
                          onChanged: (val) {
                            setState(
                              () => _cfg = _cfg.copyWith(showExpiry: val),
                            );
                          },
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Text(
                                'Bottom Feed (para di maputol ang Expiry)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${_cfg.thermalFeedLines} lines',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F766E),
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          key: const Key('bottomFeedSlider'),
                          value: _cfg.thermalFeedLines.toDouble(),
                          min: 2,
                          max: 8,
                          divisions: 6,
                          label: '${_cfg.thermalFeedLines} lines',
                          onChanged: (val) {
                            setState(
                              () => _cfg = _cfg.copyWith(
                                bottomFeedLines: val.round(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _testPrint,
                        icon: const Icon(Icons.print_rounded),
                        label: const Text('Test Print'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('saveDesignBtn'),
                        onPressed: () => _persist(),
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('I-save'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
    );
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

class _ThermalPreviewBox extends StatelessWidget {
  const _ThermalPreviewBox({required this.cfg, required this.voucher});

  final VoucherTemplateConfig cfg;
  final VoucherItem voucher;

  @override
  Widget build(BuildContext context) {
    final expFmt = DateFormat('MMM d, yyyy').format(voucher.expiresAt.toLocal());
    final (amountFont, codeFont) = switch (cfg.textSize) {
      VoucherTextSize.small => (16.0, 14.0),
      VoucherTextSize.medium => (20.0, 17.0),
      VoucherTextSize.large => (24.0, 19.0),
    };
    final qrDim = cfg.preset == VoucherPreset.katamtaman ? 84.0 : 112.0;

    return Container(
      width: 240,
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: cfg.preset == VoucherPreset.tipidPapel ? 10 : 14,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cfg.showShopName) ...[
            Text(
              cfg.safeShopName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const Divider(height: 12),
          ],
          Text(
            'PHP ${voucher.amountPiso}',
            style: TextStyle(
              fontSize: amountFont,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            voucher.code,
            style: TextStyle(
              fontSize: codeFont,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
              color: const Color(0xFF0F172A),
            ),
          ),
          if (cfg.showQr) ...[
            const SizedBox(height: 8),
            QrImageView(
              data: voucher.qrPayload,
              size: qrDim,
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
            ),
          ],
          if (cfg.safeFooter.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              cfg.safeFooter,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Color(0xFF334155)),
            ),
          ],
          if (cfg.showExpiry) ...[
            const SizedBox(height: 4),
            Text(
              cfg.preset == VoucherPreset.tipidPapel
                  ? 'Exp: $expFmt'
                  : 'Valid until $expFmt',
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
            ),
          ],
          SizedBox(height: cfg.thermalFeedLines * 4.0),
        ],
      ),
    );
  }
}

class _BondCardPreviewBox extends StatelessWidget {
  const _BondCardPreviewBox({required this.cfg, required this.voucher});

  final VoucherTemplateConfig cfg;
  final VoucherItem voucher;

  @override
  Widget build(BuildContext context) {
    final expFmt = DateFormat('MMM d, yyyy').format(voucher.expiresAt.toLocal());
    final (amountFont, codeFont) = switch (cfg.textSize) {
      VoucherTextSize.small => (14.0, 12.0),
      VoucherTextSize.medium => (16.0, 13.5),
      VoucherTextSize.large => (18.0, 14.5),
    };
    final qrDim = cfg.preset == VoucherPreset.katamtaman ? 62.0 : 74.0;

    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: cfg.showQr
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        if (cfg.showShopName)
          Text(
            cfg.safeShopName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E3A8A),
            ),
          ),
        Text(
          'PHP ${voucher.amountPiso}',
          style: TextStyle(
            fontSize: amountFont,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF0F172A),
          ),
        ),
        Text(
          voucher.code,
          style: TextStyle(
            fontSize: codeFont,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
            color: const Color(0xFF0F172A),
          ),
        ),
        if (cfg.safeFooter.isNotEmpty)
          Text(
            cfg.safeFooter,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9.5, color: Color(0xFF475569)),
          ),
        if (cfg.showExpiry)
          Text(
            'Exp: $expFmt',
            style: const TextStyle(fontSize: 9.5, color: Color(0xFF64748B)),
          ),
      ],
    );

    return Container(
      width: cfg.isCompactBondGrid ? 190 : 250,
      padding: EdgeInsets.all(cfg.isCompactBondGrid ? 10 : 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: const Color(0xFF64748B),
          width: 1.1,
        ),
      ),
      child: cfg.showQr
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                QrImageView(
                  data: voucher.qrPayload,
                  size: qrDim,
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.white,
                ),
                const SizedBox(width: 10),
                Expanded(child: info),
              ],
            )
          : Center(child: info),
    );
  }
}
