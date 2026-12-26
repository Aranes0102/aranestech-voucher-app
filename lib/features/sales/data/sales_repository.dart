import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../main.dart';
import '../domain/sales_models.dart';

abstract class SalesRepository {
  Future<SalesAnalyticsData> fetchAnalytics({
    required SalesPeriod period,
    String? routerId,
  });

  Future<String> requestPinOtp();

  Future<void> setGcashPin({required String code, required String pin});

  Future<CashoutRequestChallenge> requestCashout({
    required int amountPiso,
    required String pin,
    required String gcashNumber,
    required String gcashName,
  });

  Future<int> verifyCashout({required String code});
}

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  return HttpSalesRepository(ref.watch(apiClientProvider));
});

class HttpSalesRepository implements SalesRepository {
  HttpSalesRepository(this._apiClient);

  final ApiClient _apiClient;

  String _errMsg(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['error'] != null) {
      return data['error'].toString();
    }
    return e.message ?? fallback;
  }

  @override
  Future<SalesAnalyticsData> fetchAnalytics({
    required SalesPeriod period,
    String? routerId,
  }) async {
    try {
      final res = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/voucher-app/sales-analytics',
        queryParameters: {
          'period': period.apiValue,
          if (routerId != null && routerId.isNotEmpty) 'routerId': routerId,
        },
      );
      final data =
          (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      return SalesAnalyticsData.fromJson(data);
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Hindi ma-load ang sales analytics.'));
    }
  }

  @override
  Future<String> requestPinOtp() async {
    try {
      final res = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/voucher-app/gcash/pin/code',
      );
      final data =
          (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      return data['email']?.toString() ?? '';
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Hindi maipadala ang OTP code.'));
    }
  }

  @override
  Future<void> setGcashPin({required String code, required String pin}) async {
    try {
      await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/voucher-app/gcash/pin',
        data: {'code': code, 'pin': pin},
      );
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Hindi maitakda ang GCash PIN.'));
    }
  }

  @override
  Future<CashoutRequestChallenge> requestCashout({
    required int amountPiso,
    required String pin,
    required String gcashNumber,
    required String gcashName,
  }) async {
    try {
      final res = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/voucher-app/gcash/cashout',
        data: {
          'halaga': amountPiso,
          'pin': pin,
          'gcashNumber': gcashNumber,
          'gcashName': gcashName,
        },
      );
      final data =
          (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      return CashoutRequestChallenge.fromJson(data);
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Nabigo ang pag-request ng cash out.'));
    }
  }

  @override
  Future<int> verifyCashout({required String code}) async {
    try {
      final res = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/voucher-app/gcash/cashout/verify',
        data: {'code': code},
      );
      final data =
          (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      return (data['net'] as num?)?.toInt() ?? 0;
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Hindi na-verify ang OTP code.'));
    }
  }
}
