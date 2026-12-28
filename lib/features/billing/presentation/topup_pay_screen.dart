import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/billing_repository.dart';
import '../data/device_images.dart';
import '../domain/billing_models.dart';

const _maxReceiptBytes = 5 * 1024 * 1024;
const _errorColor = Color(0xFFB91C1C);

Uint8List? decodeDataUrl(String url) {
  final comma = url.indexOf(',');
  if (!url.startsWith('data:image/') || comma < 0) return null;
  try {
    return base64Decode(url.substring(comma + 1));
  } on FormatException {
    return null;
  }
}

class TopupPayScreen extends ConsumerStatefulWidget {
  const TopupPayScreen({super.key, required this.order});
  final TopupOrder order;

  @override
  ConsumerState<TopupPayScreen> createState() => _TopupPayScreenState();
}

class _TopupPayScreenState extends ConsumerState<TopupPayScreen> {
  final _last4Ctrl = TextEditingController();
  GcashQr? _qr;
  Uint8List? _qrImage;
  String? _qrError;
  Uint8List? _receipt;
  bool _submitting = false;
  String? _error;
  PaymentStatus _status = PaymentStatus.awaitingReceipt;

  TopupOrder get _order => widget.order;

  @override
  void initState() {
    super.initState();
    _loadQr();
  }

  @override
  void dispose() {
    _last4Ctrl.dispose();
    super.dispose();
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadQr() async {
    try {
      final qr = await ref.read(billingRepositoryProvider).fetchQr();
      if (!mounted) return;
      setState(() {
        _qr = qr;
        _qrImage = decodeDataUrl(qr.qrDataUrl);
        _qrError = null;
      });
    } on BillingException catch (e) {
      if (mounted) setState(() => _qrError = e.message);
    }
  }

  Future<void> _saveQr() async {
    try {
      await ref.read(saveToGalleryProvider)(_qrImage!);
      _say('QR saved. In GCash, open Pay QR and upload it from your photos.');
    } catch (_) {
      _say('Could not save the QR. Take a screenshot instead.');
    }
  }

  Future<void> _pickReceipt() async {
    try {
      final bytes = await ref.read(receiptPickerProvider)();
      if (bytes == null || !mounted) return;
      setState(() {
        if (bytes.length > _maxReceiptBytes) {
          _error = 'The image is over 5 MB. Use a screenshot of the receipt.';
        } else {
          _receipt = bytes;
          _error = null;
        }
      });
    } catch (_) {
      _say('Could not open your photos.');
    }
  }

  Future<void> _submit() async {
    final last4 = _last4Ctrl.text;
    if (_receipt == null) {
      setState(() => _error = 'Add your GCash receipt first.');
      return;
    }
    if (last4.length != 4) {
      setState(
        () => _error = 'Enter the last 4 digits of the reference number.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    final repo = ref.read(billingRepositoryProvider);
    PaymentStatus? status;
    String? error;
    try {
      status = await repo.submitReceipt(
        orderId: _order.id,
        last4Ref: last4,
        receipt: _receipt!,
      );
    } on BillingException catch (e) {
      error = e.message;
      if (e.outcomeUnknown) {
        status = await _readStatus(repo);
        if (status == null || status == PaymentStatus.awaitingReceipt) {
          status = null;
          error = 'We could not confirm that your receipt arrived. Do not pay again. Wait a minute, then tap Submit.';
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _error = error;
      if (status != null) {
        _status = status;
        _error = null;
      }
    });
  }

  Future<PaymentStatus?> _readStatus(BillingRepository repo) async {
    try {
      final data = await repo.fetchBilling();
      for (final o in data.orders) {
        if (o.id == _order.id) return o.status;
      }
    } on BillingException {
      // Still unknown.
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Pay ₱${_order.piso}')),
      body: SafeArea(
        child: _status == PaymentStatus.awaitingReceipt
            ? _form()
            : _Result(order: _order, status: _status),
      ),
    );
  }

  Widget _form() {
    final expires = _order.expiresAt;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '₱${_order.piso} for ${NumberFormat.decimalPattern('en_US').format(_order.credits)} credits',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        if (expires != null)
          Text(
            'Send your receipt before ${DateFormat('MMM d, h:mm a').format(expires)}.',
            style: const TextStyle(color: Color(0xFF64748B)),
          ),
        const SizedBox(height: 14),
        _Step(
          title: '1. Pay exactly ₱${_order.piso} in GCash',
          child: _qrBox(),
        ),
        const SizedBox(height: 14),
        _Step(
          title: '2. Send your receipt',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_receipt != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    _receipt!,
                    height: 180,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Text('No preview for this image.'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                key: const Key('pickReceiptBtn'),
                onPressed: _submitting ? null : _pickReceipt,
                icon: const Icon(Icons.receipt_long_rounded),
                label: Text(
                  _receipt == null ? 'Choose receipt image' : 'Change image',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('last4Field'),
                controller: _last4Ctrl,
                enabled: !_submitting,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(
                  labelText: 'Last 4 digits of Ref. No.',
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: _errorColor)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('submitReceiptBtn'),
          onPressed: _submitting ? null : _submit,
          child: Text(
            _submitting ? 'Checking receipt, please wait...' : 'Submit',
          ),
        ),
      ],
    );
  }

  Widget _qrBox() {
    final qr = _qr;
    if (_qrError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_qrError!, style: const TextStyle(color: _errorColor)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loadQr,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      );
    }
    if (qr == null) return const Center(child: CircularProgressIndicator());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_qrImage != null) ...[
          Image.memory(
            _qrImage!,
            key: const Key('gcashQr'),
            height: 240,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Text('The QR could not be shown. Use the number below.'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('saveQrBtn'),
            onPressed: _saveQr,
            icon: const Icon(Icons.save_rounded),
            label: const Text('Save QR to photos'),
          ),
        ],
        if (qr.number.isNotEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  [qr.number, if (qr.name.isNotEmpty) qr.name].join('\n'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: qr.number));
                  _say('Number copied.');
                },
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copy'),
              ),
            ],
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.order, required this.status});
  final TopupOrder order;
  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final credits = NumberFormat.decimalPattern('en_US').format(order.credits);
    final (icon, color, title, message) = switch (status) {
      PaymentStatus.accepted => (
        Icons.check_circle_outline,
        const Color(0xFF0F766E),
        'Payment accepted',
        '$credits credits were added to your balance.',
      ),
      PaymentStatus.expired => (
        Icons.warning_amber_rounded,
        const Color(0xFFB45309),
        'This payment has expired',
        'If you already paid, contact AranesTech and keep your receipt.',
      ),
      PaymentStatus.rejected || PaymentStatus.reversed => (
        Icons.cancel_outlined,
        _errorColor,
        'Payment not accepted',
        'Contact AranesTech and keep your receipt.',
      ),
      _ => (
        Icons.hourglass_top_rounded,
        const Color(0xFFB45309),
        'Receipt received',
        'We will review it first. Your $credits credits are added once it is approved. Do not pay again.',
      ),
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 64, color: color),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to Billing'),
            ),
          ],
        ),
      ),
    );
  }
}
