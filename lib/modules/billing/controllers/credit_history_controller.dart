import 'package:get/get.dart';

import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_billing_repository.dart';
import '../../../data/models/billing_models.dart';

enum HistoryFilter { all, purchases, usage, expired }

class CreditHistoryController extends GetxController {
  CreditHistoryController({IBillingRepository? billing})
    : _billing = billing ?? Get.find<IBillingRepository>();

  final IBillingRepository _billing;

  final items = <CreditTransactionModel>[].obs;
  final filter = HistoryFilter.all.obs;
  final loading = false.obs;
  final loadingMore = false.obs;
  final error = RxnString();
  int _page = 1;
  bool _hasMore = true;

  bool get hasMore => _hasMore;

  List<CreditTransactionModel> get visible => filter.value == HistoryFilter.all
      ? items
      : items.where((t) => t.category == filter.value.name).toList();

  @override
  void onInit() {
    super.onInit();
    refreshList();
  }

  Future<void> refreshList() async {
    loading.value = items.isEmpty;
    error.value = null;
    try {
      final page = await _billing.getTransactions(page: 1);
      items.assignAll(page.results);
      _page = 1;
      _hasMore = page.hasMore;
    } on ApiException catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  Future<void> loadMore() async {
    if (!_hasMore || loadingMore.value || loading.value) return;
    loadingMore.value = true;
    try {
      final page = await _billing.getTransactions(page: _page + 1);
      items.addAll(page.results);
      _page++;
      _hasMore = page.hasMore;
    } on ApiException catch (_) {
      // Keep what we have; the user can scroll again to retry.
    } finally {
      loadingMore.value = false;
    }
  }
}
