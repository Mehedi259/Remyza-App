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
WalletModel get _freeTrial => WalletModel.fromJson(billingFixtureData('wallet_free_trial'));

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
  store.addProduct('leads_100', price: r'$29.00', rawPrice: 29);
  store.addProduct('leads_500', price: r'$99.00', rawPrice: 99);
  store.addProduct('leads_1000', price: r'$179.00', rawPrice: 179);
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
    testWidgets('iOS: price, leads, trial, disclosure, links, restore', (tester) async {
      await openBilling(tester, AppRoutes.paywall);

      expect(find.text('Chesera Pro'), findsWidgets);
      expect(find.textContaining(r'$99.00'), findsWidgets);
      expect(find.textContaining('/ month'), findsOneWidget);
      expect(find.text('500 leads every month'), findsOneWidget);
      expect(find.text('1 phone number'), findsOneWidget);
      expect(find.text('All features'), findsOneWidget);
      expect(find.text('What counts as a lead'), findsOneWidget);
      expect(find.textContaining('A lead is one person who messages you.'), findsOneWidget);
      expect(
        find.text('7 days free with 50 leads. Your phone number is set up after your first payment.'),
        findsOneWidget,
      );
      expect(find.text('Your 500 monthly leads reset every month.'), findsOneWidget);
      expect(find.text('Extra leads never expire and are used after your monthly 500.'), findsOneWidget);
      expect(find.text('What uses credits'), findsNothing);
      expect(find.textContaining('New subscribers get a 7-day free trial'), findsOneWidget);
      expect(find.textContaining('renews automatically every month'), findsOneWidget);
      expect(find.textContaining('Apple Account'), findsOneWidget);
      expect(find.text('Start 7-day free trial'), findsOneWidget);
      expect(find.text(r'Then $99.00/month. Cancel anytime.'), findsOneWidget);
      expect(find.text('Free setup'), findsOneWidget);
      expect(find.textContaining('one-time setup'), findsNothing);
      expect(find.textContaining('credit', findRichText: true), findsNothing);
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

    testWidgets('trial off: Subscribe with price, no trial copy', (tester) async {
      final json = billingFixtureData('catalog')..['trial'] = {'enabled': false, 'credits': 0};
      await openBilling(tester, AppRoutes.paywall, catalog: BillingCatalog.fromJson(json));
      expect(find.text(r'Subscribe for $99.00/month'), findsOneWidget);
      expect(find.textContaining('free trial'), findsNothing);
      expect(find.textContaining('Payment is charged to your Apple Account when you confirm'), findsOneWidget);
    });

    testWidgets('Subscribe starts the store purchase with the account token', (tester) async {
      final env = await openBilling(tester, AppRoutes.paywall);
      await tester.ensureVisible(find.text('Start 7-day free trial'));
      await tester.tap(find.text('Start 7-day free trial'));
      await tester.pump();
      expect(env.store.nonConsumableBuys.single.applicationUserName, isNotEmpty);
      Get.find<IapService>().state.value = const PurchaseIdle();
      await tester.pumpAndSettle();
    });

    testWidgets('subscribed: manage + buy leads, no Subscribe', (tester) async {
      await openBilling(tester, AppRoutes.paywall, wallet: _subscribed);
      expect(find.text('Manage subscription'), findsOneWidget);
      expect(find.text('Buy more leads'), findsOneWidget);
      expect(find.text('Leads'), findsOneWidget);
      expect(find.text('leads left'), findsOneWidget);
      expect(find.textContaining('Subscribe for'), findsNothing);
      expect(find.textContaining('Start 7-day'), findsNothing);
    });

    testWidgets('in free trial: trial status and number-after-trial note', (tester) async {
      await openBilling(tester, AppRoutes.paywall, wallet: _freeTrial, platform: 'google');
      expect(find.textContaining('Free trial — ends'), findsOneWidget);
      expect(
        find.text(
          'Your phone number is set up after your free trial ends and your first payment goes through.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Buy leads', () {
    testWidgets('not subscribed: packs hidden, upgrade shown', (tester) async {
      await openBilling(tester, AppRoutes.buyCredits);
      expect(find.text('Buy Leads'), findsOneWidget);
      expect(find.text('Extra leads are available with Chesera Pro'), findsOneWidget);
      expect(find.text('Upgrade'), findsOneWidget);
      expect(find.text('100 leads'), findsNothing);
    });

    testWidgets('subscribed: packs with store prices; buy uses the store', (tester) async {
      final env = await openBilling(tester, AppRoutes.buyCredits, wallet: _subscribed);
      expect(find.text('100 leads'), findsOneWidget);
      expect(find.text('500 leads'), findsOneWidget);
      expect(find.text('1,000 leads'), findsOneWidget);
      expect(find.text(r'$0.29 per lead'), findsOneWidget);
      expect(find.text('Popular'), findsOneWidget);
      expect(find.text(r'$179.00'), findsOneWidget);
      expect(find.text('Extra leads never expire and are used after your monthly 500.'), findsOneWidget);
      expect(find.text('Restore Purchases'), findsOneWidget);

      await tester.tap(find.text(r'$29.00'));
      await tester.pump();
      expect(env.store.consumableBuys.single.autoConsume, isTrue); // iOS
      Get.find<IapService>().state.value = const PurchaseIdle();
      await tester.pumpAndSettle();
    });
  });

  testWidgets('402 from ChatController opens the out-of-leads sheet', (tester) async {
    await openBilling(tester, AppRoutes.home, wallet: _subscribed);
    AppRouter.router.push('/chat/1');
    await tester.pumpAndSettle();
    final repo = Get.find<IMessagesRepository>() as MockMessagesRepository;
    repo.sendError = const ApiException(
      statusCode: 402,
      code: 'insufficient_credits',
      message: "You're out of leads.",
    );
    final chat = Get.find<ChatController>();
    chat.messageInputController.text = 'Hello';
    await chat.sendMessage();
    await tester.pumpAndSettle();

    expect(find.text("You're out of leads"), findsOneWidget);
    expect(find.textContaining("the AI won't reply to them"), findsOneWidget);
    expect(find.text('Buy leads'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    expect(repo.idempotencyKeys.single, hasLength(32));

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    Get.delete<ChatController>(force: true); // stop polling
  });

  testWidgets('My Plan in free trial: leads card, trial status, people counted', (tester) async {
    await openBilling(tester, AppRoutes.myPlan, wallet: _freeTrial, platform: 'google');
    expect(find.textContaining('Free trial — ends'), findsOneWidget);
    expect(find.text('leads left'), findsOneWidget);
    expect(find.text('Trial 38'), findsOneWidget);
    expect(find.text('12 people counted this billing month'), findsOneWidget);
    expect(find.text('Leads used'), findsOneWidget);
    expect(find.text('Buy more leads'), findsWidgets);
    expect(find.textContaining('credit', findRichText: true), findsNothing);
    expect(tester.takeException(), isNull);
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
