import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../core/services/credits_service.dart';
import '../../../core/services/iap_service.dart';
import '../../../data/models/billing_models.dart';

class BuyCreditsController extends GetxController {
  BuyCreditsController({CreditsService? credits, IapService? iap})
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
    await credits.ensureCatalog();
    await Future.wait([
      iap.loadProducts(force: force),
      credits.refreshWallet(),
    ]);
  }

  /// Packs the store knows about (ids in `notFoundIDs` are hidden).
  List<(StoreProductRef, ProductDetails)> get packs {
    final cat = credits.catalog.value;
    if (cat == null) return const [];
    return [
      for (final pack in cat.creditPacks)
        if (iap.productFor(pack) case final product?) (pack, product),
    ];
  }

  Future<void> buy(StoreProductRef pack) => iap.buyPack(pack);
}
