import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/interfaces/i_contact_repository.dart';
import '../../../../core/interfaces/i_messages_repository.dart';
import '../../../../core/interfaces/i_settings_repository.dart';
import '../../../../core/services/credits_service.dart';
import '../../../../core/utils/billing_prompts.dart';
import '../../../../core/utils/idempotency.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/utils/validators.dart';
import '../../../../data/models/contact_model.dart';

class NewMessageController extends GetxController {
  final IMessagesRepository _repository;

  NewMessageController(this._repository);

  final TextEditingController toController = TextEditingController();
  final TextEditingController messageController = TextEditingController();

  final RxString toQuery = ''.obs;
  final RxString selectedTone = 'Casual'.obs;
  final RxInt characterCount = 0.obs;
  final RxBool isLoading = false.obs;
  final RxBool isGenerating = false.obs;

  final List<String> tones = ['Professional', 'Friendly', 'Casual'];

  final RxList<ContactModel> filteredContacts = <ContactModel>[].obs;
  ContactModel? _selectedContact;

  /// Key of the last failed send; reused for an identical retry.
  String? _retryKey;
  String? _retryText;
  Timer? _searchDebounce;

  @override
  void onInit() {
    super.onInit();
    toController.addListener(_onToChanged);
    messageController.addListener(_onMessageChanged);
  }

  @override
  void onClose() {
    _searchDebounce?.cancel();
    toController.dispose();
    messageController.dispose();
    super.onClose();
  }

  void _onToChanged() {
    final query = toController.text.trim();
    if (_selectedContact != null && query == _selectedContact!.name) return;
    _selectedContact = null;
    toQuery.value = query.toLowerCase();
    _searchDebounce?.cancel();
    if (query.isEmpty) {
      filteredContacts.clear();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final page = await Get.find<IContactRepository>().getContacts(
          search: query,
        );
        if (toController.text.trim() == query) {
          filteredContacts.assignAll(page.results.take(8));
        }
      } catch (e) {
        Get.log('Contact search failed: $e');
      }
    });
  }

  void _onMessageChanged() {
    characterCount.value = messageController.text.length;
  }

  void selectContact(ContactModel contact) {
    _selectedContact = contact;
    toController.text = contact.name;
    toQuery.value = contact.name;
    filteredContacts.clear();
  }

  void selectTone(String tone) {
    selectedTone.value = tone;
  }

  /// Rewrites the current draft in the selected tone with the backend AI.
  /// With an empty draft a short tone template is used as the starting text.
  Future<void> generateAiAssistMessage() async {
    if (isGenerating.value) return;
    final name = toController.text.trim();
    final recipient = name.isNotEmpty ? name.split(' ').first : 'there';
    final draft = messageController.text.trim().isNotEmpty
        ? messageController.text.trim()
        : 'Hi $recipient, following up to see if you have any questions and '
              'when would be a good time to chat.';
    try {
      isGenerating.value = true;
      messageController.text = await Get.find<ISettingsRepository>()
          .structureMessage(tone: selectedTone.value, message: draft);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      isGenerating.value = false;
    }
  }

  String? get _recipientPhone {
    if (_selectedContact != null) return _selectedContact!.phone;
    final typed = toController.text.trim();
    if (typed.startsWith('+')) return Validators.toE164('', typed);
    return null;
  }

  Future<bool> sendMessage() async {
    final recipient = toController.text.trim();
    final text = messageController.text.trim();

    if (recipient.isEmpty) {
      SnackbarHelper.showError('Please select or enter a recipient.');
      return false;
    }
    final phone = _recipientPhone;
    if (phone == null || !Validators.isE164(phone)) {
      SnackbarHelper.showError(
        'Select a contact or enter a number with country code, e.g. +15551234567.',
      );
      return false;
    }
    if (text.isEmpty) {
      SnackbarHelper.showError('Please enter a message to send.');
      return false;
    }

    try {
      isLoading.value = true;
      final key =
          (_retryText == '$phone|$text' ? _retryKey : null) ??
          generateIdempotencyKey();
      try {
        await _repository.sendMessage(phone, text, idempotencyKey: key);
      } on ApiException catch (e) {
        if (e.isNetwork || (e.statusCode ?? 0) >= 500) {
          _retryKey = key;
          _retryText = '$phone|$text';
        }
        rethrow;
      }
      _retryKey = null;
      _retryText = null;
      if (Get.isRegistered<CreditsService>()) {
        Get.find<CreditsService>().refreshWallet();
      }
      SnackbarHelper.showSuccess('Message sent successfully to $recipient!');
      return true;
    } on ApiException catch (e) {
      if (!BillingPrompts.handleSendError(e)) {
        SnackbarHelper.showError(e.message);
      }
      return false;
    } finally {
      isLoading.value = false;
    }
  }
}
