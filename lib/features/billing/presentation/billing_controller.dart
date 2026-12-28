import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/billing_repository.dart';
import '../domain/billing_models.dart';

class BillingState {
  const BillingState({this.isLoading = false, this.data, this.errorMessage});

  final bool isLoading;
  final BillingData? data;
  final String? errorMessage;
}

/// Auto-disposed so the next account that signs in never sees old billing.
final billingControllerProvider =
    NotifierProvider.autoDispose<BillingController, BillingState>(
      BillingController.new,
    );

class BillingController extends Notifier<BillingState> {
  @override
  BillingState build() => const BillingState();

  Future<BillingData?> load() async {
    state = BillingState(isLoading: true, data: state.data);
    try {
      final data = await ref.read(billingRepositoryProvider).fetchBilling();
      if (ref.mounted) state = BillingState(data: data);
      return data;
    } catch (e) {
      if (ref.mounted) {
        state = BillingState(
          data: state.data,
          errorMessage: e is BillingException
              ? e.message
              : 'Billing is not available right now.',
        );
      }
      return null;
    }
  }
}
