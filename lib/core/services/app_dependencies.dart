import 'package:get/get.dart';

import '../../data/datasources/api_client.dart';
import '../../data/datasources/store_gateway.dart';
import '../../data/repositories/billing_repository_impl.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/business_repository_impl.dart';
import '../../data/repositories/contact_repository_impl.dart';
import '../../data/repositories/leads_repository_impl.dart';
import '../../data/repositories/messages_repository_impl.dart';
import '../../data/repositories/notification_repository_impl.dart';
import '../../data/repositories/settings_repository_impl.dart';
import '../interfaces/i_auth_repository.dart';
import '../interfaces/i_billing_repository.dart';
import '../interfaces/i_business_repository.dart';
import '../interfaces/i_contact_repository.dart';
import '../interfaces/i_leads_repository.dart';
import '../interfaces/i_messages_repository.dart';
import '../interfaces/i_notification_repository.dart';
import '../interfaces/i_settings_repository.dart';
import '../interfaces/i_storage_service.dart';
import 'credits_service.dart';
import 'iap_service.dart';
import 'session_service.dart';
import 'shared_prefs_service.dart';

/// Registers the networking stack and repositories for the whole app.
class AppDependencies {
  AppDependencies._();

  static Future<void> init() async {
    final storage = await StorageService.init();
    final api = ApiClient(storage);

    Get.put<IStorageService>(storage, permanent: true);
    Get.put<ApiClient>(api, permanent: true);
    Get.put<IAuthRepository>(AuthRepositoryImpl(api, storage), permanent: true);
    Get.put<ISettingsRepository>(SettingsRepositoryImpl(api), permanent: true);
    Get.put<IBusinessRepository>(BusinessRepositoryImpl(api), permanent: true);
    Get.put<IContactRepository>(ContactRepositoryImpl(api), permanent: true);
    Get.put<ILeadsRepository>(LeadsRepositoryImpl(api), permanent: true);
    Get.put<IMessagesRepository>(MessagesRepositoryImpl(api, storage), permanent: true);
    Get.put<INotificationRepository>(NotificationRepositoryImpl(api), permanent: true);

    final session = Get.put(
      SessionService(storage, Get.find(), Get.find()),
      permanent: true,
    );
    api.onSessionExpired = session.onSessionEnded;

    // Billing: the purchase stream must be listened to before runApp so
    // purchases finished while the app was closed are never missed.
    final billing = Get.put<IBillingRepository>(BillingRepositoryImpl(api), permanent: true);
    final credits = Get.put(CreditsService(billing, session), permanent: true);
    final iap = Get.put(
      IapService(StoreGateway(), billing, session, credits),
      permanent: true,
    );
    await iap.init();
  }
}
