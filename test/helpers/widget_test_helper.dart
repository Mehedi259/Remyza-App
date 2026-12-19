import 'package:get/get.dart';
import 'package:remyza/core/interfaces/i_auth_repository.dart';
import 'package:remyza/core/interfaces/i_billing_repository.dart';
import 'package:remyza/core/interfaces/i_business_repository.dart';
import 'package:remyza/core/interfaces/i_contact_repository.dart';
import 'package:remyza/core/interfaces/i_leads_repository.dart';
import 'package:remyza/core/interfaces/i_messages_repository.dart';
import 'package:remyza/core/interfaces/i_notification_repository.dart';
import 'package:remyza/core/interfaces/i_settings_repository.dart';
import 'package:remyza/core/interfaces/i_storage_service.dart';
import 'package:remyza/core/services/credits_service.dart';
import 'package:remyza/core/services/iap_service.dart';
import 'package:remyza/core/services/session_service.dart';

import '../mocks/fake_store_gateway.dart';
import '../mocks/mock_auth_repository.dart';
import '../mocks/mock_billing_repository.dart';
import '../mocks/mock_business_repository.dart';
import '../mocks/mock_contact_repository.dart';
import '../mocks/mock_leads_repository.dart';
import '../mocks/mock_messages_repository.dart';
import '../mocks/mock_notification_repository.dart';
import '../mocks/mock_settings_repository.dart';
import '../mocks/mock_storage_service.dart';

/// Registers in-memory fakes for every repository, mirroring
/// `AppDependencies.init()` without network access.
void registerFakeDependencies({bool loggedIn = true}) {
  final storage = MockStorageService(loggedIn: loggedIn);
  Get.put<IStorageService>(storage);
  Get.put<IAuthRepository>(MockAuthRepository(storage));
  Get.put<ISettingsRepository>(MockSettingsRepository());
  Get.put<IBusinessRepository>(MockBusinessRepository());
  Get.put<IContactRepository>(MockContactRepository());
  Get.put<ILeadsRepository>(MockLeadsRepository());
  Get.put<IMessagesRepository>(MockMessagesRepository());
  Get.put<INotificationRepository>(MockNotificationRepository());
  final session = Get.put(SessionService(storage, Get.find(), Get.find()));
  registerFakeBilling(session);
}

/// Billing fakes: in-memory backend + controllable store (no timers, no
/// lifecycle listener, no snackbars/URL launches).
({MockBillingRepository billing, FakeStoreGateway store, CreditsService credits, IapService iap})
registerFakeBilling(
  SessionService session, {
  MockBillingRepository? billing,
  FakeStoreGateway? store,
}) {
  final repo = billing ?? MockBillingRepository();
  final gateway = store ?? FakeStoreGateway();
  Get.put<IBillingRepository>(repo);
  final credits = Get.put(CreditsService(repo, session, walletDebounce: Duration.zero));
  final iap = Get.put(
    IapService(
      gateway,
      repo,
      session,
      credits,
      retryDelays: const [],
      restoreTimeout: Duration.zero,
      listenLifecycle: false,
      notify: (_, {isError = false}) {},
      openUrl: (_) async => true,
    ),
  );
  return (billing: repo, store: gateway, credits: credits, iap: iap);
}
