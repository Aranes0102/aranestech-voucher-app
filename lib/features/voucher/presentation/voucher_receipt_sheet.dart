import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/voucher_models.dart';

/// Optional print launcher callback, overridden once Task 9 wires PrinterService.
typedef PrintVouchersCallback =
    Future<void> Function(BuildContext context, List<VoucherItem> vouchers);

final voucherPrintCallbackProvider = Provider<PrintVouchersCallback?>((_) => null);

class VoucherReceiptSheet extends ConsumerWidget {
  const VoucherReceiptSheet({super.key, required this.vouchers, this.title});

  final List<VoucherItem> vouchers;
  final String? title;

  static Future<void> show(
    BuildContext context,
    List<VoucherItem> vouchers, {
    String? title,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => VoucherReceiptSheet(vouchers: vouchers, title: title),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (vouchers.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Walang voucher na ipapakita.'),
      );
    }
    final isSingle = vouchers.length == 1;
    final first = vouchers.first;
    final expFmt = DateFormat('MMM d, yyyy').format(first.expiresAt.toLocal());
    final printCb = ref.watch(voucherPrintCallbackProvider);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title ??
                  (isSingle
                      ? 'Voucher Ready'
                      : 'Batch Ready (${vouchers.length} pcs)'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (isSingle) ...[
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: QrImageView(
                    data: first.qrPayload,
                    size: 168,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '₱${first.amountPiso}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SelectableText(
                first.code,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Valid until $expFmt • Redeem sa AranesTech Wallet',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ] else ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: vouchers.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final v = vouchers[i];
                    return ListTile(
                      dense: true,
                      title: Text(
                        v.code,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      trailing: Text('₱${v.amountPiso}'),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final text = vouchers.map((v) => v.code).join('\n');
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Na-copy ang code!')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final text = isSingle
                          ? 'AranesTech WiFi Voucher: ${first.code}\nHalaga: ₱${first.amountPiso}\nRedeem: ${first.qrPayload}'
                          : 'AranesTech WiFi Vouchers (${vouchers.length} pcs, ₱${first.amountPiso} each):\n${vouchers.map((v) => v.code).join('\n')}';
                      await SharePlus.instance.share(ShareParams(text: text));
                    },
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: printCb == null
                  ? null
                  : () async {
                      await printCb(context, vouchers);
                    },
              icon: const Icon(Icons.print_rounded),
              label: Text(
                isSingle
                    ? 'Print (PT-210 / Fun Print / PDF)'
                    : 'Print Batch (PDF / Thermal)',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
