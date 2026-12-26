import 'package:aranestech_voucher/features/history/presentation/history_screen.dart';
import 'package:aranestech_voucher/features/voucher/data/voucher_repository.dart';
import 'package:aranestech_voucher/features/voucher/domain/voucher_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeHistoryRepo implements VoucherRepository {
  String? lastVoidedId;
  String? lastVoidedBatchId;
  String lastStatusFilter = 'all';

  @override
  Future<VoucherBatch> createVouchers({
    required int amountPiso,
    required int quantity,
    String note = '',
    String prefix = 'AT',
  }) {
    throw UnimplementedError();
  }

  @override
  Future<List<BatchSummary>> listBatches() async => [
    BatchSummary(
      batchId: 'BAT-10',
      amountPiso: 10,
      quantity: 10,
      note: 'Morning',
      createdAt: DateTime(2026, 12, 25),
      expiresAt: DateTime(2027, 1, 24),
      activeCount: 8,
      redeemedCount: 2,
      voidedCount: 0,
      expiredCount: 0,
    ),
  ];

  @override
  Future<List<VoucherItem>> listVouchers({String status = 'all', String? batchId}) async {
    lastStatusFilter = status;
    return [
      VoucherItem(
        id: 'v_active',
        code: 'AT-AAAA-2222',
        batchId: 'BAT-10',
        ownerUsername: 'opA',
        amountPiso: 10,
        status: VoucherStatus.active,
        createdAt: DateTime(2026, 12, 25),
        expiresAt: DateTime(2027, 1, 24),
      ),
      VoucherItem(
        id: 'v_redeemed',
        code: 'AT-BBBB-3333',
        batchId: 'BAT-10',
        ownerUsername: 'opA',
        amountPiso: 10,
        status: VoucherStatus.redeemed,
        createdAt: DateTime(2026, 12, 25),
        expiresAt: DateTime(2027, 1, 24),
      ),
    ];
  }

  @override
  Future<BatchVoidResult> voidBatch(String batchId) async {
    lastVoidedBatchId = batchId;
    return const BatchVoidResult(
      batchId: 'BAT-10',
      voidedCount: 8,
      skippedRedeemedCount: 2,
    );
  }

  @override
  Future<void> voidVoucher(String id) async {
    lastVoidedId = id;
  }
}

void main() {
  testWidgets('HistoryScreen supports filter chips, single void, and partial batch void feedback', (tester) async {
    final repo = _FakeHistoryRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [voucherRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: HistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BAT-10'), findsOneWidget);
    await tester.tap(find.byKey(const Key('voidBatch_BAT-10')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Void Remaining'));
    await tester.pumpAndSettle();

    expect(repo.lastVoidedBatchId, 'BAT-10');
    expect(find.text('Na-void: 8 • Redeemed (hindi na-void): 2'), findsOneWidget);

    await tester.tap(find.text('Vouchers'));
    await tester.pumpAndSettle();
    expect(find.text('AT-AAAA-2222'), findsOneWidget);

    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(repo.lastStatusFilter, 'active');

    await tester.tap(find.byKey(const Key('voidVoucher_v_active')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Void'));
    await tester.pumpAndSettle();
    expect(repo.lastVoidedId, 'v_active');
  });
}
