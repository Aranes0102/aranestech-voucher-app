import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/sales_models.dart';
import 'gcash_cashout_sheet.dart';
import 'sales_chart_widget.dart';
import 'sales_controller.dart';

class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(salesControllerProvider.notifier).load();
      }
    });
  }

  String _peso(double v) =>
      v % 1 == 0 ? '₱${v.toInt()}' : '₱${v.toStringAsFixed(2)}';

  String _shortTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$m/$d $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(salesControllerProvider);
    final ctrl = ref.read(salesControllerProvider.notifier);
    final data = state.data;

    return Scaffold(
      appBar: AppBar(title: const Text('Sales Analytics')),
      body: RefreshIndicator(
        onRefresh: () => ctrl.load(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Period pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: SalesPeriod.values.map((p) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(p.label),
                        selected: state.period == p,
                        onSelected: (_) => ctrl.load(period: p),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),
              // Router filter dropdown
              if (data != null && data.routers.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('${state.routerId ?? 'ALL'}-${data.routers.length}'),
                    initialValue: state.routerId ?? '',
                    decoration: const InputDecoration(
                      labelText: 'Router',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Lahat ng Router'),
                      ),
                      for (final r in data.routers)
                        DropdownMenuItem(
                          value: r.routerId,
                          child: Text(r.routerLabel),
                        ),
                    ],
                    onChanged: (val) {
                      if (val == null || val.isEmpty) {
                        ctrl.load(clearRouter: true);
                      } else {
                        ctrl.load(routerId: val);
                      }
                    },
                  ),
                ),
              // Sub-tabs
              SegmentedButton<SalesSubTab>(
                segments: const [
                  ButtonSegment(
                    value: SalesSubTab.overview,
                    label: Text('All'),
                  ),
                  ButtonSegment(
                    value: SalesSubTab.coins,
                    label: Text('Coins'),
                  ),
                  ButtonSegment(
                    value: SalesSubTab.gcash,
                    label: Text('GCash'),
                  ),
                  ButtonSegment(
                    value: SalesSubTab.voucher,
                    label: Text('Voucher'),
                  ),
                ],
                selected: {state.subTab},
                onSelectionChanged: (sel) => ctrl.setSubTab(sel.first),
              ),
              const SizedBox(height: 12),
              if (state.isLoading && data == null)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (state.errorMessage != null && data == null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      state.errorMessage!,
                      style: const TextStyle(color: Color(0xFFB91C1C)),
                    ),
                  ),
                )
              else if (data != null) ...[
                if (state.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      state.errorMessage!,
                      style: const TextStyle(
                        color: Color(0xFFB91C1C),
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                switch (state.subTab) {
                  SalesSubTab.overview => _buildOverview(data),
                  SalesSubTab.coins => _buildCoins(data),
                  SalesSubTab.gcash => _buildGcash(context, data, ctrl),
                  SalesSubTab.voucher => _buildVoucher(data),
                },
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverview(SalesAnalyticsData data) {
    final t = data.totals;
    final sum = t.totalAmount > 0 ? t.totalAmount : 1.0;
    final coinPct = (t.coinsAmount / sum * 100).round();
    final gcPct = (t.gcashAmount / sum * 100).round();
    final vPct = (t.voucherAmount / sum * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Sales (${data.periodLabel})',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
                Text(
                  _peso(t.totalAmount),
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        if (t.coinsAmount > 0)
                          Expanded(
                            flex: (t.coinsAmount * 100).round(),
                            child: Container(color: SalesChartColors.coins),
                          ),
                        if (t.gcashAmount > 0)
                          Expanded(
                            flex: (t.gcashAmount * 100).round(),
                            child: Container(color: SalesChartColors.gcash),
                          ),
                        if (t.voucherAmount > 0)
                          Expanded(
                            flex: (t.voucherAmount * 100).round(),
                            child: Container(color: SalesChartColors.voucher),
                          ),
                        if (t.totalAmount <= 0)
                          Expanded(
                            child: Container(color: const Color(0xFFE2E8F0)),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _MiniMetric(
                      label: 'Coins ($coinPct%)',
                      value: _peso(t.coinsAmount),
                      color: SalesChartColors.coins,
                    ),
                    const SizedBox(width: 6),
                    _MiniMetric(
                      label: 'GCash ($gcPct%)',
                      value: _peso(t.gcashAmount),
                      color: SalesChartColors.gcash,
                    ),
                    const SizedBox(width: 6),
                    _MiniMetric(
                      label: 'Voucher ($vPct%)',
                      value: _peso(t.voucherAmount),
                      color: SalesChartColors.voucher,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: SalesChartWidget(
              series: data.series,
              mode: SalesSubTab.overview,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Per-Router Breakdown',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 6),
        if (data.routers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Wala pang router sa account mo.'),
            ),
          )
        else
          for (final r in data.routers)
            Card(
              child: ListTile(
                title: Text(
                  r.routerLabel,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Coins ${_peso(r.coinsAmount)} · '
                  'GCash ${_peso(r.gcashAmount)} · '
                  'Voucher ${_peso(r.voucherAmount)}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Text(
                  _peso(r.totalAmount),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildCoins(SalesAnalyticsData data) {
    final t = data.totals;
    final sorted = [...data.routers]
      ..sort((a, b) => b.coinsAmount.compareTo(a.coinsAmount));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _MiniMetric(
                  label: 'Coins Sales',
                  value: _peso(t.coinsAmount),
                  color: SalesChartColors.coins,
                ),
                const SizedBox(width: 8),
                _MiniMetric(
                  label: 'Barya Count',
                  value: '${t.coinsCount}',
                  color: const Color(0xFF475569),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: SalesChartWidget(
              series: data.series,
              mode: SalesSubTab.coins,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Ranking per Router',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 6),
        for (final r in sorted)
          Card(
            child: ListTile(
              title: Text(r.routerLabel),
              subtitle: Text('${r.coinsCount} barya'),
              trailing: Text(
                _peso(r.coinsAmount),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: SalesChartColors.coins,
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        _RecentLogsCard(
          title: 'Recent Coin Drops',
          items: data.recentCoins,
          formatPeso: _peso,
          formatTime: _shortTime,
        ),
      ],
    );
  }

  Widget _buildGcash(
    BuildContext context,
    SalesAnalyticsData data,
    SalesController ctrl,
  ) {
    final g = data.gcashSummary;
    final sorted = [...data.routers]
      ..sort((a, b) => b.gcashAmount.compareTo(a.gcashAmount));

    return Column(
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
                    _MiniMetric(
                      label: 'Incoming',
                      value: _peso(g.incoming),
                      color: const Color(0xFFB45309),
                    ),
                    const SizedBox(width: 6),
                    _MiniMetric(
                      label: 'Withdrawable',
                      value: _peso(g.withdrawable),
                      color: SalesChartColors.gcash,
                    ),
                    const SizedBox(width: 6),
                    _MiniMetric(
                      label: 'Pending',
                      value: _peso(g.pending),
                      color: const Color(0xFF64748B),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('requestCashoutBtn'),
                  onPressed: g.canRequestCashout
                      ? () async {
                          final ok = await GcashCashoutSheet.show(
                            context,
                            summary: g,
                          );
                          if (ok == true) {
                            await ctrl.load();
                          }
                        }
                      : null,
                  icon: const Icon(Icons.account_balance_wallet_rounded),
                  label: Text(
                    g.pending > 0
                        ? 'May Pending Cash Out (${_peso(g.pending)})'
                        : 'Request GCash Cash Out',
                  ),
                ),
                if (g.pending <= 0 && g.withdrawable < g.minCashout)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Minimum ₱${g.minCashout} withdrawable para mag-cash out (Fee: ₱${g.cashoutFee}).',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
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
            child: SalesChartWidget(
              series: data.series,
              mode: SalesSubTab.gcash,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'GCash Sales per Router',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 6),
        for (final r in sorted)
          Card(
            child: ListTile(
              title: Text(r.routerLabel),
              subtitle: Text('${r.gcashCount} txn'),
              trailing: Text(
                _peso(r.gcashAmount),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: SalesChartColors.gcash,
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        _RecentLogsCard(
          title: 'GCash & Cash Out History',
          items: data.recentGcash,
          formatPeso: _peso,
          formatTime: _shortTime,
        ),
      ],
    );
  }

  Widget _buildVoucher(SalesAnalyticsData data) {
    final vo = data.voucherOverview;
    final sorted = [...data.routers]
      ..sort(
        (a, b) => (b.voucherAmount + b.redeemedCount).compareTo(
          a.voucherAmount + a.redeemedCount,
        ),
      );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _MiniMetric(
                  label: 'Issued',
                  value: _peso(vo.issuedPiso),
                  color: const Color(0xFF334155),
                ),
                const SizedBox(width: 6),
                _MiniMetric(
                  label: 'Redeemed',
                  value: _peso(vo.redeemedPiso),
                  color: SalesChartColors.voucher,
                ),
                const SizedBox(width: 6),
                _MiniMetric(
                  label: 'Spent',
                  value: _peso(vo.spentPiso),
                  color: const Color(0xFF047857),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: SalesChartWidget(
              series: data.series,
              mode: SalesSubTab.voucher,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Voucher per Router (Redeem & Spend)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 6),
        for (final r in sorted)
          Card(
            child: ListTile(
              title: Text(r.routerLabel),
              subtitle: Text(
                '${r.redeemedCount} redeemed • ${r.voucherCount} spent',
              ),
              trailing: Text(
                _peso(r.voucherAmount),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: SalesChartColors.voucher,
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        _RecentLogsCard(
          title: 'Recent Voucher Spends',
          items: data.recentVoucher,
          formatPeso: _peso,
          formatTime: _shortTime,
        ),
      ],
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentLogsCard extends StatelessWidget {
  const _RecentLogsCard({
    required this.title,
    required this.items,
    required this.formatPeso,
    required this.formatTime,
  });

  final String title;
  final List<SalesLogItem> items;
  final String Function(double) formatPeso;
  final String Function(String) formatTime;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              const Text(
                'Wala pang records.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
              )
            else
              for (final item in items.take(20))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title.isNotEmpty
                                  ? item.title
                                  : item.routerLabel,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              [
                                formatTime(item.timestamp),
                                if (item.routerLabel.isNotEmpty &&
                                    item.routerLabel != item.title)
                                  item.routerLabel,
                                if (item.status.isNotEmpty) item.status,
                              ].where((s) => s.isNotEmpty).join(' • '),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${item.isCashout ? '-' : ''}${formatPeso(item.amount)}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: item.isCashout
                              ? const Color(0xFFB91C1C)
                              : const Color(0xFF0F172A),
                        ),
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
