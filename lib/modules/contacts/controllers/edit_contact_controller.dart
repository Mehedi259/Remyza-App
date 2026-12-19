import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'contacts_list_controller.dart';
import '../../../data/models/contact_model.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_contact_repository.dart';
import '../../../core/utils/snackbar_helper.dart';

class EditContactController extends GetxController {
  EditContactController(this.contactId);

  final String contactId;
  final IContactRepository _repository = Get.find<IContactRepository>();
  late ContactModel originalContact;
  final RxBool isSaving = false.obs;

  final fullNameController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final notesController = TextEditingController();

  final RxString selectedCountryCode = '+1'.obs;
  final RxString selectedStatus = 'New'.obs;
  final Rx<Color> selectedAvatarColor = const Color(0xFF3B82F6).obs;
  final RxnString customImagePath = RxnString(); // mock custom uploaded image

  final List<Color> avatarColors = [
    const Color(0xFFEF4444),
    const Color(0xFF7C3AED),
    const Color(0xFF3B82F6),
    const Color(0xFF22C55E),
    const Color(0xFFF59E0B),
    const Color(0xFF2563EB),
    const Color(0xFF0F172A),
    const Color(0xFFEC4899),
  ];

  static const _emptyContact = ContactModel(
    id: '',
    name: '',
    initials: '?',
    phone: '',
    email: '',
    status: 'New',
    avatarColor: Color(0xFF3B82F6),
    statusColor: Color(0xFF94A3B8),
  );

  @override
  void onInit() {
    super.onInit();
    final cached = Get.isRegistered<ContactsListController>()
        ? Get.find<ContactsListController>().contacts.firstWhereOrNull(
            (c) => c.id == contactId,
          )
        : null;
    _apply(cached ?? _emptyContact);
    if (cached == null && contactId.isNotEmpty) _fetch();
  }

  Future<void> _fetch() async {
    try {
      _apply(await _repository.getContact(contactId));
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    }
  }

  void _apply(ContactModel contact) {
    originalContact = contact;

    // Initialize editing states
    fullNameController.text = contact.name;
    emailController.text = contact.email;
    notesController.text = contact.notes;
    selectedStatus.value = contact.status;
    selectedAvatarColor.value = contact.avatarColor;
    customImagePath.value = contact.imagePath;

    if (contact.phoneNumber.isNotEmpty) {
      // Backend keeps the number as entered plus a separate country code.
      if (contact.countryCode.isNotEmpty) {
        selectedCountryCode.value = contact.countryCode.startsWith('+')
            ? contact.countryCode
            : '+${contact.countryCode}';
      }
      phoneController.text = nationalNumber(
        contact.phoneNumber,
        selectedCountryCode.value,
      );
    } else {
      phoneController.text = contact.phone;
    }
  }

  /// [number] without a leading [dialCode], so the code shows only in the
  /// picker and changing the picker changes the saved number.
  static String nationalNumber(String number, String dialCode) {
    final value = number.trim();
    if (dialCode.isNotEmpty && value.startsWith(dialCode)) {
      return value.substring(dialCode.length).trim();
    }
    return value;
  }

  @override
  void onClose() {
    fullNameController.dispose();
    phoneController.dispose();
    emailController.dispose();
    notesController.dispose();
    super.onClose();
  }

  void selectAvatarColor(Color color) {
    selectedAvatarColor.value = color;
  }

  final RxBool isPickingImage = false.obs;
  final _picker = ImagePicker();

  Future<void> pickImage(ImageSource source) async {
    try {
      isPickingImage.value = true;
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (picked != null) {
        customImagePath.value = picked.path;
        SnackbarHelper.showSuccess('Profile photo updated!');
      }
    } catch (e) {
      SnackbarHelper.showError('Could not pick image: $e');
    } finally {
      isPickingImage.value = false;
    }
  }

  void removePhoto() {
    customImagePath.value = null;
    SnackbarHelper.showSuccess('Profile photo removed.');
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

  Future<bool> saveContact() async {
    if (!_validateInput() || isSaving.value) return false;

    try {
      isSaving.value = true;
      final updated = await _repository.updateContact(contactId, {
        'full_name': fullNameController.text.trim(),
        'phone_number': phoneController.text.trim(),
        'country_code': selectedCountryCode.value,
        'email': emailController.text.trim(),
        'notes': notesController.text.trim(),
      });

      // Status, colour and photo are not stored by the backend.
      final merged = updated.copyWith(
        status: selectedStatus.value,
        avatarColor: selectedAvatarColor.value,
        statusColor: _statusColor(selectedStatus.value),
        imagePath: customImagePath.value,
      );
      if (Get.isRegistered<ContactsListController>()) {
        Get.find<ContactsListController>().updateContact(merged);
      }

      SnackbarHelper.showSuccess('Contact updated successfully!');
      return true;
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return const Color(0xFF22C55E);
      case 'new':
        return const Color(0xFF3B82F6);
      case 'no reply':
      default:
        return const Color(0xFF94A3B8);
    }
  }

  Future<bool> deleteContact() async {
    final deleted = await Get.find<ContactsListController>().deleteContact(
      contactId,
    );
    if (deleted) SnackbarHelper.showSuccess('Contact deleted successfully.');
    return deleted;
  }
}
