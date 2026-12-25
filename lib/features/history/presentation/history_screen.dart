import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../voucher/domain/voucher_models.dart';
import '../../voucher/presentation/voucher_receipt_sheet.dart';
import 'history_controller.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  static const _filters = [
    ('all', 'All'),
    ('active', 'Active'),
    ('redeemed', 'Redeemed'),
    ('voided', 'Voided'),
    ('expired', 'Expired'),
  ];

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(historyControllerProvider.notifier).load();
    });
  }

  Future<void> _confirmVoidBatch(BatchSummary batch) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Void ${batch.batchId}?'),
        content: Text(
          'I-void ang ${batch.activeCount} active voucher(s). Ang mga na-redeem (${batch.redeemedCount}) ay hindi magagalaw.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Void Remaining'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await ref
        .read(historyControllerProvider.notifier)
        .voidBatch(batch.batchId);
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Na-void: ${res.voidedCount} • Redeemed (hindi na-void): ${res.skippedRedeemedCount}',
          ),
        ),
      );
    }
  }

  Future<void> _confirmVoidVoucher(VoucherItem v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Void ${v.code}?'),
        content: const Text(
          'Kanselahin ang voucher na ito? Hindi na ito puwedeng i-redeem ng Suki.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Void'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(historyControllerProvider.notifier).voidSingle(v.id);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(historyControllerProvider);
    final fmt = DateFormat('MMM d, h:mm a');

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('History'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Batches'),
              Tab(text: 'Vouchers'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (st.errorMessage != null && st.errorMessage!.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                color: const Color(0xFFFEF2F2),
                child: Text(
                  st.errorMessage!,
                  style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12.5),
                ),
              ),
            Expanded(
              child: TabBarView(
          children: [
            // --- Batches tab ---
            RefreshIndicator(
              onRefresh: () =>
                  ref.read(historyControllerProvider.notifier).load(),
              child: st.isLoading && st.batches.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : st.batches.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 80),
                        Center(child: Text('Wala pang nagawang batches.')),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: st.batches.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final b = st.batches[i];
                        return Card(
                          child: ListTile(
                            title: Text(
                              b.batchId,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '₱${b.amountPiso} × ${b.quantity} • ${fmt.format(b.createdAt.toLocal())}\n'
                              'Active: ${b.activeCount} • Redeemed: ${b.redeemedCount} • Void: ${b.voidedCount}',
                            ),
                            isThreeLine: true,
                            onTap: () async {
                              try {
                                final list = await ref
                                    .read(historyControllerProvider.notifier)
                                    .loadBatchVouchers(b.batchId);
                                if (context.mounted) {
                                  await VoucherReceiptSheet.show(
                                    context,
                                    list,
                                    title: b.batchId,
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        e.toString().replaceFirst(
                                          'Bad state: ',
                                          '',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            trailing: b.activeCount > 0
                                ? IconButton(
                                    key: Key('voidBatch_${b.batchId}'),
                                    tooltip: 'Void Remaining',
                                    icon: const Icon(
                                      Icons.cancel_outlined,
                                      color: Color(0xFFB91C1C),
                                    ),
                                    onPressed: () => _confirmVoidBatch(b),
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
            ),

            // --- Vouchers tab ---
            Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                  child: Row(
                    children: _filters.map((entry) {
                      final (val, label) = entry;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: st.statusFilter == val,
                          onSelected: (_) => ref
                              .read(historyControllerProvider.notifier)
                              .load(status: val),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () =>
                        ref.read(historyControllerProvider.notifier).load(),
                    child: st.isLoading && st.vouchers.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                        : st.vouchers.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 80),
                              Center(child: Text('Walang voucher sa filter na ito.')),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: st.vouchers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final v = st.vouchers[i];
                              final statusColor = switch (v.status) {
                                VoucherStatus.active => const Color(0xFF0F766E),
                                VoucherStatus.redeemed =>
                                  const Color(0xFF1D4ED8),
                                VoucherStatus.voided => const Color(0xFFB91C1C),
                                VoucherStatus.expired =>
                                  const Color(0xFF64748B),
                              };
                              return Card(
                                child: ListTile(
                                  title: Text(
                                    v.code,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '₱${v.amountPiso} • ${v.status.name.toUpperCase()}',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  onTap: () =>
                                      VoucherReceiptSheet.show(context, [v]),
                                  trailing: v.status == VoucherStatus.active
                                      ? IconButton(
                                          key: Key('voidVoucher_${v.id}'),
                                          tooltip: 'Void',
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: Color(0xFFB91C1C),
                                          ),
                                          onPressed: () =>
                                              _confirmVoidVoucher(v),
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ],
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
