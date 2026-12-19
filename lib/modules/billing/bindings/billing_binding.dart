import 'package:get/get.dart';

import '../controllers/buy_credits_controller.dart';
import '../controllers/credit_history_controller.dart';
import '../controllers/paywall_controller.dart';

class BillingBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => PaywallController());
    Get.lazyPut(() => BuyCreditsController());
    Get.lazyPut(() => CreditHistoryController());
  }
}
