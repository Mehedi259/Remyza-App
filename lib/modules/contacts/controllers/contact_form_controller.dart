import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'contacts_list_controller.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_contact_repository.dart';
import '../../../core/utils/snackbar_helper.dart';

class ContactFormController extends GetxController {
  final IContactRepository _repository = Get.find<IContactRepository>();

  final fullNameController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final businessNameController = TextEditingController();
  final notesController = TextEditingController();

  final RxString selectedCountryCode = '+1'.obs;
  final RxInt formResetKey = 0.obs;
  final RxBool isSaving = false.obs;

  @override
  void onClose() {
    fullNameController.dispose();
    phoneController.dispose();
    emailController.dispose();
    businessNameController.dispose();
    notesController.dispose();
    super.onClose();
  }

  bool _validateInput() {
    final name = fullNameController.text.trim();
    final phone = phoneController.text.trim();

    if (name.isEmpty) {
      SnackbarHelper.showError('Please enter a full name.');
      return false;
    }
    if (phone.isEmpty) {
      SnackbarHelper.showError('Please enter a phone number.');
      return false;
    }
    return true;
  }

  Future<bool> _create() async {
    if (!_validateInput() || isSaving.value) return false;
    try {
      isSaving.value = true;
      final contact = await _repository.createContact(
        fullName: fullNameController.text.trim(),
        phoneNumber: phoneController.text.trim(),
        countryCode: selectedCountryCode.value,
        email: emailController.text.trim(),
        businessName: businessNameController.text.trim(),
        notes: notesController.text.trim(),
      );
      if (Get.isRegistered<ContactsListController>()) {
        Get.find<ContactsListController>().contacts.insert(0, contact);
      }
      return true;
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> saveContact() async {
    if (!await _create()) return false;
    SnackbarHelper.showSuccess('Contact saved successfully!');
    clearForm();
    return true;
  }

  Future<void> addAnotherContact() async {
    if (!await _create()) return;
    SnackbarHelper.showSuccess('Contact added! Ready for next.');
    clearForm();
  }

  void clearForm() {
    fullNameController.clear();
    phoneController.clear();
    emailController.clear();
    businessNameController.clear();
    notesController.clear();
    selectedCountryCode.value = '+1';
    formResetKey.value++;
  }
}
