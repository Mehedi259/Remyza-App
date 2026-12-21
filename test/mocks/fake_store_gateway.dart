import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:remyza/core/interfaces/i_store_gateway.dart';

/// Controllable store: push purchase updates with [emit] and inspect calls.
class FakeStoreGateway implements IStoreGateway {
  FakeStoreGateway({this.platform = 'apple', this.available = true});

  @override
  final String platform;
  bool available;

  final _controller = StreamController<List<PurchaseDetails>>.broadcast();

  /// Products the store "knows"; ids not here come back in notFoundIDs.
  final Map<String, ProductDetails> catalog = {};
  final List<PurchaseDetails> pastPurchases = [];

  final List<PurchaseParam> nonConsumableBuys = [];
  final List<({PurchaseParam param, bool autoConsume})> consumableBuys = [];
  final List<PurchaseDetails> completed = [];
  int restoreCalls = 0;
  bool buyResult = true;

  @override
  bool get isIOS => platform == 'apple';

  void emit(List<PurchaseDetails> purchases) => _controller.add(purchases);

  void addProduct(String id, {String price = r'$15.00', double rawPrice = 15}) {
    catalog[id] = ProductDetails(
      id: id,
      title: id,
      description: id,
      price: price,
      rawPrice: rawPrice,
      currencyCode: 'USD',
      currencySymbol: r'$',
    );
  }

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _controller.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(
        productDetails: [for (final id in ids) ?catalog[id]],
        notFoundIDs: [for (final id in ids) if (!catalog.containsKey(id)) id],
      );

  @override
  Future<bool> buyNonConsumable(PurchaseParam param) async {
    nonConsumableBuys.add(param);
    return buyResult;
  }

  @override
  Future<bool> buyConsumable(PurchaseParam param, {required bool autoConsume}) async {
    consumableBuys.add((param: param, autoConsume: autoConsume));
    return buyResult;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase);
    purchase.pendingCompletePurchase = false;
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async => restoreCalls++;

  @override
  Future<List<PurchaseDetails>> queryPastPurchasesAndroid() async =>
      isIOS ? const [] : List.of(pastPurchases);

  Future<void> close() => _controller.close();
}

PurchaseDetails fakePurchase({
  String productId = 'credits_250',
  String? purchaseId = 'txn_1',
  PurchaseStatus status = PurchaseStatus.purchased,
  bool pendingComplete = true,
  String token = 'tok',
  IAPError? error,
}) {
  final p = PurchaseDetails(
    productID: productId,
    purchaseID: purchaseId,
    verificationData: PurchaseVerificationData(
      localVerificationData: '',
      serverVerificationData: token,
      source: 'test',
    ),
    transactionDate: '1762700000000',
    status: status,
  );
  p.pendingCompletePurchase = pendingComplete;
  p.error = error;
  return p;
}
