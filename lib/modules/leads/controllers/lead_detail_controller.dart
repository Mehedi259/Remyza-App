import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/interfaces/i_leads_repository.dart';
import '../../../../core/interfaces/i_messages_repository.dart';
import '../../../../core/interfaces/i_billing_repository.dart';
import '../../../../core/services/credits_service.dart';
import '../../../../core/utils/billing_prompts.dart';
import '../../../../core/utils/idempotency.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../data/models/lead_model.dart';
import '../../../../data/models/activity_model.dart';
import '../../../../data/models/message_model.dart';
import 'leads_list_controller.dart';

class LeadDetailController extends GetxController {
  final ILeadsRepository _repository;
  final String leadId;

  LeadDetailController(this._repository, this.leadId);

  final Rxn<LeadModel> lead = Rxn<LeadModel>();
  final RxInt selectedTab =
      0.obs; // 0=Activity, 1=Conversation, 2=Info, 3=AI Suggestions
  final RxBool isLoading = false.obs;
  final RxBool isSending = false.obs;
  final RxList<MessageModel> messages = <MessageModel>[].obs;
  final RxList<ActivityModel> activities = <ActivityModel>[].obs;
  final RxnString aiUsedSuggestion = RxnString();

  final TextEditingController messageInputController = TextEditingController();
  final TextEditingController noteInputController = TextEditingController();
  final ScrollController conversationScrollController = ScrollController();

  @override
  void onInit() {
    super.onInit();
    loadLead();
  }

  @override
  void onClose() {
    messageInputController.dispose();
    noteInputController.dispose();
    conversationScrollController.dispose();
    super.onClose();
  }

  Future<void> loadLead() async {
    try {
      isLoading.value = lead.value == null;
      final fetched = await _repository.getLeadById(leadId);
      if (fetched != null) {
        lead.value = fetched;
        messages.assignAll(fetched.messages);
        activities.assignAll(fetched.activities);
      }
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (e) {
      Get.log('Error loading lead: $e');
    } finally {
      isLoading.value = false;
    }
  }

  void selectTab(int index) {
    selectedTab.value = index;
  }

  Future<void> updateStage(String stage) async {
    final current = lead.value;
    if (current == null || current.status == stage) return;
    try {
      await _repository.updateLead(leadId, stage: stage);
      // Reload to pick up the recorded `stage_changed` activity.
      await loadLead();
      if (Get.isRegistered<LeadsListController>()) {
        Get.find<LeadsListController>().loadLeads();
      }
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    }
  }

  Future<void> sendMessage() async {
    final text = messageInputController.text.trim();
    final current = lead.value;
    if (text.isEmpty || current == null || isSending.value) return;
    if (current.isOptedOut) {
      SnackbarHelper.showError('This lead has opted out of messages.');
      return;
    }

    try {
      isSending.value = true;
      final key = generateIdempotencyKey();
      final MessageModel sent;
      if (current.isDemo) {
        final result = await Get.find<IBillingRepository>().sendDemoMessage(
          text,
          idempotencyKey: key,
        );
        sent = result.message;
      } else {
        sent = await Get.find<IMessagesRepository>().sendMessage(
          current.phone,
          text,
          idempotencyKey: key,
        );
      }
      if (Get.isRegistered<CreditsService>())
        Get.find<CreditsService>().refreshWallet();
      messageInputController.clear();
      // The backend does not link app-sent messages to the lead thread yet,
      // so show the sent message locally.
      messages.add(sent);
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!BillingPrompts.handleSendError(e))
        SnackbarHelper.showError(e.message);
    } finally {
      isSending.value = false;
    }
  }

  final RxBool isSavingNote = false.obs;

  Future<void> addNote() async {
    final text = noteInputController.text.trim();
    if (text.isEmpty || isSavingNote.value) return;
    isSavingNote.value = true;
    try {
      final activity = await _repository.addNote(leadId, text);
      noteInputController.clear();
      activities.insert(0, activity);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (_) {
      SnackbarHelper.showError('Could not save the note.');
    } finally {
      isSavingNote.value = false;
    }
  }

  void useSuggestion(String suggestion) {
    messageInputController.text = suggestion;
    aiUsedSuggestion.value = suggestion;
    selectTab(1); // switch to Conversation tab
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (conversationScrollController.hasClients) {
        conversationScrollController.animateTo(
          conversationScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }
}
