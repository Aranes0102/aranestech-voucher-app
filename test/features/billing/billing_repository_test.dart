import 'dart:convert';
import 'dart:typed_data';

import 'package:aranestech_voucher/core/network/api_client.dart';
import 'package:aranestech_voucher/core/storage/token_storage.dart';
import 'package:aranestech_voucher/features/billing/data/billing_repository.dart';
import 'package:aranestech_voucher/features/billing/domain/billing_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'billing_fakes.dart';

class _Tokens implements TokenStorage {
  @override
  Future<String?> read() async => 'tok';
  @override
  Future<void> save(String token) async {}
  @override
  Future<void> clear() async {}
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.reply);
  final ResponseBody Function(RequestOptions) reply;
  RequestOptions? last;
  List<int> sent = const [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    sent = [
      if (requestStream != null)
        await for (final c in requestStream) ...c,
    ];
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int code = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  code,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

(HttpBillingRepository, _Adapter) _repo(
  ResponseBody Function(RequestOptions) reply,
) {
  final a = _Adapter(reply);
  return (
    HttpBillingRepository(
      ApiClient(baseUrl: 'https://x.test', tokenStorage: _Tokens(), adapter: a),
    ),
    a,
  );
}

void main() {
  test('credits preview follows the server tiers at their edges', () {
    final t = BillingData.fromJson(billingJson()).topup;
    expect(t.creditsFor(20), 200);
    expect(t.creditsFor(49), 490);
    expect(t.creditsFor(50), 600);
    expect(t.creditsFor(99), 1188);
    expect(t.creditsFor(100), 1500);
    expect(t.accepts(19), isFalse);
    expect(t.accepts(5000), isTrue);
    expect(t.accepts(5001), isFalse);
    expect(t.accepts(null), isFalse);
  });

  test('missing fields do not crash', () {
    final d = BillingData.fromJson({
      'ledger': [{}],
      'orders': [{}],
    });
    expect(d.credits.daysLeft, isNull);
    expect(d.ledger.single.title, 'Adjustment');
    expect(d.orders.single.status, PaymentStatus.unknown);
  });

  test(
    'receipt goes out unchanged as multipart with the sign-in token',
    () async {
      final (repo, a) = _repo(
        (_) => _json({
          'success': true,
          'data': {'orderId': 'qr_1', 'status': 'pending_verification'},
        }),
      );
      final status = await repo.submitReceipt(
        orderId: 'qr_1',
        last4Ref: '1234',
        receipt: tinyPng,
      );
      expect(status, PaymentStatus.checking);
      expect(a.last!.headers['Authorization'], 'Bearer tok');
      expect(
        a.last!.headers[Headers.contentTypeHeader].toString(),
        startsWith('multipart/form-data; boundary='),
      );
      final text = latin1.decode(a.sent);
      expect(text, contains('name="receipt"; filename="receipt"'));
      expect(text, contains(latin1.decode(tinyPng)));
      expect(text, contains('name="last4Ref"'));
      expect(a.last!.receiveTimeout, const Duration(seconds: 90));
    },
  );

  test('order reads the credits the server decided', () async {
    final (repo, a) = _repo(
      (_) => _json({
        'data': {
          'orderId': 'qr_9',
          'expectedAmount': 50,
          'kredito': 600,
          'expiresAt': '2026-12-30T00:00:00.000Z',
        },
      }),
    );
    final o = await repo.createOrder(50);
    expect(a.last!.data, {'piso': 50});
    expect((o.id, o.piso, o.credits), ('qr_9', 50, 600));
  });

  test('errors say whether the outcome is known', () async {
    Future<BillingException> errorOf(
      ResponseBody Function(RequestOptions) reply,
    ) async {
      try {
        await _repo(reply).$1.fetchBilling();
      } on BillingException catch (e) {
        return e;
      }
      fail('expected an error');
    }

    final refused = await errorOf((_) => _json({'error': 'Too small'}, 400));
    expect((refused.message, refused.outcomeUnknown), ('Too small', false));
    expect(
      (await errorOf((_) => _json({'error': 'x'}, 409))).outcomeUnknown,
      isTrue,
    );
    expect(
      (await errorOf((_) => _json({'error': 'x'}, 500))).outcomeUnknown,
      isTrue,
    );
    final lost = await errorOf(
      (o) => throw DioException.receiveTimeout(
        timeout: const Duration(seconds: 1),
        requestOptions: o,
      ),
    );
    expect(lost.outcomeUnknown, isTrue);
    // A server that does not have Billing yet answers with a web page.
    final page = await errorOf(
      (_) => ResponseBody.fromString(
        '<html>',
        404,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
        },
      ),
    );
    expect(page.message, 'Billing is not available right now.');
  });
}
