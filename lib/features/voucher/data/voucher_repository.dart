import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../main.dart';
import '../domain/voucher_models.dart';

abstract class VoucherRepository {
  Future<VoucherBatch> createVouchers({
    required int amountPiso,
    required int quantity,
    String note = '',
    String prefix = 'AT',
  });

  Future<List<VoucherItem>> listVouchers({
    String status = 'all',
    String? batchId,
  });

  Future<List<BatchSummary>> listBatches();

  Future<void> voidVoucher(String id);

  Future<BatchVoidResult> voidBatch(String batchId);
}

final voucherRepositoryProvider = Provider<VoucherRepository>((ref) {
  return HttpVoucherRepository(ref.watch(apiClientProvider));
});

class HttpVoucherRepository implements VoucherRepository {
  HttpVoucherRepository(this._apiClient);

  final ApiClient _apiClient;

  String _errMsg(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['error'] != null) {
      return data['error'].toString();
    }
    return e.message ?? fallback;
  }

  @override
  Future<VoucherBatch> createVouchers({
    required int amountPiso,
    required int quantity,
    String note = '',
    String prefix = 'AT',
  }) async {
    try {
      final res = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/voucher-app/vouchers',
        data: {
          'amountPiso': amountPiso,
          'quantity': quantity,
          'note': note,
          'prefix': prefix,
        },
      );
      final data =
          (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      return VoucherBatch.fromCreateJson(data);
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Nabigo ang pag-create ng voucher.'));
    }
  }

  @override
  Future<List<VoucherItem>> listVouchers({
    String status = 'all',
    String? batchId,
  }) async {
    try {
      final collected = <VoucherItem>[];
      var offset = 0;
      const pageSize = 200;
      while (true) {
        final res = await _apiClient.dio.get<Map<String, dynamic>>(
          '/api/voucher-app/vouchers',
          queryParameters: {
            'status': status,
            if (batchId != null && batchId.isNotEmpty) 'batchId': batchId,
            'limit': pageSize,
            'offset': offset,
          },
        );
        final data =
            (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
        final list = (data['vouchers'] as List?) ?? const [];
        final page = list
            .whereType<Map>()
            .map((m) => VoucherItem.fromJson(m.cast<String, dynamic>()))
            .toList();
        collected.addAll(page);
        final total = (data['total'] as num?)?.toInt() ?? collected.length;
        if (batchId == null ||
            batchId.isEmpty ||
            page.isEmpty ||
            collected.length >= total) {
          break;
        }
        offset += page.length;
      }
      return collected;
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Hindi ma-load ang vouchers.'));
    }
  }

  @override
  Future<List<BatchSummary>> listBatches() async {
    try {
      final res = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/voucher-app/batches',
      );
      final data =
          (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      final list = (data['batches'] as List?) ?? const [];
      return list
          .whereType<Map>()
          .map((m) => BatchSummary.fromJson(m.cast<String, dynamic>()))
          .toList();
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Hindi ma-load ang batches.'));
    }
  }

  @override
  Future<void> voidVoucher(String id) async {
    try {
      await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/voucher-app/vouchers/$id/void',
      );
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Nabigo ang pag-void ng voucher.'));
    }
  }

  @override
  Future<BatchVoidResult> voidBatch(String batchId) async {
    try {
      final res = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/voucher-app/batches/$batchId/void',
      );
      final data =
          (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      return BatchVoidResult(
        batchId: data['batchId']?.toString() ?? batchId,
        voidedCount: (data['voidedCount'] as num?)?.toInt() ?? 0,
        skippedRedeemedCount:
            (data['skippedRedeemedCount'] as num?)?.toInt() ?? 0,
      );
    } on DioException catch (e) {
      throw StateError(_errMsg(e, 'Nabigo ang pag-void ng batch.'));
    }
  }
}
