import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/billing_repository.dart';
import '../domain/billing_models.dart';
import 'billing_controller.dart';
import 'topup_pay_screen.dart';

final _number = NumberFormat.decimalPattern('en_US');
const _muted = Color(0xFF64748B);
const _warn = Color(0xFFB45309);
const _bad = Color(0xFFB91C1C);
const _good = Color(0xFF0F766E);

String _count(int n, String noun) =>
    '${_number.format(n)} $noun${n == 1 ? '' : 's'}';

enum LedgerFilter { all, topups, used }

class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key});

  @override
  ConsumerState<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends ConsumerState<BillingScreen> {
  final _amountCtrl = TextEditingController();
  LedgerFilter _filter = LedgerFilter.all;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final data = await ref.read(billingControllerProvider.notifier).load();
    if (data == null || !mounted) return;
    if (_amountCtrl.text.isEmpty && data.topup.suggestedPiso > 0) {
      setState(() => _amountCtrl.text = '${data.topup.suggestedPiso}');
    }
    // Keeps the gate and the low-credit notice in step with the real balance.
    final known = ref.read(authControllerProvider).session?.credits;
    if (known != null &&
        (known.aktibo != data.credits.active ||
            known.kredito.round() != data.credits.balance)) {
      await ref.read(authControllerProvider.notifier).refreshSession();
    }
  }

  Future<void> _openPayment(TopupOrder order) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => TopupPayScreen(order: order)),
    );
    if (mounted) await _reload();
  }

  Future<void> _pay(BillingData data, int piso) async {
    FocusScope.of(context).unfocus();
    setState(() => _opening = true);
    try {
      final credits = data.topup.creditsFor(piso);
      final now = DateTime.now();
      TopupOrder? order;
      for (final o in data.orders) {
        if (o.status == PaymentStatus.awaitingReceipt &&
            o.piso == piso &&
            o.credits == credits &&
            (o.expiresAt?.isAfter(now.add(const Duration(hours: 1))) ??
                false)) {
          order = o;
          break;
        }
      }
      order ??= await ref.read(billingRepositoryProvider).createOrder(piso);
      if (mounted) await _openPayment(order);
    } on BillingException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(billingControllerProvider);
    final data = state.data;

    return Scaffold(
      appBar: AppBar(title: const Text('Billing')),
      body: data == null
          ? _EmptyState(error: state.errorMessage, onRetry: _reload)
          : RefreshIndicator(
              onRefresh: _reload,
              child: _content(data, state.errorMessage),
            ),
    );
  }

  Widget _content(BillingData data, String? error) {
    final entries = data.ledger
        .where(
          (e) => switch (_filter) {
            LedgerFilter.all => true,
            LedgerFilter.topups => !e.isDailyUse,
            LedgerFilter.used => e.isDailyUse,
          },
        )
        .toList();
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));
    final payments = data.orders
        .where(
          (o) =>
              o.status == PaymentStatus.awaitingReceipt ||
              o.status == PaymentStatus.checking ||
              (o.status == PaymentStatus.rejected &&
                  (o.createdAt?.isAfter(weekAgo) ?? false)),
        )
        .toList();

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverList.list(
            children: [
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Showing the last loaded data. $error',
                    style: const TextStyle(color: _warn, fontSize: 12.5),
                  ),
                ),
              _CreditsCard(credits: data.credits),
              const SizedBox(height: 14),
              if (payments.isNotEmpty) ...[
                _PaymentsCard(
                  payments: payments,
                  onContinue: _opening ? null : _openPayment,
                ),
                const SizedBox(height: 14),
              ],
              _topupCard(data),
              const SizedBox(height: 20),
              const Text(
                'Ledger',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (f, label) in const [
                      (LedgerFilter.all, 'All'),
                      (LedgerFilter.topups, 'Top-ups'),
                      (LedgerFilter.used, 'Used'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Nothing here yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted),
                  ),
                ),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (_, i) => _LedgerRow(entry: entries[i]),
          ),
        ),
      ],
    );
  }

  Widget _topupCard(BillingData data) {
    final t = data.topup;
    if (!t.enabled) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Top-up is closed for now. Please try again later.'),
        ),
      );
    }
    final piso = int.tryParse(_amountCtrl.text);
    final ok = t.accepts(piso);
    final credits = ok ? t.creditsFor(piso!) : 0;
    final perDay = data.credits.perDay;
    final suggestedIsTier = t.tiers.any((x) => x.piso == t.suggestedPiso);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Top Up',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final x in t.tiers)
                  ChoiceChip(
                    label: Text('₱${x.piso} = ${_number.format(x.credits)}'),
                    selected: piso == x.piso,
                    onSelected: (_) =>
                        setState(() => _amountCtrl.text = '${x.piso}'),
                  ),
                if (perDay > 0 && t.suggestedPiso > 0 && !suggestedIsTier)
                  ChoiceChip(
                    label: Text('₱${t.suggestedPiso} = about 1 month'),
                    selected: piso == t.suggestedPiso,
                    onSelected: (_) =>
                        setState(() => _amountCtrl.text = '${t.suggestedPiso}'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('topupAmountField'),
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '₱ ',
                errorText: _amountCtrl.text.isEmpty || ok
                    ? null
                    : 'Enter ₱${t.minPiso} to ₱${_number.format(t.maxPiso)}.',
              ),
            ),
            if (ok) ...[
              const SizedBox(height: 10),
              Text(
                'You get ${_count(credits, 'credit')}'
                '${perDay > 0 ? ', about ${_count(credits ~/ perDay, 'day')}' : ''}.',
                key: const Key('topupPreview'),
                style: const TextStyle(
                  color: _good,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('payBtn'),
              onPressed: ok && !_opening ? () => _pay(data, piso!) : null,
              icon: const Icon(Icons.qr_code_2_rounded),
              label: Text(_opening ? 'Opening...' : 'Pay with GCash QR'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.error, required this.onRetry});
  final String? error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    if (error == null) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error!, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditsCard extends StatelessWidget {
  const _CreditsCard({required this.credits});
  final BillingCredits credits;

  @override
  Widget build(BuildContext context) {
    final c = credits;
    final (label, color) = !c.active
        ? ('Out of credits', _bad)
        : c.isLow
        ? ('Low', _warn)
        : ('Active', _good);
    final days = c.daysLeft;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('VPN Credits', style: TextStyle(color: _muted)),
                ),
                Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            Text(
              _number.format(c.balance),
              key: const Key('creditBalance'),
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.bold,
                color: AppTheme.navy,
              ),
            ),
            Text(
              c.perDay > 0
                  ? '${_count(c.perDay, 'credit')} per day for ${_count(c.routers, 'router')}'
                  : 'No router is using credits.',
            ),
            if (days != null) ...[
              const SizedBox(height: 2),
              Text(
                days > 0
                    ? 'About ${_count(days, 'day')} left'
                    : 'Not enough for the next day. Top up now.',
                style: TextStyle(
                  color: c.isLow || !c.active ? color : _muted,
                  fontWeight: c.isLow || !c.active ? FontWeight.w600 : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentsCard extends StatelessWidget {
  const _PaymentsCard({required this.payments, required this.onContinue});
  final List<TopupOrder> payments;
  final void Function(TopupOrder)? onContinue;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Payments',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            for (final o in payments)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '₱${o.piso} for ${_count(o.credits, 'credit')}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            switch (o.status) {
                              PaymentStatus.checking =>
                                'Receipt received. Waiting for review.',
                              PaymentStatus.rejected =>
                                o.reason.isEmpty
                                    ? 'Not accepted'
                                    : 'Not accepted: ${o.reason}',
                              _ =>
                                o.expiresAt == null
                                    ? 'No receipt yet'
                                    : 'No receipt yet. Open until ${DateFormat('MMM d, h:mm a').format(o.expiresAt!)}.',
                            },
                            style: TextStyle(
                              fontSize: 12.5,
                              color: o.status == PaymentStatus.rejected
                                  ? _bad
                                  : _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (o.status == PaymentStatus.awaitingReceipt)
                      TextButton(
                        onPressed: onContinue == null
                            ? null
                            : () => onContinue!(o),
                        child: const Text('Continue'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry});
  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final detail = [
      if (e.date != null) DateFormat('MMM d, y').format(e.date!),
      if (e.isDailyUse && e.routers > 0) _count(e.routers, 'router'),
      if (e.isDailyUse && e.days > 1) _count(e.days, 'day'),
    ].join(' • ');

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  detail,
                  style: const TextStyle(fontSize: 12.5, color: _muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${e.credits > 0 ? '+' : ''}${_number.format(e.credits)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: e.credits > 0 ? _good : AppTheme.navy,
                ),
              ),
              Text(
                'Balance ${_number.format(e.balance)}',
                style: const TextStyle(fontSize: 12.5, color: _muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
