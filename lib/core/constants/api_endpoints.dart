/// Backend routes. Every path ends with `/` because the Django backend
/// requires trailing slashes.
///
/// Override the host per environment:
/// `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8005/api/v1`
class ApiEndpoints {
  ApiEndpoints._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.trychesera.com/api/v1',
  );

  // ─── Auth ────────────────────────────────────────────────────────────────
  static const String signup = '/client/auth/signup/';
  static const String sendOtp = '/client/auth/send-otp/';
  static const String verifyOtp = '/client/auth/verify-otp/';
  static const String tokenRefresh = '/auth/token/refresh/';

  // ─── Current user ────────────────────────────────────────────────────────
  static const String me = '/me/';
  static const String cheseraNumber = '/me/chesera-number/';
  static const String planAndProgress = '/me/plan-and-progress/';

  // ─── Business ────────────────────────────────────────────────────────────
  static const String businessSetup = '/business/profile/setup/';
  static const String businessProfile = '/me/business-profile/';
  static const String businessSettings = '/me/business-settings/';
  static const String businessTypes = '/business-types/';
  static const String industries = '/industries/';

  // ─── Notification preferences ────────────────────────────────────────────
  static const String notificationSettings =
      '/me/notification-settings/current/';
  static const String notificationSettingsAll =
      '/me/notification-settings/all-notification/';
  static const String notificationSettingsToggle =
      '/me/notification-settings/toggle/';

  // ─── Welcome message & AI ────────────────────────────────────────────────
  static const String welcomeMessage = '/welcome-message/';
  static const String aiStructureMessage = '/ai/messages/structure/';

  // ─── CRM ─────────────────────────────────────────────────────────────────
  static const String contacts = '/contacts/';
  static String contact(String id) => '/contacts/$id/';
  static const String contactsUploadCsv = '/contacts/upload-csv/';

  static const String leads = '/leads/';
  static String lead(String id) => '/leads/$id/';
  static String leadConversation(String id) => '/leads/$id/conversation/';
  static String leadMarkRead(String id) => '/leads/$id/mark-read/';
  static String leadNotes(String id) => '/leads/$id/notes/';
  static const String leadsInbox = '/leads/inbox/';
  static const String leadsStats = '/leads/stats/';

  // ─── Sent.dm messaging ───────────────────────────────────────────────────
  static const String sentdmProfileCreate = '/sentdm/profiles/create/';
  static const String sentdmProfileCurrent = '/sentdm/profiles/current/';
  static const String sentdmProfileSync = '/sentdm/profiles/sync/';
  static const String sentdmProfileComplete = '/sentdm/profiles/complete/';
  static const String sentdmWhatsAppConnect =
      '/sentdm/profiles/whatsapp/connect/';
  static const String sentdmComplianceReadiness =
      '/sentdm/compliance/readiness/';
  static const String sentdmCampaignCreate = '/sentdm/campaigns/create/';
  static const String sentdmSend = '/sentdm/messages/send/';
  static const String sentdmSendSandbox = '/sentdm/messages/send-sandbox/';

  // ─── Notifications ───────────────────────────────────────────────────────
  static const String notifications = '/notifications/';
  static String notificationMarkRead(String id) =>
      '/notifications/$id/mark-read/';
  static const String notificationsMarkAllRead =
      '/notifications/mark-all-read/';
  static const String notificationsUnreadCount = '/notifications/unread-count/';
  static const String notificationsClearRead = '/notifications/clear-read/';

  // ─── Billing (IAP + credits) ─────────────────────────────────────────────
  static const String billingCatalog = '/billing/catalog/';
  static const String billingWallet = '/billing/wallet/';
  static const String billingTransactions = '/billing/wallet/transactions/';
  static const String billingUsage = '/billing/usage/';
  static const String billingEstimate = '/billing/estimate/';
  static const String billingSubscription = '/billing/subscription/';
  static const String billingVerify = '/billing/purchases/verify/';
  static const String billingSync = '/billing/purchases/sync/';
  static const String demoStart = '/billing/demo/start/';
  static const String demoSend = '/billing/demo/messages/send/';

  // ─── Support & legal ─────────────────────────────────────────────────────
  static const String faqs = '/faqs/';
  static const String terms = '/terms/';
  static const String privacy = '/privacy/';
  static const String feedbackSubmit = '/feedback/submit/';
}
