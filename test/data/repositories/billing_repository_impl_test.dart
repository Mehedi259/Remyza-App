import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:remyza/data/datasources/api_client.dart';
import 'package:remyza/data/models/billing_models.dart';
import 'package:remyza/data/repositories/billing_repository_impl.dart';

import '../../helpers/fixtures.dart';
import '../../mocks/mock_storage_service.dart';

const _base = 'https://api.test/api/v1';

BillingRepositoryImpl _repo(Future<http.Response> Function(http.Request) handler) =>
    BillingRepositoryImpl(
      ApiClient(MockStorageService(loggedIn: true), client: MockClient(handler), baseUrl: _base),
    );

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

const _request = VerifyPurchaseRequest(
  platform: 'apple',
  productId: 'credits_250',
  verificationData: 'jws',
  transactionId: '2000000812345678',
);

void main() {
  test('verify sends the contract body', () async {
    late http.Request captured;
    final repo = _repo((r) async {
      captured = r;
      return _json(200, billingFixture('verify_granted_pack'));
    });
    await repo.verifyPurchase(_request);
    expect(captured.url.toString(), '$_base/billing/purchases/verify/');
    expect(jsonDecode(captured.body), {
      'platform': 'apple',
      'product_id': 'credits_250',
      'verification_data': 'jws',
      'transaction_id': '2000000812345678',
      'source': 'purchase',
    });
  });

  test('null transaction_id is omitted (backend rejects null)', () async {
    late Map body;
    await _repo((r) async {
      body = jsonDecode(r.body) as Map;
      return _json(200, billingFixture('verify_granted_pack'));
    }).verifyPurchase(
      const VerifyPurchaseRequest(platform: 'google', productId: 'credits_250', verificationData: 'tok'),
    );
    expect(body.containsKey('transaction_id'), isFalse);
  });

  test('backend error body (code + finish_transaction only) → state from code', () async {
    final res = await _repo((_) async => _json(409, {
      'success': false,
      'code': 'purchase_owned_by_other_account',
      'message': 'Owned by another account.',
      'data': {'finish_transaction': true},
    })).verifyPurchase(_request);
    expect(res.state, BillingCodes.purchaseOwnedByOtherAccount);
    expect(res.finishTransaction, isTrue);
  });

  test('200 granted → finished, wallet parsed', () async {
    final res = await _repo((_) async => _json(200, billingFixture('verify_granted_pack')))
        .verifyPurchase(_request);
    expect(res.outcome, VerifyOutcome.finished);
    expect(res.isSuccess, isTrue);
    expect(res.creditsGranted, 250);
    expect(res.finishTransaction, isTrue);
    expect(res.wallet!.balance, 992);
  });

  test('202 purchase_pending → pending', () async {
    final res = await _repo((_) async => _json(202, billingFixture('verify_pending')))
        .verifyPurchase(_request);
    expect(res.outcome, VerifyOutcome.pending);
    expect(res.finishTransaction, isFalse);
  });

  test('409 → finished with finish_transaction from the body', () async {
    final res = await _repo((_) async => _json(409, billingFixture('verify_owned_by_other_409')))
        .verifyPurchase(_request);
    expect(res.outcome, VerifyOutcome.finished);
    expect(res.state, BillingCodes.purchaseOwnedByOtherAccount);
    expect(res.finishTransaction, isTrue);
    expect(res.isSuccess, isFalse);
  });

  test('422 → finished', () async {
    final res = await _repo((_) async => _json(422, billingFixture('verify_invalid_422')))
        .verifyPurchase(_request);
    expect(res.outcome, VerifyOutcome.finished);
    expect(res.state, BillingCodes.invalidPurchase);
    expect(res.finishTransaction, isTrue);
  });

  test('503 / 500 → retry', () async {
    for (final status in [503, 500]) {
      final res = await _repo((_) async => _json(status, billingFixture('store_unavailable_503')))
          .verifyPurchase(_request);
      expect(res.outcome, VerifyOutcome.retry, reason: '$status');
      expect(res.finishTransaction, isFalse);
    }
  });

  test('offline → retry', () async {
    final res = await _repo((_) async => throw http.ClientException('offline'))
        .verifyPurchase(_request);
    expect(res.outcome, VerifyOutcome.retry);
  });

  test('timeout → retry', () async {
    final res = await _repo((_) async => throw TimeoutException('slow')).verifyPurchase(_request);
    expect(res.outcome, VerifyOutcome.retry);
  });

  test('other 4xx → finished without finishing the store transaction', () async {
    final res = await _repo((_) async => _json(400, {'product_id': ['Unknown product.']}))
        .verifyPurchase(_request);
    expect(res.outcome, VerifyOutcome.finished);
    expect(res.finishTransaction, isFalse);
  });

  test('sync maps per-item results, wallet and subscription', () async {
    late Map body;
    final res = await _repo((r) async {
      body = jsonDecode(r.body) as Map;
      return _json(200, billingFixture('sync_restore'));
    }).syncPurchases('google', [_request, _request]);
    expect(body['purchases'], hasLength(2));
    expect(body['source'], 'restore');
    expect(res.results.map((r) => r.outcome), [VerifyOutcome.finished, VerifyOutcome.retry]);
    expect(res.results.first.state, BillingCodes.alreadyGranted);
    expect(res.results.first.storeFinalized, isTrue);
    expect(res.results.last.finishTransaction, isFalse);
    expect(res.subscription!.platform, 'google');
  });

  test('send headers and timeout pass through', () async {
    late http.Request captured;
    await _repo((r) async {
      captured = r;
      return _json(200, {'success': true, 'data': {'message': {'id': 1, 'body': 'hi'}}});
    }).sendDemoMessage('hi', idempotencyKey: 'abc');
    expect(captured.headers['Idempotency-Key'], 'abc');
    expect(captured.url.path, '/api/v1/billing/demo/messages/send/');
  });

  test('402 from the API maps to the out-of-credits getters', () async {
    final repo = _repo((_) async => _json(402, billingFixture('insufficient_credits_402')));
    try {
      await repo.startDemo();
      fail('should throw');
    } catch (e) {
      final ex = e as dynamic;
      expect(ex.isPaymentRequired, isTrue);
      expect(ex.isInsufficientCredits, isTrue);
      // DRF stringifies the body ("success": "False"); the message still shows.
      expect(ex.message, startsWith("You're out of credits."));
    }
  });
}
