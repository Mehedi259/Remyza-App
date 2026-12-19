import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../../core/interfaces/i_store_gateway.dart';

/// Real store access through `InAppPurchase.instance` (StoreKit 2 on iOS,
/// Play Billing on Android).
class StoreGateway implements IStoreGateway {
  StoreGateway({InAppPurchase? iap}) : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  @override
  bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  String get platform => isIOS ? 'apple' : 'google';

  bool get _isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  @override
  Stream<List<PurchaseDetails>> get purchaseStream =>
      _isSupported ? _iap.purchaseStream : const Stream.empty();

  @override
  Future<bool> isAvailable() async => _isSupported && await _iap.isAvailable();

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) =>
      _iap.queryProductDetails(ids);

  @override
  Future<bool> buyNonConsumable(PurchaseParam param) =>
      _iap.buyNonConsumable(purchaseParam: param);

  @override
  Future<bool> buyConsumable(PurchaseParam param, {required bool autoConsume}) =>
      _iap.buyConsumable(purchaseParam: param, autoConsume: autoConsume);

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      _iap.completePurchase(purchase);

  @override
  Future<void> restorePurchases({String? applicationUserName}) =>
      _iap.restorePurchases(applicationUserName: applicationUserName);

  @override
  Future<List<PurchaseDetails>> queryPastPurchasesAndroid() async {
    if (isIOS || !_isSupported) return const [];
    final addition = _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final response = await addition.queryPastPurchases();
    if (response.error != null) {
      debugPrint('queryPastPurchases failed: ${response.error}');
    }
    return response.pastPurchases;
  }
}
