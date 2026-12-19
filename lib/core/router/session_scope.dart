import 'package:get/get.dart';

import '../../modules/billing/controllers/demo_controller.dart';
import '../../modules/contacts/controllers/contact_form_controller.dart';
import '../../modules/contacts/controllers/contacts_list_controller.dart';
import '../../modules/contacts/controllers/edit_contact_controller.dart';
import '../../modules/contacts/controllers/import_contacts_controller.dart';
import '../../modules/home/controllers/home_controller.dart';
import '../../modules/home/controllers/notifications_controller.dart';
import '../../modules/leads/controllers/lead_detail_controller.dart';
import '../../modules/leads/controllers/leads_list_controller.dart';
import '../../modules/messages/controllers/chat_controller.dart';
import '../../modules/messages/controllers/conversation_list_controller.dart';
import '../../modules/messages/controllers/new_message_controller.dart';
import '../../modules/settings/controllers/auto_capture_controller.dart';
import '../../modules/settings/controllers/notifications_pref_controller.dart';
import '../../modules/settings/controllers/plan_controller.dart';
import '../../modules/settings/controllers/profile_controller.dart';
import '../../modules/settings/controllers/settings_controller.dart';
import '../../modules/settings/controllers/sms_number_controller.dart';
import '../../modules/shell/controllers/shell_controller.dart';
import '../services/session_service.dart';

/// Screen controllers live in GetX, not in the widget tree, so they outlive
/// a logout. Each new session starts with fresh ones: no data from the
/// previous account, and the Home tab selected.
class SessionScope {
  SessionScope._();

  static int? _epoch;

  /// Call where the signed-in app shell is built, before its bindings.
  static void ensureFresh() {
    final epoch = Get.find<SessionService>().sessionEpoch;
    if (_epoch == epoch) return;
    _epoch = epoch;
    _delete<ShellController>();
    _delete<HomeController>();
    _delete<NotificationsController>();
    _delete<SettingsController>();
    _delete<NotificationsPrefController>();
    _delete<AutoCaptureController>();
    _delete<ProfileController>();
    _delete<SmsNumberController>();
    _delete<PlanController>();
    _delete<ConversationListController>();
    _delete<NewMessageController>();
    _delete<ChatController>();
    _delete<LeadsListController>();
    _delete<LeadDetailController>();
    _delete<ContactsListController>();
    _delete<ContactFormController>();
    _delete<ImportContactsController>();
    _delete<EditContactController>();
    _delete<DemoController>();
  }

  static void _delete<T>() {
    if (Get.isRegistered<T>()) Get.delete<T>(force: true);
  }
}
