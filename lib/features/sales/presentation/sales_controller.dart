import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sales_repository.dart';
import '../domain/sales_models.dart';

class SalesState {
  const SalesState({
    this.period = SalesPeriod.month,
    this.subTab = SalesSubTab.overview,
    this.routerId,
    this.isLoading = false,
    this.data,
    this.errorMessage,
  });

  final SalesPeriod period;
  final SalesSubTab subTab;
  final String? routerId;
  final bool isLoading;
  final SalesAnalyticsData? data;
  final String? errorMessage;

  SalesState copyWith({
    SalesPeriod? period,
    SalesSubTab? subTab,
    String? routerId,
    bool clearRouterId = false,
    bool? isLoading,
    SalesAnalyticsData? data,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SalesState(
      period: period ?? this.period,
      subTab: subTab ?? this.subTab,
      routerId: clearRouterId ? null : (routerId ?? this.routerId),
      isLoading: isLoading ?? this.isLoading,
      data: data ?? this.data,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final salesControllerProvider = NotifierProvider<SalesController, SalesState>(
  SalesController.new,
);

class SalesController extends Notifier<SalesState> {
  @override
  SalesState build() => const SalesState();

  Future<void> load({SalesPeriod? period, String? routerId, bool clearRouter = false}) async {
    final nextPeriod = period ?? state.period;
    final nextRouter = clearRouter ? null : (routerId ?? state.routerId);
    state = state.copyWith(
      period: nextPeriod,
      routerId: nextRouter,
      clearRouterId: clearRouter || (nextRouter == null || nextRouter.isEmpty),
      isLoading: true,
      clearError: true,
    );
    try {
      final data = await ref.read(salesRepositoryProvider).fetchAnalytics(
        period: nextPeriod,
        routerId: nextRouter,
      );
      state = state.copyWith(isLoading: false, data: data);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }

  void setSubTab(SalesSubTab tab) {
    state = state.copyWith(subTab: tab);
  }
}
