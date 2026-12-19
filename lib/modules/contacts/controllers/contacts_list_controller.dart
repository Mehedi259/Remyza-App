import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_contact_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../data/models/contact_model.dart';

class ContactsListController extends GetxController {
  final IContactRepository _repository = Get.find<IContactRepository>();

  final RxString searchQuery = ''.obs;
  final RxList<ContactModel> contacts = <ContactModel>[].obs;
  final RxBool isLoading = false.obs;
  final RxBool isLoadingMore = false.obs;

  int _page = 1;
  bool _hasMore = false;
  Worker? _searchWorker;

  @override
  void onInit() {
    super.onInit();
    _searchWorker = debounce(
      searchQuery,
      (_) => loadContacts(),
      time: const Duration(milliseconds: 400),
    );
    loadContacts();
  }

  @override
  void onClose() {
    _searchWorker?.dispose();
    super.onClose();
  }

  void setSearchQuery(String query) {
    searchQuery.value = query;
  }

  /// Search runs on the server (name, number, email, business name).
  List<ContactModel> get filteredContacts => contacts;

  Future<void> loadContacts() async {
    try {
      isLoading.value = contacts.isEmpty;
      final page = await _repository.getContacts(search: searchQuery.value.trim());
      _page = 1;
      _hasMore = page.hasMore;
      contacts.assignAll(page.results);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loadMore() async {
    if (!_hasMore || isLoadingMore.value) return;
    try {
      isLoadingMore.value = true;
      final page = await _repository.getContacts(
        search: searchQuery.value.trim(),
        page: _page + 1,
      );
      _page++;
      _hasMore = page.hasMore;
      contacts.addAll(page.results);
    } catch (e) {
      Get.log('Error loading more contacts: $e');
    } finally {
      isLoadingMore.value = false;
    }
  }

  void updateContact(ContactModel updated) {
    final idx = contacts.indexWhere((c) => c.id == updated.id);
    if (idx != -1) {
      contacts[idx] = updated;
      contacts.refresh();
    }
  }

  Future<bool> deleteContact(String id) async {
    try {
      await _repository.deleteContact(id);
      contacts.removeWhere((c) => c.id == id);
      return true;
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
      return false;
    }
  }
}
