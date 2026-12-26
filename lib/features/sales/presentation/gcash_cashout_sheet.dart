import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/sales_repository.dart';
import '../domain/sales_models.dart';

class GcashCashoutSheet extends ConsumerStatefulWidget {
  const GcashCashoutSheet({super.key, required this.summary});

  final GcashWalletSummary summary;

  static Future<bool?> show(
    BuildContext context, {
    required GcashWalletSummary summary,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => GcashCashoutSheet(summary: summary),
    );
  }

  @override
  ConsumerState<GcashCashoutSheet> createState() => _GcashCashoutSheetState();
}

class _GcashCashoutSheetState extends ConsumerState<GcashCashoutSheet> {
  final _amountCtrl = TextEditingController();
  final _numCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  late bool _hasPin;
  bool _pinOtpSent = false;
  String _pinOtpEmail = '';
  CashoutRequestChallenge? _challenge;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _hasPin = widget.summary.mayPin;
    _numCtrl.text = widget.summary.gcashNumber;
    _nameCtrl.text = widget.summary.gcashName;
    final defaultAmt = widget.summary.withdrawable >= widget.summary.minCashout
        ? widget.summary.withdrawable.floor()
        : widget.summary.minCashout;
    _amountCtrl.text = '$defaultAmt';
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _numCtrl.dispose();
    _nameCtrl.dispose();
    _pinCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendPinOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final email = await ref.read(salesRepositoryProvider).requestPinOtp();
      if (!mounted) return;
      setState(() {
        _pinOtpSent = true;
        _pinOtpEmail = email;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _savePin() async {
    final otp = _otpCtrl.text.trim();
    final pin = _pinCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() => _error = 'Ilagay ang 6-digit OTP code mula sa email.');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      setState(() => _error = 'Anim na numero (6 digits) ang GCash PIN.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(salesRepositoryProvider).setGcashPin(code: otp, pin: pin);
      if (!mounted) return;
      _otpCtrl.clear();
      setState(() {
        _hasPin = true;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _submitStep1() async {
    final amt = int.tryParse(_amountCtrl.text.trim()) ?? 0;
    final numStr = _numCtrl.text.trim();
    final nameStr = _nameCtrl.text.trim();
    final pin = _pinCtrl.text.trim();
    if (amt < widget.summary.minCashout) {
      setState(
        () => _error = '₱${widget.summary.minCashout} ang minimum cash out.',
      );
      return;
    }
    if (amt > widget.summary.withdrawable) {
      setState(
        () => _error =
            'Lampas sa Withdrawable balance (₱${widget.summary.withdrawable.toStringAsFixed(0)}).',
      );
      return;
    }
    if (!RegExp(r'^09\d{9}$').hasMatch(numStr)) {
      setState(
        () => _error = 'Ang GCash number ay 11 digits na nagsisimula sa 09.',
      );
      return;
    }
    if (nameStr.isEmpty) {
      setState(() => _error = 'Ilagay ang pangalan sa GCash account.');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      setState(() => _error = 'Ilagay ang 6-digit GCash PIN.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ch = await ref
          .read(salesRepositoryProvider)
          .requestCashout(
            amountPiso: amt,
            pin: pin,
            gcashNumber: numStr,
            gcashName: nameStr,
          );
      if (!mounted) return;
      _otpCtrl.clear();
      setState(() {
        _challenge = ch;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() => _error = 'Ilagay ang 6-digit OTP code mula sa email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final net = await ref.read(salesRepositoryProvider).verifyCashout(code: otp);
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cash Out submitted! Matatanggap: ₱$net (hinihintay)'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final parsedAmt = int.tryParse(_amountCtrl.text.trim()) ?? 0;
    final netPreview = (parsedAmt - widget.summary.cashoutFee).clamp(0, 9999999);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                !_hasPin
                    ? 'Magtakda ng GCash PIN'
                    : (_challenge != null
                          ? 'Verify Email OTP'
                          : 'Request GCash Cash Out'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              if (!_hasPin) ...[
                const Text(
                  'Kailangan muna ng 6-digit GCash PIN para protektahan ang cash out mo. Magpapadala kami ng code sa email mo.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 12),
                if (!_pinOtpSent)
                  FilledButton(
                    onPressed: _busy ? null : _sendPinOtp,
                    child: Text(_busy ? 'Nagpapadala...' : 'Ipadala ang Email OTP'),
                  )
                else ...[
                  Text(
                    'Naipadala ang code sa $_pinOtpEmail',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF0F766E)),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _otpCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: '6-Digit Email OTP',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _pinCtrl,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Bagong 6-Digit GCash PIN',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy ? null : _savePin,
                    child: Text(_busy ? 'Sine-save...' : 'I-save ang PIN'),
                  ),
                ],
              ] else if (_challenge != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Text(
                    'Code naipadala sa ${_challenge!.email}\n'
                    'Halaga: ₱${_challenge!.hiningi} • Fee: ₱${_challenge!.bayad}\n'
                    'Matatanggap: ₱${_challenge!.matatanggap}',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF166534)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('cashoutOtpField'),
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: '6-Digit Email OTP',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('cashoutVerifyBtn'),
                  onPressed: _busy ? null : _verifyOtp,
                  child: Text(_busy ? 'Vine-verify...' : 'Kumpirmahin ang Cash Out'),
                ),
              ] else ...[
                Text(
                  'Withdrawable: ₱${widget.summary.withdrawable.toStringAsFixed(0)} • '
                  'Min: ₱${widget.summary.minCashout} • Fee: ₱${widget.summary.cashoutFee}',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('cashoutAmountField'),
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Halaga (PHP)',
                    prefixText: '₱ ',
                    helperText: 'Matatanggap: ₱$netPreview',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('cashoutNumberField'),
                  controller: _numCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 11,
                  decoration: const InputDecoration(
                    labelText: 'GCash Number (09...)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('cashoutNameField'),
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Pangalan sa GCash Account',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('cashoutPinField'),
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: '6-Digit GCash PIN',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('cashoutSubmitBtn'),
                  onPressed: _busy ? null : _submitStep1,
                  child: Text(
                    _busy ? 'Nagpapadala...' : 'Ipadala ang OTP & Mag-request',
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
