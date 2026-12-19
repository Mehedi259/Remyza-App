import 'package:get/get.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/interfaces/i_leads_repository.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../data/models/lead_model.dart';

class LeadsListController extends GetxController {
  final ILeadsRepository _repository;

  LeadsListController(this._repository);

  final RxList<LeadModel> leads = <LeadModel>[].obs;
  final RxString selectedFilter = 'all'.obs;
  final RxBool isLoading = false.obs;
  final RxBool isLoadingMore = false.obs;

  // Server-side counts; they ignore the stage filter.
  final RxInt _hotCount = 0.obs;
  final RxInt _warmCount = 0.obs;
  final RxInt _coldCount = 0.obs;

  int _page = 1;
  bool _hasMore = false;

  int get hotCount => _hotCount.value;
  int get warmCount => _warmCount.value;
  int get coldCount => _coldCount.value;

  /// Already filtered by the server through the `stage` query parameter.
  List<LeadModel> get filteredLeads => leads.toList();

  @override
  void onInit() {
    super.onInit();
    loadLeads();
  }

  String? get _stage =>
      selectedFilter.value == 'all' ? null : selectedFilter.value;

  Future<void> loadLeads() async {
    try {
      isLoading.value = leads.isEmpty;
      final result = await _repository.getLeads(stage: _stage);
      _page = 1;
      _hasMore = result.page.hasMore;
      leads.assignAll(result.page.results);
      _hotCount.value = result.hotCount;
      _warmCount.value = result.warmCount;
      _coldCount.value = result.coldCount;
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (e) {
      Get.log('Error loading leads: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loadMore() async {
    if (!_hasMore || isLoadingMore.value) return;
    try {
      isLoadingMore.value = true;
      final result = await _repository.getLeads(stage: _stage, page: _page + 1);
      _page++;
      _hasMore = result.page.hasMore;
      leads.addAll(result.page.results);
    } catch (e) {
      Get.log('Error loading more leads: $e');
    } finally {
      isLoadingMore.value = false;
    }
  }

  void changeFilter(String filter) {
    if (selectedFilter.value == filter) return;
    selectedFilter.value = filter;
    leads.clear();
    loadLeads();
  }
}
