import 'package:get/get.dart';

import '../../../core/services/credits_service.dart';
import '../../../core/services/iap_service.dart';
import '../../../data/models/billing_models.dart';

class PaywallController extends GetxController {
  PaywallController({CreditsService? credits, IapService? iap})
    : credits = credits ?? Get.find<CreditsService>(),
      iap = iap ?? Get.find<IapService>();

  final CreditsService credits;
  final IapService iap;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load({bool force = false}) async {
    if (force) await credits.refreshCatalog();
    await iap.loadProducts(force: force);
    if (credits.wallet.value == null || force) await credits.refreshWallet();
  }

  Future<void> retry() => load(force: true);

  BillingCatalog? get catalog => credits.catalog.value;
  SubscriptionStatusModel? get subscription => credits.subscription.value;
  bool get isEntitled => credits.isEntitled;

  /// Store-localized plan price, e.g. `$99.00`.
  String? get price {
    final cat = catalog;
    return cat == null ? null : iap.priceFor(cat.plan.product);
  }

  /// Setup fee price when the fee is ON and the product is loaded.
  String? get setupFeePrice {
    final plan = catalog?.plan;
    if (plan == null || !plan.setupFeeOn) return null;
    return iap.priceFor(plan.setupFee.product!);
  }

  /// Billed by the other store → Subscribe is hidden.
  bool get managedElsewhere {
    final sub = subscription;
    return sub != null &&
        sub.isEntitled &&
        sub.platform != null &&
        sub.platform != iap.platform;
  }

  bool get loading => credits.catalogLoading.value || iap.productsLoading.value;

  String? get error =>
      catalog == null ? credits.catalogError.value : iap.productsError.value;

  Future<void> subscribe() => iap.buySubscription();
  Future<void> manage() => iap.openManageSubscription();
}
