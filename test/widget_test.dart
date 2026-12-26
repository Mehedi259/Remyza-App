import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remyza/main.dart';
import 'package:remyza/core/router/app_router.dart';
import 'package:remyza/core/constants/app_routes.dart';
import 'package:remyza/modules/shell/controllers/shell_controller.dart';
import 'package:remyza/modules/business/controllers/business_setup_controller.dart';
import 'package:remyza/modules/messages/controllers/conversation_list_controller.dart';
import 'package:remyza/modules/contacts/controllers/import_contacts_controller.dart';
import 'package:remyza/modules/auth/controllers/verification_controller.dart';
import 'package:remyza/modules/messages/controllers/chat_controller.dart';
import 'package:remyza/shared/widgets/app_button.dart';
import 'package:remyza/shared/widgets/setup_form.dart';
import 'package:remyza/core/interfaces/i_auth_repository.dart';
import 'package:remyza/core/interfaces/i_business_repository.dart';

import 'helpers/widget_test_helper.dart';
import 'mocks/mock_auth_repository.dart';
import 'mocks/mock_business_repository.dart';

final _captureKey = GlobalKey();
Future<void> openApp(
  WidgetTester tester,
  String route, {
  Size size = const Size(393, 852),
  bool loggedIn = true,
}) async {
  registerFakeDependencies(loggedIn: loggedIn);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: 44, bottom: 24);
  AppRouter.router.go(route);
  await tester.pumpWidget(
    RepaintBoundary(key: _captureKey, child: const MyApp()),
  );
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Future<void> capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  await tester.runAsync(() async {
    for (final name in [
      'onboarding_image_1.png',
      'onboarding_image_2.png',
      'onboarding_image_3.png',
      'recent_activity_profile_1.png',
      'recent_activity_profile_2.png',
      'recent_activity_system_auto_reply.png',
    ]) {
      await precacheImage(
        AssetImage('assets/images/$name'),
        _captureKey.currentContext!,
      );
    }
  });
  await tester.pump();
  await tester.runAsync(() async {
    final boundary =
        _captureKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/ui-review')..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

MockAuthRepository authMock() =>
    Get.find<IAuthRepository>() as MockAuthRepository;

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    for (final alias in ['Nunito Sans', 'NunitoSans', 'Space Grotesk']) {
      await (FontLoader(
        alias,
      )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
    }
    for (final entry in {
      'Inter': ['Inter.ttf'],
      'Poppins': [
        'Poppins-Regular.ttf',
        'Poppins-SemiBold.ttf',
        'Poppins-Bold.ttf',
      ],
    }.entries) {
      final loader = FontLoader(entry.key);
      for (final file in entry.value) {
        loader.addFont(rootBundle.load('assets/fonts/$file'));
      }
      await loader.load();
    }
  });
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    Get.reset();
  });

  testWidgets(
    'onboarding advances to personal information without overflowing',
    (tester) async {
      await openApp(tester, AppRoutes.onboarding, loggedIn: false);
      await capture(tester, 'onboarding');
      expect(find.text('Losing leads every day?'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tapVisible(tester, find.text('Next').last);
      }
      await tapVisible(tester, find.text('Continue'));
      expect(find.text('Personal Info'), findsOneWidget);
      await capture(tester, 'personal-info');
      final next = tester.widget<AppButton>(find.byType(AppButton));
      expect(next.onPressed, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'email login sends an email OTP and opens business onboarding after verification',
    (tester) async {
      await openApp(tester, AppRoutes.login, loggedIn: false);
      await capture(tester, 'login');
      await tester.enterText(find.byType(TextFormField), 'not-an-email');
      await tester.tap(find.text('Send Otp'));
      await tester.pump();
      expect(find.text('Enter a valid email address'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'john@example.com');
      await tester.tap(find.text('Send Otp'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      final verification = Get.find<VerificationController>();
      expect(verification.isLogin.value, isTrue);
      expect(verification.email.value, 'john@example.com');
      expect(find.text('Check your Email'), findsOneWidget);
      expect(find.textContaining('jo***@example.com'), findsOneWidget);
      await capture(tester, 'verification');
      for (var i = 0; i < 6; i++) {
        await tester.enterText(find.byType(TextFormField).at(i), '${i + 1}');
      }
      // The sixth digit submits on its own.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Business Information'), findsOneWidget);
      expect(find.text('STEP 1 OF 4'), findsOneWidget);
      expect(authMock().verifications.single, (
        email: 'john@example.com',
        otp: '123456',
        isSignup: false,
      ));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('signup verifies the email and never mentions SMS', (
    tester,
  ) async {
    await openApp(tester, AppRoutes.personalInfo, loggedIn: false);
    expect(find.textContaining('SMS', findRichText: true), findsNothing);
    for (final (label, value) in [
      ('First Name', 'John'),
      ('Last Name', 'Smith'),
      ('Email', 'john@example.com'),
      ('Phone Number', '5551234567'),
      ('City', 'Austin'),
      ('Country', 'United States'),
    ]) {
      tester
              .widgetList<SetupField>(find.byType(SetupField))
              .firstWhere((field) => field.label == label)
              .controller
              .text =
          value;
    }
    await tapVisible(tester, find.byType(Checkbox));
    await tapVisible(tester, find.text('Next  →'));
    expect(find.text('Verify your Email'), findsOneWidget);
    expect(find.textContaining('jo***@example.com'), findsOneWidget);
    expect(find.textContaining('SMS'), findsNothing);
    for (var i = 0; i < 6; i++) {
      await tester.enterText(find.byType(TextFormField).at(i), '${i + 1}');
    }
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Business Information'), findsOneWidget);
    expect(authMock().verifications.single.isSignup, isTrue);
  });

  testWidgets('verify button stays above the keypad, which closes on tap', (
    tester,
  ) async {
    await openApp(
      tester,
      '${AppRoutes.verification}?email=john@example.com',
      size: const Size(375, 667),
      loggedIn: false,
    );
    await tester.tap(find.byType(TextFormField).first);
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 291);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomRight(find.byType(AppButton)).dy,
      lessThanOrEqualTo(667 - 291),
    );
    expect(tester.takeException(), isNull);
    await capture(tester, 'verification-keypad');

    final focus = Get.find<VerificationController>().otp1FocusNode;
    expect(focus.hasFocus, isTrue);
    await tester.tap(find.text('Check your Email'));
    await tester.pump();
    expect(focus.hasFocus, isFalse);
  });

  testWidgets('digits that land in one field fill the rest and submit', (
    tester,
  ) async {
    await openApp(
      tester,
      '${AppRoutes.verification}?email=john@example.com',
      loggedIn: false,
    );
    final controller = Get.find<VerificationController>();
    await tester.enterText(find.byType(TextFormField).first, '44');
    await tester.pump();
    expect(controller.otp1Controller.text, '4');
    expect(controller.fullOtp, '44');
    expect(controller.otp3FocusNode.hasFocus, isTrue);

    await tester.enterText(find.byType(TextFormField).at(2), '443098');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(authMock().verifications.single.otp, '443098');
    expect(find.text('Business Information'), findsOneWidget);
  });

  testWidgets('a rejected code clears the fields for another try', (
    tester,
  ) async {
    await openApp(
      tester,
      '${AppRoutes.verification}?email=john@example.com',
      loggedIn: false,
    );
    for (var i = 0; i < 6; i++) {
      await tester.enterText(find.byType(TextFormField).at(i), '0');
    }
    await tester.pump(const Duration(seconds: 1));
    final controller = Get.find<VerificationController>();
    expect(controller.fullOtp, isEmpty);
    expect(controller.otp1FocusNode.hasFocus, isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('business setup validates, retains prior steps, and opens help', (
    tester,
  ) async {
    await openApp(tester, AppRoutes.businessSetup);
    await capture(tester, 'business-step-1');
    await tapVisible(tester, find.text('Continue to Step 2 →'));
    expect(find.text('Business Information'), findsOneWidget);
    expect(find.text('BUSINESS NAME is required'), findsOneWidget);
    // Enter values through the actual fields, including dropdown selections.
    for (final field in tester.widgetList<SetupField>(
      find.byType(SetupField),
    )) {
      field.controller.text = switch (field.label) {
        'COUNTRY' => 'United States',
        'BUSINESS TYPE' => 'Private Company (LLC, Corporation, Partnership)',
        'INDUSTRY' => 'Software & Technology',
        'WEBSITE' => 'https://example.com',
        'BUSINESS EMAIL' => 'hello@example.com',
        _ => 'Example Business',
      };
    }
    await tester.pump();
    // Dropdown FormField state changes through the UI.
    for (final label in ['BUSINESS TYPE', 'INDUSTRY']) {
      final field = find.ancestor(
        of: find.text(label),
        matching: find.byType(SetupField),
      );
      final dropdown = find.descendant(
        of: field,
        matching: find.byType(DropdownButtonFormField<String>),
      );
      await tapVisible(tester, dropdown);
      await tester.tap(
        find
            .text(
              label == 'INDUSTRY'
                  ? 'Software & Technology'
                  : 'Private Company (LLC, Corporation, Partnership)',
            )
            .last,
      );
      await tester.pumpAndSettle();
    }
    await tapVisible(tester, find.text('Continue to Step 2 →'));
    expect(find.text('Legal & Representative'), findsOneWidget);
    await capture(tester, 'business-step-2');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Example Business'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'four setup steps preserve data, show help, and require attestations',
    (tester) async {
      final fields = <String, String>{
        'businessName': 'Example Studio',
        'country': 'United States',
        'businessType': 'Private Company (LLC, Corporation, Partnership)',
        'industry': 'Software & Technology',
        'description': 'Customer messaging software',
        'website': 'https://example.com',
        'businessEmail': 'hello@example.com',
        'businessHours': 'Mon – Fri, 9 AM – 5 PM',
        'legalName': 'Example Inc.',
        'taxIdType': 'EIN',
        'brandStreet': '123 Main Street',
        'brandCity': 'Austin',
        'brandState': 'TX',
        'brandPostalCode': '78701',
        'vertical': 'B2B SaaS / Enterprise Software',
        'representativeName': 'Alex Johnson',
        'representativeTitle': 'CEO',
        'representativeEmail': 'alex@example.com',
        'representativePhone': '+15551234567',
        'supportEmail': 'support@example.com',
        'supportPhone': '+15551234567',
        'privacyUrl': 'https://example.com/privacy',
        'termsUrl': 'https://example.com/terms',
        'optInUrl': 'https://example.com/contact',
        'optInDescription': 'Optional unchecked consent on our contact form.',
        'useCase': 'Customer care',
        'usUseCase': 'Customer Care & Appointment Reminders',
        'dailyVolume': '1000',
        'sample1': 'Thanks for contacting us. Reply STOP to opt out.',
        'sample2': 'Your appointment is tomorrow. Reply STOP to opt out.',
        'sample3': 'Reply HELP for support.',
        'optInMethod': 'web (Web Form)',
        'checkboxText': 'I agree to receive SMS messages.',
        'smsDisclaimer': 'Msg and data rates may apply. Reply STOP to opt out.',
        'optInMessage': 'Subscribed. Reply STOP to opt out.',
        'optOutMessage': 'Unsubscribed. Reply START to subscribe.',
        'helpMessage': 'Contact support@example.com. Reply STOP to opt out.',
        'wabaId': '109283746152431',
        'whatsappPhoneId': '102938475610293',
      };
      SharedPreferences.setMockInitialValues({
        'business_setup': jsonEncode({'fields': fields}),
      });
      await openApp(tester, AppRoutes.businessSetup);
      await tapVisible(tester, find.text('Continue to Step 2 →'));
      final tax = tester
          .widgetList<SetupField>(find.byType(SetupField))
          .firstWhere((f) => f.label == 'Tax ID (EIN / SSN)');
      tax.controller.text = '12-3456789';
      await tapVisible(tester, find.text('Continue to Step 3 →'));
      expect(find.text('Messaging & Compliance'), findsOneWidget);
      await capture(tester, 'business-step-3');
      await tapVisible(tester, find.byTooltip('About Opt-in URL'));
      expect(
        find.textContaining('Enter the public URL where customers'),
        findsOneWidget,
      );
      await capture(tester, 'opt-in-help');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Continue to Step 4 →'));
      expect(find.text('Messaging & WhatsApp'), findsOneWidget);
      await capture(tester, 'business-step-4');
      final token = tester
          .widgetList<SetupField>(find.byType(SetupField))
          .firstWhere((f) => f.secret);
      token.controller.text = 'test-session-token';
      await tapVisible(tester, find.text('⊙ Finish Setup'));
      expect(
        find.text('Confirm the required compliance attestations.'),
        findsOneWidget,
      );
      for (final label in [
        'No Mobile Information Sold or Shared',
        'SMS Consent is Optional',
        'SMS Checkbox Not Pre-filled',
        'Marketing Messages Disclosed',
      ]) {
        await tapVisible(tester, find.text(label));
      }
      await tapVisible(tester, find.text('⊙ Finish Setup'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          RegExp(r'^Good (Morning|Afternoon|Evening), Alex$'),
        ),
        findsOneWidget,
      );
      final submitted =
          (Get.find<IBusinessRepository>() as MockBusinessRepository)
              .submitted!;
      expect(submitted['name'], 'Example Studio');
      expect(submitted['sentdm_entity_type'], 'PRIVATE_PROFIT');
      expect(submitted['industry'], 1);
      expect(submitted['sentdm_opt_in_method'], 'web');
      expect(submitted['sentdm_messaging_use_case_us'], 'CUSTOMER_CARE');
      expect(submitted['sentdm_expected_daily_volume'], 1000);
      expect(submitted['sentdm_tax_id'], '12-3456789');
      expect(submitted['sentdm_brand_postal_code'], '78701');
      expect(submitted['sentdm_privacy_policy_no_mobile_sharing'], isTrue);
      expect(submitted['sentdm_whatsapp_access_token'], 'test-session-token');
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('business_setup'),
        isNot(contains('test-session-token')),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('all shell tabs, lead detail and chat render and navigate', (
    tester,
  ) async {
    await openApp(tester, AppRoutes.home);
    final shell = Get.find<ShellController>();
    for (var i = 0; i < 5; i++) {
      shell.changePage(i);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await capture(
        tester,
        ['home', 'contacts', 'leads', 'inbox', 'settings'][i],
      );
      expect(tester.takeException(), isNull, reason: 'tab $i');
    }
    shell.changePage(2);
    await tester.pumpAndSettle();
    await tester.tap(find.text('John Doe'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await capture(tester, 'lead-profile');
    await tester.tap(find.text('Conversation'));
    await tester.pumpAndSettle();
    await capture(tester, 'lead-conversation');
    await tester.tap(find.text('Info'));
    await tester.pumpAndSettle();
    await capture(tester, 'lead-info');
    await tester.tap(find.text('View Chat'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(Get.find<ChatController>().conversationId, '1');
    expect(find.text('John Doe'), findsWidgets);
    await capture(tester, 'chat');
    // The reply box is open by default; the menu hides and reopens it.
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byTooltip('Conversation options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide reply box'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('Conversation options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write a reply'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Stop the chat polling timer.
    Get.delete<ChatController>(force: true);
  });

  testWidgets('settings destinations and compact phone layouts render', (
    tester,
  ) async {
    await openApp(tester, AppRoutes.home, size: const Size(360, 740));
    for (final route in [
      AppRoutes.profile,
      AppRoutes.contactForm,
      AppRoutes.importContacts,
      AppRoutes.autoCapture,
      AppRoutes.autoCaptureSimulation,
      AppRoutes.welcomeMessageEdit,
      AppRoutes.whatsappConfiguration,
      AppRoutes.deleteAccount,
      AppRoutes.helpSupport,
      AppRoutes.sendEmail,
      AppRoutes.myPlan,
      AppRoutes.smsNumber,
    ]) {
      AppRouter.router.push(route);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await capture(tester, route.replaceAll('/', '-'));
      expect(tester.takeException(), isNull, reason: route);
      AppRouter.router.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'WhatsApp token is masked and delete requires exact confirmation',
    (tester) async {
      await openApp(tester, AppRoutes.whatsappConfiguration);
      final secret = find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == '' && w.obscureText,
      );
      expect(secret, findsOneWidget);
      await tester.tap(find.byTooltip('Show token'));
      await tester.pump();
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.obscureText),
        findsNothing,
      );
      AppRouter.router.go(AppRoutes.deleteAccount);
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppButton>(find.byType(AppButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'delete');
      await tester.pump();
      expect(
        tester.widget<AppButton>(find.byType(AppButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'DELETE');
      await tester.pump();
      expect(
        tester.widget<AppButton>(find.byType(AppButton)).onPressed,
        isNotNull,
      );
    },
  );

  test(
    'setup draft restores values without storing credentials or tax IDs',
    () async {
      final data = BusinessSetupController();
      data.field('businessName').text = 'Example';
      data.field('accessToken').text = 'secret-token';
      data.field('taxId').text = 'secret-tax-id';
      await data.save();
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('business_setup')!;
      expect(raw.contains('secret-token'), isFalse);
      expect(raw.contains('secret-tax-id'), isFalse);
      expect(jsonDecode(raw)['fields']['businessName'], 'Example');
      final restored = BusinessSetupController();
      await restored.load();
      expect(restored.field('businessName').text, 'Example');
      data.dispose();
      restored.dispose();
    },
  );

  testWidgets(
    'inbox searches phone numbers and CSV mapping imports real rows',
    (tester) async {
      await openApp(tester, AppRoutes.home);
      final inbox = Get.find<ConversationListController>();
      await tester.pump(const Duration(seconds: 1));
      inbox.setSearchQuery('2345678');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(inbox.filteredConversations.single.name, 'John Doe');
      final importer = Get.find<ImportContactsController>();
      importer.headers.assignAll(['Name', 'Phone', 'Email']);
      importer.csvData.assignAll([
        ['Name', 'Phone', 'Email'],
        ['New Contact', '+15550001111', 'new@example.com'],
      ]);
      importer.mappedNameHeader.value = 'Name';
      importer.mappedPhoneHeader.value = 'Phone';
      importer.mappedEmailHeader.value = 'Email';
      importer.proceedToPreview();
      expect(importer.currentStep.value, 3);
      expect(importer.parsedContacts.single.name, 'New Contact');
    },
  );
}
