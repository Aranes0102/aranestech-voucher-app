import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../main.dart';
import '../domain/billing_models.dart';

class BillingException implements Exception {
  const BillingException(this.message, {this.outcomeUnknown = false});

  final String message;

  /// The server may have handled the request; check before trying again.
  final bool outcomeUnknown;

  @override
  String toString() => message;
}

abstract class BillingRepository {
  Future<BillingData> fetchBilling();
  Future<GcashQr> fetchQr();
  Future<TopupOrder> createOrder(int piso);
  Future<PaymentStatus> submitReceipt({
    required String orderId,
    required String last4Ref,
    required Uint8List receipt,
  });
}

final billingRepositoryProvider = Provider<BillingRepository>((ref) {
  return HttpBillingRepository(ref.watch(apiClientProvider));
});

class HttpBillingRepository implements BillingRepository {
  HttpBillingRepository(this._apiClient);

  final ApiClient _apiClient;
  static const _base = '/api/voucher-app/billing';

  Future<Map<String, dynamic>> _call(
    Future<Response<dynamic>> Function() send,
  ) async {
    try {
      final body = (await send()).data;
      if (body is Map && body['data'] is Map) {
        return (body['data'] as Map).cast<String, dynamic>();
      }
      throw const BillingException('Billing is not available right now.');
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      final data = e.response?.data;
      final serverMessage = data is Map ? data['error']?.toString() : null;
      final message = code == null
          ? 'Cannot reach the server. Check your internet and try again.'
          : (serverMessage != null && serverMessage.isNotEmpty)
          ? serverMessage
          : 'Billing is not available right now.';
      throw BillingException(
        message,
        outcomeUnknown: code == null || code == 409 || code >= 500,
      );
    }
  }

  @override
  Future<BillingData> fetchBilling() async =>
      BillingData.fromJson(await _call(() => _apiClient.dio.get(_base)));

  @override
  Future<GcashQr> fetchQr() async =>
      GcashQr.fromJson(await _call(() => _apiClient.dio.get('$_base/qr')));

  @override
  Future<TopupOrder> createOrder(int piso) async {
    final d = await _call(
      () => _apiClient.dio.post('$_base/order', data: {'piso': piso}),
    );
    return TopupOrder.fromJson({
      'id': d['orderId'],
      'piso': d['expectedAmount'],
      'credits': d['kredito'],
      'status': 'awaiting_receipt',
      'expiresAt': d['expiresAt'],
    });
  }

  @override
  Future<PaymentStatus> submitReceipt({
    required String orderId,
    required String last4Ref,
    required Uint8List receipt,
  }) async {
    final d = await _call(
      () => _apiClient.dio.post(
        '$_base/submit',
        data: FormData.fromMap({
          'orderId': orderId,
          'last4Ref': last4Ref,
          'receipt': MultipartFile.fromBytes(receipt, filename: 'receipt'),
        }),
        // The server reads the receipt before it answers.
        options: Options(
          contentType: Headers.multipartFormDataContentType,
          sendTimeout: const Duration(seconds: 90),
          receiveTimeout: const Duration(seconds: 90),
        ),
      ),
    );
    return PaymentStatus.parse(d['status']);
  }
}
