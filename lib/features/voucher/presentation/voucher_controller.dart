import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../main.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/voucher_repository.dart';
import '../domain/voucher_models.dart';

class VoucherCreateState {
  const VoucherCreateState({
    this.isSubmitting = false,
    this.errorMessage,
    this.lastBatch,
  });

  final bool isSubmitting;
  final String? errorMessage;
  final VoucherBatch? lastBatch;
}

final voucherControllerProvider =
    NotifierProvider<VoucherController, VoucherCreateState>(
      VoucherController.new,
    );

class VoucherController extends Notifier<VoucherCreateState> {
  @override
  VoucherCreateState build() => const VoucherCreateState();

  Future<VoucherBatch?> generate({
    required int amountPiso,
    required int quantity,
    String note = '',
  }) async {
    state = const VoucherCreateState(isSubmitting: true);
    try {
      var prefix = 'AT';
      try {
        final cfg = await ref.read(printerPrefsProvider).load();
        prefix = cfg.template.safePrefix;
      } catch (_) {
        prefix = 'AT';
      }
      final batch = await ref
          .read(voucherRepositoryProvider)
          .createVouchers(
            amountPiso: amountPiso,
            quantity: quantity,
            note: note,
            prefix: prefix,
          );
      state = VoucherCreateState(lastBatch: batch);
      // Refresh operator totals silently after issuing vouchers.
      ref.read(authControllerProvider.notifier).refreshSession();
      return batch;
    } catch (e) {
      final msg = e.toString().replaceFirst('Bad state: ', '');
      state = VoucherCreateState(errorMessage: msg);
      return null;
    }
  }
}
