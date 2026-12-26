import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:country_picker/country_picker.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_auth_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/setup_form.dart';
import '../controllers/verification_controller.dart';
import '../widgets/terms_consent.dart';

class PersonalInfoView extends StatefulWidget {
  const PersonalInfoView({super.key});
  @override
  State<PersonalInfoView> createState() => _PersonalInfoViewState();
}

class _PersonalInfoViewState extends State<PersonalInfoView> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final key in ['first', 'last', 'email', 'phone', 'city', 'country'])
      key: TextEditingController(),
  };
  // The product launches in the US; the Country picker keeps this in step.
  String _dialCode = '+1';
  bool _consent = false, _saving = false;
  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _next() async {
    if (_saving || !_form.currentState!.validate() || !_consent) return;
    setState(() => _saving = true);
    try {
      final phone = Validators.toE164(_dialCode, _fields['phone']!.text);
      final request = SignupRequest(
        fullName:
            '${_fields['first']!.text.trim()} ${_fields['last']!.text.trim()}'
                .trim(),
        email: _fields['email']!.text.trim(),
        phoneNumber: phone,
        city: _fields['city']!.text.trim(),
        country: _fields['country']!.text.trim(),
        countryCode: _dialCode,
      );
      final masked = await Get.find<IAuthRepository>().signup(request);
      if (mounted) {
        context.push(
          AppRoutes.verification,
          extra: VerificationArgs.register(
            signup: request,
            maskedEmail: masked,
          ),
        );
      }
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (_) {
      SnackbarHelper.showError('Unable to continue. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 24.h),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go(AppRoutes.login),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.05),
                  ),
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 18.r,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Center(
                child: Text(
                  'Personal Info',
                  style: TextStyle(
                    fontSize: 24.sp,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              SizedBox(height: 14.h),
              Center(
                child: Text(
                  'Give all the necessary info as per requirement',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              SizedBox(height: 32.h),
              SetupField(
                plain: true,
                label: 'First Name',
                hint: 'First Name',
                controller: _fields['first']!,
              ),
              SetupField(
                plain: true,
                label: 'Last Name',
                hint: 'Last Name',
                controller: _fields['last']!,
              ),
              SetupField(
                plain: true,
                label: 'Email',
                hint: 'Enter your email address',
                controller: _fields['email']!,
                keyboardType: TextInputType.emailAddress,
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 27.h, right: 8.w),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFF009DFF),
                        foregroundColor: Colors.white,
                        minimumSize: Size(64.w, 46.h),
                      ),
                      onPressed: () => showCountryPicker(
                        context: context,
                        showPhoneCode: true,
                        onSelect: (country) => setState(() {
                          _dialCode = '+${country.phoneCode}';
                          _fields['country']!.text = country.name;
                        }),
                      ),
                      child: Text(_dialCode),
                    ),
                  ),
                  Expanded(
                    child: SetupField(
                      plain: true,
                      label: 'Phone Number',
                      hint: '(555) 123-4567',
                      controller: _fields['phone']!,
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SetupField(
                      plain: true,
                      label: 'City',
                      hint: 'Enter City',
                      controller: _fields['city']!,
                    ),
                  ),
                  SizedBox(width: 14.w),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => showCountryPicker(
                        context: context,
                        onSelect: (country) => setState(() {
                          _fields['country']!.text = country.name;
                          _dialCode = '+${country.phoneCode}';
                        }),
                      ),
                      child: AbsorbPointer(
                        child: SetupField(
                          plain: true,
                          label: 'Country',
                          hint: 'Select Country',
                          controller: _fields['country']!,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 4.h),
              TermsConsent(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v),
              ),
              SizedBox(height: 28.h),
              AppButton(
                text: 'Next  →',
                isLoading: _saving,
                onPressed: _consent ? _next : null,
              ),
              Center(
                child: TextButton(
                  onPressed: () => context.go(AppRoutes.login),
                  child: const Text('Already have an account? Sign in'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
