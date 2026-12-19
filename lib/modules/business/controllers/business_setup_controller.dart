import 'dart:convert';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/interfaces/i_business_repository.dart';
import '../../../data/models/business_models.dart';

/// Non-secret setup drafts stay on this device. Access tokens are session-only.
/// On finish the form is sent to `POST /business/profile/setup/` (or
/// `PATCH /me/business-profile/` when the profile already exists).
class BusinessSetupController {
  final fields = <String, TextEditingController>{};
  final attestations = <String, bool>{};
  TextEditingController field(String key) =>
      fields.putIfAbsent(key, TextEditingController.new);

  IBusinessRepository get _repository => Get.find<IBusinessRepository>();

  List<LookupItem> businessTypes = const [];
  List<LookupItem> industries = const [];
  BusinessProfileModel? existingProfile;

  /// Countries the backend accepts (`Organization.country` choices).
  static const supportedCountries = ['US', 'CA', 'GB', 'AU', 'BD'];

  /// Local text field → backend field, sent as-is when not blank.
  static const _textFields = {
    'businessName': 'name',
    'description': 'description',
    'website': 'website',
    'businessEmail': 'email',
    'legalName': 'sentdm_legal_name',
    'taxId': 'sentdm_tax_id',
    'taxIdType': 'sentdm_tax_id_type',
    'brandStreet': 'sentdm_brand_street',
    'brandCity': 'sentdm_brand_city',
    'brandState': 'sentdm_brand_state',
    'brandPostalCode': 'sentdm_brand_postal_code',
    'representativeName': 'sentdm_authorized_rep_name',
    'representativeTitle': 'sentdm_authorized_rep_title',
    'representativeEmail': 'sentdm_authorized_rep_email',
    'representativePhone': 'sentdm_authorized_rep_phone',
    'supportEmail': 'sentdm_support_email',
    'supportPhone': 'sentdm_support_phone',
    'privacyUrl': 'sentdm_privacy_policy_url',
    'termsUrl': 'sentdm_terms_url',
    'optInUrl': 'sentdm_opt_in_url',
    'startingUrl': 'sentdm_opt_in_starting_url',
    'formUrl': 'sentdm_opt_in_form_url',
    'proofUrl': 'sentdm_opt_in_screenshot_url',
    'optInDescription': 'sentdm_opt_in_description',
    'checkboxText': 'sentdm_opt_in_checkbox_text',
    'smsDisclaimer': 'sentdm_sms_disclaimer_text',
    'useCase': 'sentdm_messaging_use_case',
    'sample1': 'sentdm_sample_message_1',
    'sample2': 'sentdm_sample_message_2',
    'sample3': 'sentdm_sample_message_3',
    'optInMessage': 'sentdm_opt_in_confirmation_message',
    'optOutMessage': 'sentdm_opt_out_confirmation_message',
    'helpMessage': 'sentdm_help_response_message',
  };

  /// Dropdown label → backend code. Sent.dm/TCR codes are not confirmed by
  /// the backend code; adjust here if the provider rejects them.
  ///
  /// Each map must be one-to-one: the backend stores only the code, and a
  /// saved profile is shown again by looking the code up, so two labels for
  /// one code would come back as the first of them.
  static const entityTypes = {
    'Private Company (LLC, Corporation, Partnership)': 'PRIVATE_PROFIT',
    'Sole Proprietorship': 'SOLE_PROPRIETOR',
    'Nonprofit': 'NON_PROFIT',
  };
  static const verticals = {
    'B2B SaaS / Enterprise Software': 'TECHNOLOGY',
    'Professional & Consumer Services / Other': 'PROFESSIONAL',
    'Real Estate': 'REAL_ESTATE',
    'Retail': 'RETAIL',
  };
  static const optInMethods = {
    'web (Web Form)': 'web',
    'Paper Form': 'physical',
    'Verbal': 'spoken',
    'Text Message': 'subscriber_initiated',
  };
  static const usUseCases = {
    'Customer Care & Appointment Reminders': 'CUSTOMER_CARE',
    'Account Notifications': 'ACCOUNT_NOTIFICATION',
    'Marketing': 'MARKETING',
    'Mixed': 'MIXED',
  };
  static const taxIdTypes = ['EIN', 'SSN'];

  /// Attestations the backend requires before Sent.dm registration, given
  /// the chosen opt-in method and US use case (mirrors
  /// `validate_sentdm_structured_opt_in`). Others stay optional.
  List<String> get requiredAttestations {
    final method = optInMethods[_text('optInMethod')];
    final useCase = usUseCases[_text('usUseCase')];
    return [
      'privacy',
      if (method == 'web' || method == 'physical') ...['optional', 'unchecked'],
      if (useCase == 'MARKETING') 'disclosed',
    ];
  }

  static const _attestationFields = {
    'privacy': 'sentdm_privacy_policy_no_mobile_sharing',
    'optional': 'sentdm_sms_consent_optional',
    'unchecked': 'sentdm_sms_checkbox_not_prefilled',
    'disclosed': 'sentdm_marketing_messages_disclosed',
    'donations': 'sentdm_donation_solicitation_disclosed',
  };

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('business_setup');
    if (raw == null) return;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    for (final entry
        in (data['fields'] as Map<String, dynamic>? ?? {}).entries) {
      if (!['accessToken', 'taxId'].contains(entry.key)) {
        field(entry.key).text = entry.value.toString();
      }
    }
    for (final entry
        in (data['attestations'] as Map<String, dynamic>? ?? {}).entries) {
      attestations[entry.key] = entry.value == true;
    }
  }

  /// Loads dropdown lookups and, when it exists, the saved business profile
  /// (server values win over the local draft).
  Future<void> loadRemote() async {
    try {
      final results = await Future.wait([
        _repository.getBusinessTypes(),
        _repository.getIndustries(),
      ]);
      businessTypes = results[0];
      industries = results[1];
    } catch (e) {
      debugPrint('Failed to load business lookups: $e');
    }
    try {
      existingProfile = await _repository.getProfile();
      if (existingProfile != null) _prefill(existingProfile!);
    } catch (e) {
      debugPrint('Failed to load business profile: $e');
    }
  }

  void _prefill(BusinessProfileModel profile) {
    void set(String key, String value) {
      if (value.isNotEmpty) field(key).text = value;
    }

    for (final e in _textFields.entries) {
      set(e.key, profile.str(e.value));
    }
    final country = profile.str('country');
    if (country.isNotEmpty) {
      set('countryCode', country);
      set('country', Country.tryParse(country)?.name ?? country);
    }
    set('businessCategory', profile.businessTypeName);
    set('industry', profile.industryName);
    set(
      'businessType',
      _labelFor(entityTypes, profile.str('sentdm_entity_type')),
    );
    set('vertical', _labelFor(verticals, profile.str('sentdm_vertical')));
    set(
      'optInMethod',
      _labelFor(optInMethods, profile.str('sentdm_opt_in_method')),
    );
    set(
      'usUseCase',
      _labelFor(usUseCases, profile.str('sentdm_messaging_use_case_us')),
    );
    final volume = profile.str('sentdm_expected_daily_volume');
    if (volume.isNotEmpty && volume != '0') set('dailyVolume', volume);
    final hours = profile.raw['business_hours'];
    if (hours is Map && hours['summary'] is String) {
      set('businessHours', hours['summary']);
    }
    set('wabaId', profile.str('sentdm_whatsapp_waba_id'));
    set('whatsappPhoneId', profile.str('sentdm_whatsapp_phone_number_id'));
    for (final e in _attestationFields.entries) {
      if (profile.flag(e.value)) attestations[e.key] = true;
    }
  }

  String _labelFor(Map<String, String> map, String code) {
    for (final e in map.entries) {
      if (e.value == code) return e.key;
    }
    return '';
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'business_setup',
      jsonEncode({
        'fields': {
          for (final e in fields.entries)
            if (!['accessToken', 'taxId'].contains(e.key))
              e.key: e.value.text.trim(),
        },
        'attestations': attestations,
      }),
    );
  }

  String _text(String key) => fields[key]?.text.trim() ?? '';

  /// Builds the backend payload from the form.
  Map<String, dynamic> buildPayload() {
    final payload = <String, dynamic>{};
    for (final e in _textFields.entries) {
      final value = _text(e.key);
      if (value.isNotEmpty) payload[e.value] = value;
    }

    final country = _text('countryCode');
    if (supportedCountries.contains(country)) payload['country'] = country;

    final category = businessTypes.firstWhereOrNull(
      (t) => t.name == _text('businessCategory'),
    );
    if (category != null) payload['business_type'] = category.id;
    final industry = industries.firstWhereOrNull(
      (t) => t.name == _text('industry'),
    );
    if (industry != null) payload['industry'] = industry.id;

    void mapped(String key, Map<String, String> codes, String backendField) {
      final code = codes[_text(key)];
      if (code != null) payload[backendField] = code;
    }

    mapped('businessType', entityTypes, 'sentdm_entity_type');
    mapped('vertical', verticals, 'sentdm_vertical');
    mapped('optInMethod', optInMethods, 'sentdm_opt_in_method');
    mapped('usUseCase', usUseCases, 'sentdm_messaging_use_case_us');

    final hours = _text('businessHours');
    // Backend stores free-form JSON; the expected shape is not defined.
    if (hours.isNotEmpty) payload['business_hours'] = {'summary': hours};

    final volume = int.tryParse(_text('dailyVolume'));
    if (volume != null) payload['sentdm_expected_daily_volume'] = volume;

    for (final e in _attestationFields.entries) {
      payload[e.value] = attestations[e.key] == true;
    }

    // WhatsApp credentials must be sent all together or not at all.
    final waba = _text('wabaId'), phoneId = _text('whatsappPhoneId');
    final token = _text('accessToken');
    if (waba.isNotEmpty && phoneId.isNotEmpty && token.isNotEmpty) {
      payload['sentdm_whatsapp_waba_id'] = waba;
      payload['sentdm_whatsapp_phone_number_id'] = phoneId;
      payload['sentdm_whatsapp_access_token'] = token;
    }
    return payload;
  }

  /// Creates the business profile, or updates it when it already exists.
  /// The logo can only be set on creation (the backend has no logo update).
  Future<void> submit({List<int>? logoBytes, String? logoFilename}) async {
    final payload = buildPayload();
    if (existingProfile != null) {
      existingProfile = await _repository.updateProfile(payload);
      return;
    }
    existingProfile = await _repository.setupProfile(
      payload,
      logoBytes: logoBytes,
      logoFilename: logoFilename,
    );
  }

  /// Form step (0-3) that owns a backend field, used to jump to an error.
  static int stepForField(String backendField) {
    const step0 = {
      'name',
      'logo',
      'country',
      'business_type',
      'industry',
      'description',
      'website',
      'email',
      'business_hours',
      'sentdm_entity_type',
    };
    const step1 = {
      'sentdm_legal_name',
      'sentdm_tax_id',
      'sentdm_tax_id_type',
      'sentdm_vertical',
      'sentdm_ein_issuing_country',
    };
    const step2 = {
      'sentdm_privacy_policy_url',
      'sentdm_terms_url',
      'sentdm_opt_in_url',
      'sentdm_opt_in_description',
      'sentdm_messaging_use_case',
      'sentdm_expected_daily_volume',
    };
    if (step0.contains(backendField)) return 0;
    if (step1.contains(backendField) ||
        backendField.startsWith('sentdm_brand_') ||
        backendField.startsWith('sentdm_authorized_rep_') ||
        backendField.startsWith('sentdm_support_')) {
      return 1;
    }
    if (step2.contains(backendField)) return 2;
    return 3;
  }

  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
  }
}
