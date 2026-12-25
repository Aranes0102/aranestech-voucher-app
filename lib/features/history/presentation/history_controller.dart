import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../voucher/data/voucher_repository.dart';
import '../../voucher/domain/voucher_models.dart';

class HistoryState {
  const HistoryState({
    this.isLoading = false,
    this.statusFilter = 'all',
    this.batches = const [],
    this.vouchers = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final String statusFilter;
  final List<BatchSummary> batches;
  final List<VoucherItem> vouchers;
  final String? errorMessage;

  HistoryState copyWith({
    bool? isLoading,
    String? statusFilter,
    List<BatchSummary>? batches,
    List<VoucherItem>? vouchers,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HistoryState(
      isLoading: isLoading ?? this.isLoading,
      statusFilter: statusFilter ?? this.statusFilter,
      batches: batches ?? this.batches,
      vouchers: vouchers ?? this.vouchers,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final historyControllerProvider =
    NotifierProvider<HistoryController, HistoryState>(HistoryController.new);

class HistoryController extends Notifier<HistoryState> {
  @override
  HistoryState build() => const HistoryState();

  Future<void> load({String? status}) async {
    final filter = status ?? state.statusFilter;
    state = state.copyWith(isLoading: true, statusFilter: filter, clearError: true);
    try {
      final repo = ref.read(voucherRepositoryProvider);
      final batches = await repo.listBatches();
      final vouchers = await repo.listVouchers(status: filter);
      state = HistoryState(
        statusFilter: filter,
        batches: batches,
        vouchers: vouchers,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }

  Future<List<VoucherItem>> loadBatchVouchers(String batchId) {
    return ref.read(voucherRepositoryProvider).listVouchers(batchId: batchId);
  }

  Future<bool> voidSingle(String id) async {
    try {
      await ref.read(voucherRepositoryProvider).voidVoucher(id);
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(
        errorMessage: e.toString().replaceFirst('Bad state: ', ''),
      );
      return false;
    }
  }

  Future<BatchVoidResult?> voidBatch(String batchId) async {
    try {
      final result = await ref.read(voucherRepositoryProvider).voidBatch(batchId);
      await load();
      return result;
    } catch (e) {
      state = state.copyWith(
        errorMessage: e.toString().replaceFirst('Bad state: ', ''),
      );
      return null;
    }
  }
}
