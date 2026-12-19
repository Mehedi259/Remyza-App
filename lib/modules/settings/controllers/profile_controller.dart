import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:country_picker/country_picker.dart';

import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/interfaces/i_settings_repository.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../data/models/user_model.dart';
import 'package:remyza/core/utils/dial_codes.dart';

class ProfileController extends GetxController {
  final ISettingsRepository _repository = Get.find<ISettingsRepository>();

  final fullNameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final timeZoneController = TextEditingController();

  final Rx<File?> profileImage = Rx<File?>(null);
  final RxnString profilePictureUrl = RxnString();
  final Rx<Country> selectedCountry = Country.parse('US').obs;
  final RxBool isSaving = false.obs;
  final Rxn<DateTime> createdAt = Rxn<DateTime>();

  final ImagePicker _picker = ImagePicker();

  /// Common IANA zones; the backend rejects anything that is not IANA.
  static const List<String> timeZones = [
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Phoenix',
    'America/Los_Angeles',
    'America/Anchorage',
    'Pacific/Honolulu',
    'America/Toronto',
    'America/Vancouver',
    'Europe/London',
    'Europe/Berlin',
    'Europe/Paris',
    'Asia/Dubai',
    'Asia/Kolkata',
    'Asia/Dhaka',
    'Asia/Singapore',
    'Australia/Sydney',
    'UTC',
  ];

  @override
  void onInit() {
    super.onInit();
    final cached = Get.find<SessionService>().user.value;
    if (cached != null) _apply(cached);
    loadProfile();
  }

  Future<void> loadProfile() async {
    try {
      final user = await _repository.getMe();
      Get.find<SessionService>().setUser(user);
      _apply(user);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    }
  }

  void _apply(UserModel user) {
    fullNameController.text = user.fullName;
    emailController.text = user.email;
    timeZoneController.text = user.timezone;
    profilePictureUrl.value = user.profilePicture;

    final country = _countryFor(user);
    if (country != null) selectedCountry.value = country;
    createdAt.value = user.createdAt;
    final prefix = '+${selectedCountry.value.phoneCode}';
    phoneController.text = user.phoneNumber.startsWith(prefix)
        ? user.phoneNumber.substring(prefix.length)
        : user.phoneNumber;
  }

  /// The user's country: their saved country when it matches the dial code,
  /// otherwise the main country for that code (+1 → US, +44 → GB).
  static Country? _countryFor(UserModel user) {
    final code = user.countryCode.replaceAll('+', '');
    if (code.isEmpty) return null;
    Country? saved;
    try {
      saved = user.country.isEmpty
          ? null
          : CountryParser.tryParse(user.country);
    } catch (_) {}
    if (saved != null && saved.phoneCode == code) return saved;
    final iso = pickerSelectionForDialCode('+$code');
    try {
      return iso.startsWith('+')
          ? CountryParser.tryParsePhoneCode(code)
          : CountryParser.tryParseCountryCode(iso);
    } catch (_) {
      // Several countries share this code; keep the current selection.
      return null;
    }
  }

  void pickImage(ImageSource source) async {
    final XFile? pickedFile = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (pickedFile != null) {
      profileImage.value = File(pickedFile.path);
    }
  }

  void pickTimeZone(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final zone in timeZones)
              ListTile(
                title: Text(zone),
                trailing: timeZoneController.text == zone
                    ? const Icon(Icons.check, color: Color(0xFF2563EB))
                    : null,
                onTap: () {
                  timeZoneController.text = zone;
                  Navigator.of(sheetContext).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> saveProfile() async {
    final name = fullNameController.text.trim();
    if (name.isEmpty) {
      SnackbarHelper.showError('Please enter your full name.');
      return;
    }
    if (isSaving.value) return;
    try {
      isSaving.value = true;
      final user = await _repository.updateMe({
        'full_name': name,
        'timezone': timeZoneController.text.trim(),
      }, profilePicture: profileImage.value);
      Get.find<SessionService>().setUser(user);
      profileImage.value = null;
      _apply(user);
      SnackbarHelper.showSuccess('Profile updated successfully!');
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      isSaving.value = false;
    }
  }

  @override
  void onClose() {
    fullNameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    timeZoneController.dispose();
    super.onClose();
  }
}
