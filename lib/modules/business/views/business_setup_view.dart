import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:country_picker/country_picker.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/setup_form.dart';
import '../controllers/business_setup_controller.dart';

class BusinessSetupView extends StatefulWidget {
  const BusinessSetupView({super.key});
  @override
  State<BusinessSetupView> createState() => _BusinessSetupViewState();
}

class _BusinessSetupViewState extends State<BusinessSetupView> {
  final _data = BusinessSetupController();
  final _forms = List.generate(4, (_) => GlobalKey<FormState>());
  final _scroll = ScrollController();
  final _attestationKeys = <String, GlobalKey>{};
  int _step = 0;
  bool _loading = true, _saving = false;
  Uint8List? _logo;
  String? _logoName;
  bool _svgLogo = false;
  static const _titles = [
    'Business Information',
    'Legal & Representative',
    'Messaging & Compliance',
    'Messaging & WhatsApp',
  ];
  static const _subtitles = [
    'Tell us about your business to personalize your pipeline & messaging.',
    'Provide your business and authorized representative details.',
    'Provide your messaging and customer consent information.',
    'Complete your messaging setup to activate auto-replies and real-time syncing.',
  ];
  static const _headers = [
    'Company Basics',
    'Contact & Address',
    'Industry & Size',
    'Verification & Review',
  ];
  static const _help = {
    'optInUrl':
        'Enter the public URL where customers give permission to receive SMS messages. This page should show the SMS checkbox, disclaimer, privacy policy link, and terms link.',
    'optInDescription':
        'Customers visit https://example.com/contact from the business website, fill out the contact form, and optionally check an unchecked SMS consent box before submitting. The checkbox explains that they agree to receive customer-care SMS messages from Example Realty.',
    'useCase':
        'We send conversational replies, appointment updates, and follow-up messages to leads who contacted our business and opted in to SMS.',
    'optInMessage':
        'Thanks for opting in to SMS updates. Msg and data rates may apply. Msg frequency may vary. Reply HELP for help or STOP to opt out.',
    'optOutMessage':
        'You have been unsubscribed and will no longer receive SMS messages. Reply START to opt back in.',
    'helpMessage':
        'For help, contact support@example.com or call +15551234567. Msg and data rates may apply. Reply STOP to opt out.',
  };
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await _data.load();
      await _data.loadRemote();
      final savedLogo = _data.field('logoData').text;
      if (savedLogo.isNotEmpty) {
        _logo = base64Decode(savedLogo);
        _svgLogo = _data.field('logoType').text == 'svg';
      }
    } catch (_) {
      /* Start with a blank form if a draft cannot be read. */
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _data.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final invalid = _forms[_step].currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      SnackbarHelper.showError('Please fill in the highlighted fields.');
      // Bring the first field with an error into view.
      final first = invalid.first.context;
      if (first.mounted) {
        Scrollable.ensureVisible(
          first,
          alignment: 0.2,
          duration: const Duration(milliseconds: 300),
        );
      }
      return;
    }
    final unconfirmed = _step == 3
        ? _data.requiredAttestations
              .where((k) => _data.attestations[k] != true)
              .toList()
        : const <String>[];
    if (unconfirmed.isNotEmpty) {
      SnackbarHelper.showError('Confirm the required compliance attestations.');
      // Bring the first unticked attestation into view.
      final first = _attestationKeys[unconfirmed.first]?.currentContext;
      if (first != null && first.mounted) {
        Scrollable.ensureVisible(
          first,
          alignment: 0.2,
          duration: const Duration(milliseconds: 300),
        );
      }
      return;
    }
    setState(() => _saving = true);
    try {
      await _data.save();
      if (!mounted) return;
      if (_step < 3) {
        setState(() => _step++);
        _scroll.jumpTo(0);
      } else {
        await _data.submit(
          logoBytes: _svgLogo ? null : _logo,
          logoFilename: _logoName,
        );
        SnackbarHelper.showSuccess('Business profile saved.');
        if (!mounted) return;
        // Opened from Settings → Business Info: go back there.
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      }
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
      final field = e.fieldErrors.keys.firstWhere(
        (k) => k != 'non_field_errors' && k != 'missing_fields',
        orElse: () => '',
      );
      if (field.isNotEmpty && mounted) {
        setState(() => _step = BusinessSetupController.stepForField(field));
        _scroll.jumpTo(0);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save setup. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
      _scroll.jumpTo(0);
    } else if (context.canPop()) {
      context.pop();
    } else {
      // Right after sign-up there is nothing to go back to: the account
      // already exists, and the app needs a business profile to work.
      SnackbarHelper.showInfo(
        'Finish your business setup to start using Chesera.',
      );
    }
  }

  Future<void> _pickLogo() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        // The backend ImageField rejects SVG.
        allowedExtensions: ['png', 'jpg', 'jpeg'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null) throw StateError('Unable to read image');
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Choose an image under 5 MB.')),
          );
        }
        return;
      }
      if (mounted) {
        setState(() {
          _logo = bytes;
          _logoName = file.name;
          _svgLogo = file.extension?.toLowerCase() == 'svg';
          _data.field('logoData').text = base64Encode(bytes);
          _data.field('logoType').text = _svgLogo ? 'svg' : 'raster';
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open this image.')),
        );
      }
    }
  }

  Widget _field(
    String key,
    String label, {
    String? hint,
    int lines = 1,
    bool required = true,
    TextInputType? type,
    List<String>? options,
    IconData? icon,
  }) => SetupField(
    key: ValueKey('$_step-$key'),
    label: label,
    controller: _data.field(key),
    hint: hint,
    lines: lines,
    required: required,
    keyboardType: type,
    options: options,
    icon: icon,
    help: _help[key],
    secret: key == 'accessToken',
  );
  Widget _url(String key, String label, String hint, {bool required = true}) =>
      _field(
        key,
        label,
        hint: hint,
        type: TextInputType.url,
        required: required,
      );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == 0,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && _step > 0) _back();
    },
    child: Scaffold(
      backgroundColor: const Color(0xFFFAF8FF),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAF8FF),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _back,
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
        ),
        title: Column(
          children: [
            Text(
              'BUSINESS SETUP',
              style: TextStyle(
                fontSize: 10.sp,
                letterSpacing: 1.1,
                color: const Color(0xFF7C7D91),
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _headers[_step],
              style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: EdgeInsets.only(right: 22.w),
            child: CircleAvatar(
              radius: 17.r,
              backgroundColor: AppColors.primary,
              child: Icon(
                Icons.person_outline,
                color: Colors.white,
                size: 19.r,
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(16.h),
          child: Padding(
            padding: EdgeInsets.fromLTRB(26.w, 0, 26.w, 12.h),
            child: Row(
              children: List.generate(
                4,
                (i) => Expanded(
                  child: Container(
                    height: 4.h,
                    margin: EdgeInsets.symmetric(horizontal: 2.w),
                    decoration: BoxDecoration(
                      color: i <= _step
                          ? AppColors.primary
                          : const Color(0xFFDFE3EF),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.all(26.w),
                child: Form(
                  key: _forms[_step],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'STEP ${_step + 1} OF 4',
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          letterSpacing: 1,
                        ),
                      ),
                      SizedBox(height: 12.h),
                      Text(
                        _titles[_step],
                        style: TextStyle(
                          fontSize: 26.sp,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF172033),
                          height: 1.2,
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        _subtitles[_step],
                        style: TextStyle(
                          fontSize: 14.sp,
                          height: 1.4,
                          color: const Color(0xFF77798A),
                        ),
                      ),
                      SizedBox(height: 20.h),
                      ...switch (_step) {
                        0 => _business(),
                        1 => _legal(),
                        2 => _messaging(),
                        _ => _review(),
                      },
                      SizedBox(height: 22.h),
                      AppButton(
                        text: _step < 3
                            ? 'Continue to Step ${_step + 2} →'
                            : '⊙ Finish Setup',
                        isLoading: _saving,
                        onPressed: _next,
                      ),
                      SizedBox(height: 32.h),
                    ],
                  ),
                ),
              ),
            ),
    ),
  );

  List<Widget> _business() => [
    Text(
      'BUSINESS LOGO',
      style: TextStyle(
        fontSize: 11.sp,
        color: const Color(0xFF7C7D91),
        fontWeight: FontWeight.w700,
      ),
    ),
    SizedBox(height: 10.h),
    InkWell(
      onTap: _pickLogo,
      borderRadius: BorderRadius.circular(12.r),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(24.r),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Column(
          children: [
            if (_logo != null)
              (_svgLogo
                  ? SvgPicture.memory(_logo!, height: 64.h, width: 64.w)
                  : Image.memory(
                      _logo!,
                      height: 64.h,
                      width: 64.w,
                      fit: BoxFit.contain,
                    ))
            else
              Icon(
                Icons.cloud_upload_outlined,
                size: 38.r,
                color: AppColors.primary,
              ),
            SizedBox(height: 8.h),
            Text(
              'Upload Logo',
              style: TextStyle(
                fontSize: 12.sp,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              'PNG or JPG up to 5MB',
              style: TextStyle(fontSize: 10.sp, color: const Color(0xFF949CA9)),
            ),
          ],
        ),
      ),
    ),
    SizedBox(height: 24.h),
    _field(
      'businessName',
      'BUSINESS NAME',
      hint: 'Apex Growth Studio',
      icon: Icons.business_outlined,
    ),
    GestureDetector(
      onTap: () => showCountryPicker(
        context: context,
        countryFilter: BusinessSetupController.supportedCountries,
        onSelect: (country) => setState(() {
          _data.field('country').text = country.name;
          _data.field('countryCode').text = country.countryCode;
        }),
      ),
      child: AbsorbPointer(
        child: _field(
          'country',
          'COUNTRY',
          hint: 'Select country',
          icon: Icons.public,
        ),
      ),
    ),
    _field(
      'businessType',
      'BUSINESS TYPE',
      hint: 'Select business type',
      options: BusinessSetupController.entityTypes.keys.toList(),
    ),
    if (_data.businessTypes.isNotEmpty)
      _field(
        'businessCategory',
        'BUSINESS CATEGORY',
        hint: 'Select business category',
        required: false,
        options: _data.businessTypes.map((t) => t.name).toList(),
      ),
    // Only the backend's industries can be saved (the payload sends their
    // ids), so the field is hidden until the backend returns some.
    if (_data.industries.isNotEmpty)
      _field(
        'industry',
        'INDUSTRY',
        hint: 'Select industry',
        options: _data.industries.map((t) => t.name).toList(),
      ),
    _field(
      'description',
      'DESCRIPTION',
      hint: 'Tell us about your business',
      lines: 4,
    ),
    _url('website', 'WEBSITE', 'https://www.apexgrowth.io'),
    _field(
      'businessEmail',
      'BUSINESS EMAIL',
      hint: 'ops@apexgrowth.io',
      type: TextInputType.emailAddress,
      icon: Icons.alternate_email,
    ),
    _field(
      'businessHours',
      'BUSINESS HOURS',
      hint: 'Mon – Fri, 9:00 AM – 6:00 PM EST',
      icon: Icons.schedule,
    ),
  ];
  List<Widget> _legal() => [
    SetupSection(
      title: 'Section 1 • Business Legal Information',
      children: [
        _field(
          'legalName',
          'Legal Business Name',
          hint: 'Acme Technologies Inc.',
          icon: Icons.business,
        ),
        _field(
          'taxIdType',
          'Tax ID Type',
          hint: 'Select tax ID type',
          options: BusinessSetupController.taxIdTypes,
        ),
        _field(
          'taxId',
          'Tax ID (EIN / SSN)',
          hint: 'XX-XXXXXXX (EIN / Tax ID)',
        ),
        _field(
          'vertical',
          'Business Vertical',
          hint: 'Select business vertical',
          options: BusinessSetupController.verticals.keys.toList(),
        ),
        const SetupNotice(
          title: 'Legal Representative',
          message: 'Must have signatory authority for company',
          icon: Icons.verified_user_outlined,
        ),
      ],
    ),
    SetupSection(
      title: 'Section 2 • Business Address',
      children: [
        _field(
          'brandStreet',
          'Street Address',
          hint: '123 Main Street, Suite 100',
          icon: Icons.location_on_outlined,
        ),
        _field('brandCity', 'City', hint: 'Austin'),
        _field('brandState', 'State / Province', hint: 'TX'),
        _field('brandPostalCode', 'Postal Code', hint: '78701'),
      ],
    ),
    SetupSection(
      title: 'Section 3 • Authorized Representative',
      children: [
        _field(
          'representativeName',
          'Authorized Representative Name',
          hint: 'Alex Johnson',
          icon: Icons.person_outline,
        ),
        _field(
          'representativeTitle',
          'Authorized Representative Title',
          hint: 'Chief Executive Officer',
        ),
        _field(
          'representativeEmail',
          'Authorized Representative Email',
          hint: 'alex@acmetechnologies.io',
          type: TextInputType.emailAddress,
        ),
        _field(
          'representativePhone',
          'Authorized Representative Phone',
          hint: '+1 (555) 014-8872',
          type: TextInputType.phone,
        ),
      ],
    ),
    SetupSection(
      title: 'Section 4 • Customer Support',
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: 16.h),
          child: Text(
            'These channels will be displayed in customer notifications and billing receipt notices.',
            style: TextStyle(fontSize: 12.sp, color: const Color(0xFF7C7D91)),
          ),
        ),
        _field(
          'supportEmail',
          'Support Email',
          hint: 'support@acmetechnologies.io',
          type: TextInputType.emailAddress,
        ),
        _field(
          'supportPhone',
          'Support Phone',
          hint: '+1 (800) 555-0199',
          type: TextInputType.phone,
        ),
      ],
    ),
    const SetupNotice(
      title: 'Data Privacy & Protection',
      message: 'Your identity records are collected for business setup.',
      icon: Icons.shield_outlined,
    ),
  ];
  List<Widget> _messaging() => [
    SetupSection(
      title: 'Customer Consent & Policies',
      children: [
        _url('privacyUrl', 'Privacy Policy URL', 'https://acme.com/privacy'),
        _url('termsUrl', 'Terms URL', 'https://acme.com/terms'),
        _url('optInUrl', 'Opt-in URL', 'https://acme.com/checkout#sms-optin'),
        _field(
          'optInDescription',
          'Opt-in Description',
          hint: 'Describe how customers give permission to receive messages.',
          lines: 4,
        ),
      ],
    ),
    ..._messageFields(),
    SetupSection(
      title: 'Expected Volume',
      children: [
        _field(
          'dailyVolume',
          'Expected Daily Volume',
          hint: 'e.g. 1000 messages / day',
          type: TextInputType.number,
        ),
        const SetupNotice(
          title: '',
          message: 'Standard throughput applies     15 MPS max',
          icon: Icons.speed,
        ),
      ],
    ),
  ];
  List<Widget> _messageFields() => [
    SetupSection(
      title: 'Messaging Use Case',
      children: [
        _field(
          'useCase',
          'Messaging Use Case',
          hint: 'Describe how your business will use SMS messaging...',
          lines: 3,
        ),
        _field(
          'usUseCase',
          'US Messaging Use Case',
          hint: 'Customer Care',
          options: BusinessSetupController.usUseCases.keys.toList(),
        ),
      ],
    ),
    SetupSection(
      title: 'Sample Messages • Include STOP/HELP',
      children: [
        _field(
          'sample1',
          'Sample Message 1',
          hint: 'Hi John, your order #1234 has shipped! Reply STOP to cancel.',
          lines: 3,
        ),
        _field(
          'sample2',
          'Sample Message 2',
          hint:
              'Your appointment is tomorrow at 2 PM. Reply YES to confirm or STOP to opt out.',
          lines: 3,
        ),
        _field(
          'sample3',
          'Sample Message 3',
          hint:
              'Thanks for your inquiry. A representative will be with you shortly. Reply HELP for support.',
          lines: 3,
        ),
      ],
    ),
  ];
  Widget _attestation(String key, String title, String text) =>
      CheckboxListTile(
        key: _attestationKeys.putIfAbsent(key, GlobalKey.new),
        value: _data.attestations[key] ?? false,
        onChanged: (v) => setState(() => _data.attestations[key] = v ?? false),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: const Color(0xFF4430D8),
        title: Text(
          title,
          style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(text, style: TextStyle(fontSize: 12.sp, height: 1.4)),
      );
  List<Widget> _review() => [
    const SetupNotice(
      title: 'Compliance & Delivery',
      message: 'Standard carrier opt-in/out patterns ensure compliant routing.',
      icon: Icons.forum_outlined,
    ),
    SetupSection(
      title: 'Customer Consent & Policies',
      children: [
        _field(
          'optInMethod',
          'Opt-in Method',
          hint: 'Select opt-in method',
          options: BusinessSetupController.optInMethods.keys.toList(),
        ),
        _url('privacyUrl', 'Privacy Policy URL', 'https://acme.com/privacy'),
        _url('termsUrl', 'Terms URL', 'https://acme.com/terms'),
        _url(
          'startingUrl',
          'Starting URL',
          'https://example.com/',
          required: false,
        ),
        _url(
          'formUrl',
          'Form URL',
          'https://example.com/contact',
          required: false,
        ),
        _url(
          'optInUrl',
          'Opt-in Page URL',
          'https://acme.com/checkout#sms-optin',
        ),
        _url(
          'proofUrl',
          'Screenshot Proof URL',
          'https://dropbox.com/...',
          required: false,
        ),
        _field('optInDescription', 'Opt-in Description', lines: 4),
        _field(
          'checkboxText',
          'Exact Checkbox Text',
          hint: 'I agree to receive SMS messages from Acme Technologies.',
          lines: 3,
        ),
        _field(
          'smsDisclaimer',
          'SMS Disclaimer Text',
          hint:
              'You are opting in to receive customer-care texts. Msg and data rates may apply.',
          lines: 3,
        ),
      ],
    ),
    SetupSection(
      title: 'Compliance Attestations • 10DLC Verification',
      children: [
        _attestation(
          'privacy',
          'No Mobile Information Sold or Shared',
          'Privacy policy explicitly states mobile info will not be sold or shared with third parties for marketing.',
        ),
        _attestation(
          'optional',
          'SMS Consent is Optional',
          'SMS consent is optional and separate from general form submission.',
        ),
        _attestation(
          'unchecked',
          'SMS Checkbox Not Pre-filled',
          'Consent checkbox is unticked by default.',
        ),
        _attestation(
          'disclosed',
          'Marketing Messages Disclosed',
          'Form clearly discloses that recipient is accepting marketing/promotional texts.',
        ),
        _attestation(
          'donations',
          'Donation Solicitation Disclosed',
          'Disclosed for charity/political campaigns if donations may be solicited.',
        ),
        SizedBox(height: 12.h),
      ],
    ),
    SetupSection(
      title: 'Customer Response Messages',
      children: [
        _field(
          'optInMessage',
          'Opt-in Confirmation Message',
          hint:
              'You are subscribed to updates. Msg & data rates may apply. Reply STOP to quit, HELP for help.',
          lines: 4,
        ),
        _field(
          'optOutMessage',
          'Opt-out Confirmation Message',
          hint:
              'You have successfully unsubscribed. Reply START to resubscribe.',
          lines: 4,
        ),
        _field(
          'helpMessage',
          'Help Response Message',
          hint:
              'For assistance, call your support number or email. Reply STOP to cancel.',
          lines: 4,
        ),
      ],
    ),
    ..._messageFields(),
    // WhatsApp is optional for the business profile.
    WhatsAppFields(controller: _data, required: false),
    SetupSection(
      title: 'Expected Volume',
      children: [
        _field(
          'dailyVolume',
          'Expected Daily Volume',
          type: TextInputType.number,
        ),
        const SetupNotice(
          title: '',
          message: 'Standard throughput applies     15 MPS max',
          icon: Icons.speed,
        ),
      ],
    ),
    const SetupNotice(
      title: 'Ready to Finalize',
      message: 'Review your details before finishing setup.',
      icon: Icons.check_circle_outline,
    ),
  ];
}

class WhatsAppFields extends StatelessWidget {
  const WhatsAppFields({
    super.key,
    required this.controller,
    this.required = true,
    this.hasSavedToken = false,
  });
  final BusinessSetupController controller;
  final bool required;

  /// A token is already stored; leaving the field empty keeps it.
  final bool hasSavedToken;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: EdgeInsets.symmetric(vertical: 24.h),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'WHATSAPP INTEGRATION',
                style: TextStyle(
                  fontSize: 11.sp,
                  letterSpacing: .6,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF7C7D91),
                ),
              ),
            ),
            Text(
              '◉ Meta Cloud API',
              style: TextStyle(
                fontSize: 11.sp,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      const SetupNotice(
        title: '',
        message:
            'Locate these credentials inside your Meta for Developers Dashboard under WhatsApp > API Setup.',
      ),
      SizedBox(height: 16.h),
      SetupField(
        label: required ? 'WhatsApp WABA ID *' : 'WhatsApp WABA ID',
        required: required,
        controller: controller.field('wabaId'),
        hint: 'e.g. 109283746152431',
        keyboardType: TextInputType.number,
        icon: Icons.badge_outlined,
      ),
      SetupField(
        label: required
            ? 'WhatsApp Phone Number ID *'
            : 'WhatsApp Phone Number ID',
        required: required,
        controller: controller.field('whatsappPhoneId'),
        hint: 'e.g. 102938475610293',
        keyboardType: TextInputType.number,
        icon: Icons.phone_android,
      ),
      SetupField(
        label: required && !hasSavedToken
            ? 'WhatsApp Access Token *'
            : 'WhatsApp Access Token',
        required: required && !hasSavedToken,
        controller: controller.field('accessToken'),
        hint: hasSavedToken
            ? 'Saved. Leave empty to keep it.'
            : 'system-user-permanent-access-token',
        secret: true,
        icon: Icons.key,
      ),
      Text(
        'Use a System User Permanent Token to prevent recurring token expiration.',
        style: TextStyle(
          fontSize: 12.sp,
          height: 1.4,
          color: const Color(0xFF7C7D91),
        ),
      ),
    ],
  );
}
