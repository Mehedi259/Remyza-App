import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:remyza/core/constants/app_routes.dart';
import 'package:remyza/core/errors/app_exceptions.dart';
import 'package:remyza/core/interfaces/i_billing_repository.dart';
import 'package:remyza/core/interfaces/i_messages_repository.dart';
import 'package:remyza/core/router/app_router.dart';
import 'package:remyza/core/services/credits_service.dart';
import 'package:remyza/core/services/iap_service.dart';
import 'package:remyza/core/services/session_service.dart';
import 'package:remyza/data/models/billing_models.dart';
import 'package:remyza/main.dart';
import 'package:remyza/modules/messages/controllers/chat_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/widget_test_helper.dart';
import '../../mocks/fake_store_gateway.dart';
import '../../mocks/mock_billing_repository.dart';
import '../../mocks/mock_messages_repository.dart';

WalletModel get _unsubscribed => WalletModel.fromJson(billingFixtureData('wallet_empty_trial'));
WalletModel get _subscribed => WalletModel.fromJson(billingFixtureData('wallet'));

/// Boots the real app (router + GetMaterialApp) with fakes and opens [route].
Future<({MockBillingRepository billing, FakeStoreGateway store})> openBilling(
  WidgetTester tester,
  String route, {
  String platform = 'apple',
  WalletModel? wallet,
  BillingCatalog? catalog,
}) async {
  registerFakeDependencies(loggedIn: true);
  // Replace the default billing fakes with configured ones.
  Get.delete<IapService>(force: true);
  Get.delete<CreditsService>(force: true);
  Get.delete<IBillingRepository>(force: true);
  final billing = MockBillingRepository(wallet: wallet ?? _unsubscribed, catalog: catalog);
  final store = FakeStoreGateway(platform: platform);
  store.addProduct('chesera_pro_monthly', price: r'$99.00', rawPrice: 99);
  store.addProduct('credits_250', price: r'$15.00', rawPrice: 15);
  store.addProduct('credits_1000', price: r'$45.00', rawPrice: 45);
  store.addProduct('credits_5000', price: r'$175.00', rawPrice: 175);
  store.addProduct('pro_setup_fee', price: r'$99.00', rawPrice: 99);
  registerFakeBilling(Get.find<SessionService>(), billing: billing, store: store);
  await Get.find<CreditsService>().refreshAll();

  tester.view.physicalSize = const Size(393, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  AppRouter.router.go(route);
  await tester.pumpWidget(const MyApp());
  await tester.pumpAndSettle();
  return (billing: billing, store: store);
}

TextButton _textButton(WidgetTester tester, String label) =>
    tester.widget<TextButton>(find.widgetWithText(TextButton, label));

void main() {
  // Same fonts as test/widget_test.dart so layouts match a device.
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    for (final alias in ['Inter', 'Nunito Sans', 'NunitoSans', 'Space Grotesk']) {
      await (FontLoader(alias)..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
    }
    final poppins = FontLoader('Poppins');
    for (final file in ['Poppins-Regular.ttf', 'Poppins-SemiBold.ttf', 'Poppins-Bold.ttf']) {
      poppins.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await poppins.load();
  });
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(Get.reset);

  group('Paywall', () {
    testWidgets('iOS: price, credits, rollover, disclosure, links, restore', (tester) async {
      await openBilling(tester, AppRoutes.paywall);

      expect(find.text('Chesera Pro'), findsWidgets);
      expect(find.textContaining(r'$99.00'), findsWidgets);
      expect(find.textContaining('/ month'), findsOneWidget);
      expect(find.text('1,000 credits every month'), findsOneWidget);
      expect(find.text('1 dedicated business number'), findsOneWidget);
      expect(find.text('Unused monthly credits roll over for 1 month, then expire.'), findsOneWidget);
      expect(find.text('Top-up credits never expire.'), findsOneWidget);
      expect(find.textContaining('renews automatically every month'), findsOneWidget);
      expect(find.textContaining('Apple Account'), findsOneWidget);
      expect(find.text(r'Subscribe for $99.00/month'), findsOneWidget);
      expect(find.text('Free setup'), findsOneWidget);
      expect(find.textContaining('one-time setup'), findsNothing);
      expect(find.textContaining('free trial', findRichText: true), findsNothing);
      expect(_textButton(tester, 'Terms of Use').onPressed, isNotNull);
      expect(_textButton(tester, 'Privacy Policy').onPressed, isNotNull);
      expect(find.text('Restore Purchases'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Android: Google Play disclosure', (tester) async {
      await openBilling(tester, AppRoutes.paywall, platform: 'google');
      expect(find.textContaining('billed through Google Play'), findsOneWidget);
      expect(find.textContaining('Apple Account'), findsNothing);
    });

    testWidgets('setup fee ON: setup line shown, Free-setup badge hidden', (tester) async {
      final json = billingFixtureData('catalog');
      (json['plan'] as Map)['setup_fee'] = {
        'enabled': true,
        'product': {'code': 'pro_setup_fee'},
      };
      await openBilling(tester, AppRoutes.paywall, catalog: BillingCatalog.fromJson(json));
      expect(find.text(r'+ one-time setup $99.00 to activate your number'), findsOneWidget);
      expect(find.text('Free setup'), findsNothing);
    });

    testWidgets('Subscribe starts the store purchase with the account token', (tester) async {
      final env = await openBilling(tester, AppRoutes.paywall);
      await tester.ensureVisible(find.text(r'Subscribe for $99.00/month'));
      await tester.tap(find.text(r'Subscribe for $99.00/month'));
      await tester.pump();
      expect(env.store.nonConsumableBuys.single.applicationUserName, isNotEmpty);
      Get.find<IapService>().state.value = const PurchaseIdle();
      await tester.pumpAndSettle();
    });

    testWidgets('subscribed: manage + buy credits, no Subscribe', (tester) async {
      await openBilling(tester, AppRoutes.paywall, wallet: _subscribed);
      expect(find.text('Manage subscription'), findsOneWidget);
      expect(find.text('Buy credits'), findsOneWidget);
      expect(find.textContaining('Subscribe for'), findsNothing);
    });
  });

  group('Buy credits', () {
    testWidgets('not subscribed: packs hidden, upgrade shown', (tester) async {
      await openBilling(tester, AppRoutes.buyCredits);
      expect(find.text('Top-ups are available with Chesera Pro'), findsOneWidget);
      expect(find.text('Upgrade'), findsOneWidget);
      expect(find.text('250 credits'), findsNothing);
    });

    testWidgets('subscribed: packs with store prices; buy uses the store', (tester) async {
      final env = await openBilling(tester, AppRoutes.buyCredits, wallet: _subscribed);
      expect(find.text('250 credits'), findsOneWidget);
      expect(find.text('Popular'), findsOneWidget);
      expect(find.text(r'$45.00'), findsOneWidget);
      expect(find.text('Top-up credits never expire and are used after your monthly credits.'), findsOneWidget);
      expect(find.text('Restore Purchases'), findsOneWidget);

      await tester.tap(find.text(r'$15.00'));
      await tester.pump();
      expect(env.store.consumableBuys.single.autoConsume, isTrue); // iOS
      Get.find<IapService>().state.value = const PurchaseIdle();
      await tester.pumpAndSettle();
    });
  });

  testWidgets('402 from ChatController opens the out-of-credits sheet', (tester) async {
    await openBilling(tester, AppRoutes.home, wallet: _subscribed);
    AppRouter.router.push('/chat/1');
    await tester.pumpAndSettle();
    final repo = Get.find<IMessagesRepository>() as MockMessagesRepository;
    repo.sendError = const ApiException(
      statusCode: 402,
      code: 'insufficient_credits',
      message: "You're out of credits.",
    );
    final chat = Get.find<ChatController>();
    chat.messageInputController.text = 'Hello';
    await chat.sendMessage();
    await tester.pumpAndSettle();

    expect(find.text("You're out of credits"), findsOneWidget);
    expect(find.text('Buy credits'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    expect(repo.idempotencyKeys.single, hasLength(32));

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    Get.delete<ChatController>(force: true); // stop polling
  });

  testWidgets('Settings: Delete Account tile navigates', (tester) async {
    await openBilling(tester, AppRoutes.home);
    AppRouter.router.push(AppRoutes.myPlan);
    await tester.pumpAndSettle();
    AppRouter.router.pop();
    await tester.pumpAndSettle();

    // Settings tab lives in the shell; open it via the router-independent view.
    final shell = find.text('Settings');
    if (shell.evaluate().isNotEmpty) {
      await tester.tap(shell.last);
      await tester.pumpAndSettle();
    }
    final tile = find.text('Delete Account');
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('This cannot be undone'), findsOneWidget);
  });
}
