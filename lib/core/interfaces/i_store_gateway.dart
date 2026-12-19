import 'package:in_app_purchase/in_app_purchase.dart';

/// Thin wrapper over `InAppPurchase` so the purchase engine can be tested
/// with a fake store on any host. [platform] is injected instead of reading
/// `dart:io Platform`.
abstract class IStoreGateway {
  /// `apple` | `google`
  String get platform;
  bool get isIOS;

  Stream<List<PurchaseDetails>> get purchaseStream;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids);

  /// Subscriptions only (packs and the setup fee are consumables).
  Future<bool> buyNonConsumable(PurchaseParam param);
  Future<bool> buyConsumable(PurchaseParam param, {required bool autoConsume});
  Future<void> completePurchase(PurchaseDetails purchase);
  Future<void> restorePurchases({String? applicationUserName});

  /// Unconsumed / unacknowledged Play purchases. Always `[]` on iOS.
  Future<List<PurchaseDetails>> queryPastPurchasesAndroid();
}
