import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/domain/operator_session.dart';
import '../../auth/presentation/auth_controller.dart';
import 'voucher_controller.dart';
import 'voucher_receipt_sheet.dart';

class HomeCreateScreen extends ConsumerStatefulWidget {
  const HomeCreateScreen({super.key});

  @override
  ConsumerState<HomeCreateScreen> createState() => _HomeCreateScreenState();
}

class _HomeCreateScreenState extends ConsumerState<HomeCreateScreen> {
  final _amountCtrl = TextEditingController(text: '20');
  final _qtyCtrl = TextEditingController(text: '10');
  final _noteCtrl = TextEditingController();
  bool _isBatch = false;
  String? _validationError;

  static const _quickChips = [10, 20, 50, 100];

  @override
  void dispose() {
    _amountCtrl.dispose();
    _qtyCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(VoucherLimits limits) async {
    final amount = int.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount < limits.minPiso || amount > limits.maxPiso) {
      setState(() {
        _validationError =
            'Ang halaga ay dapat buong numero mula ₱${limits.minPiso} hanggang ₱${limits.maxPiso}.';
      });
      return;
    }

    final qty = _isBatch ? int.tryParse(_qtyCtrl.text.trim()) : 1;
    if (qty == null || qty < 1 || qty > limits.maxBatchSize) {
      setState(() {
        _validationError =
            'Ang dami ng batch ay dapat mula 1 hanggang ${limits.maxBatchSize} piraso.';
      });
      return;
    }

    setState(() => _validationError = null);
    final batch = await ref
        .read(voucherControllerProvider.notifier)
        .generate(
          amountPiso: amount,
          quantity: qty,
          note: _noteCtrl.text.trim(),
        );
    if (batch != null && mounted) {
      await VoucherReceiptSheet.show(context, batch.vouchers);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final createState = ref.watch(voucherControllerProvider);
    final session = auth.session;
    final limits = session?.limits ?? const VoucherLimits();
    final sales = session?.sales ?? const SalesTotals();
    final credits = session?.credits;
    final routerName = (session != null && session.routers.isNotEmpty)
        ? session.routers.first.name
        : 'Connected';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Voucher'),
        actions: [
          IconButton(
            tooltip: 'Voucher Design & Prefix',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () {
              GoRouter.maybeOf(context)?.push('/settings/voucher-design');
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(authControllerProvider.notifier).refreshSession(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (credits != null && credits.isLowSoon)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFB45309),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${credits.arawNatitira} araw na lang ang credits mo sa remote.aranestech.com.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final uri = Uri.tryParse(credits.topupUrl);
                        if (uri != null) {
                          launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      child: const Text('Top Up'),
                    ),
                  ],
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.router_rounded,
                          size: 18,
                          color: Color(0xFF0F766E),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Router: $routerName',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const Chip(
                          label: Text('0% Fee'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _MetricTile(
                          label: 'Issued',
                          value: '₱${sales.issuedPiso.round()}',
                        ),
                        const SizedBox(width: 8),
                        _MetricTile(
                          label: 'Redeemed',
                          value: '₱${sales.redeemedPiso.round()}',
                        ),
                        const SizedBox(width: 8),
                        _MetricTile(
                          label: 'Spent',
                          value: '₱${sales.spentPiso.round()}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Single')),
                        ButtonSegment(value: true, label: Text('Batch')),
                      ],
                      selected: {_isBatch},
                      onSelectionChanged: (sel) {
                        setState(() {
                          _isBatch = sel.first;
                          _validationError = null;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      children: _quickChips
                          .map(
                            (amt) => ActionChip(
                              label: Text('₱$amt'),
                              onPressed: () {
                                _amountCtrl.text = '$amt';
                                setState(() => _validationError = null);
                              },
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('amountField'),
                      controller: _amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText:
                            'Halaga (₱${limits.minPiso} - ₱${limits.maxPiso})',
                        prefixText: '₱ ',
                      ),
                    ),
                    if (_isBatch) ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('quantityField'),
                        controller: _qtyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Dami (1 - ${limits.maxBatchSize} pcs)',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteCtrl,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        counterText: '',
                      ),
                    ),
                    if (_validationError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _validationError!,
                        style: const TextStyle(color: Color(0xFFB91C1C)),
                      ),
                    ],
                    if (createState.errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        createState.errorMessage!,
                        style: const TextStyle(color: Color(0xFFB91C1C)),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('generateBtn'),
                      onPressed: createState.isSubmitting
                          ? null
                          : () => _submit(limits),
                      icon: createState.isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.qr_code_2_rounded),
                      label: Text(
                        createState.isSubmitting
                            ? 'Gumagawa...'
                            : (_isBatch
                                  ? 'Generate Batch Vouchers'
                                  : 'Generate Voucher'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
