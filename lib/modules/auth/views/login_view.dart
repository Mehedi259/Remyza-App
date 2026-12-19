import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_auth_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_button.dart';
import '../controllers/verification_controller.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key});
  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _email = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _sending = false;
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() => _sending = true);
    // Keep the original email: the masked one from the API is display-only.
    final email = _email.text.trim();
    try {
      final masked = await Get.find<IAuthRepository>().sendLoginOtp(email);
      if (!mounted) return;
      context.push(
        AppRoutes.verification,
        extra: VerificationArgs.login(email: email, maskedEmail: masked),
      );
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (_) {
      SnackbarHelper.showError('Unable to send code. Please try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 16.h),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 64.h),
                      Text(
                        'Welcome Back !',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 24.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        'Sign in with your registered email',
                        style: TextStyle(
                          color: const Color(0xFF949CA9),
                          fontSize: 14.sp,
                        ),
                      ),
                      SizedBox(height: 32.h),
                      _emailField(),
                      SizedBox(height: 12.h),
                      Text(
                        "We'll email you a 6 digit sign-in code.",
                        style: TextStyle(
                          color: const Color(0xFF949CA9),
                          fontSize: 12.sp,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => context.push(AppRoutes.personalInfo),
              child: const Text('New here? Create account'),
            ),
            AppButton(
              text: 'Send Otp',
              isLoading: _sending,
              onPressed: _sending ? null : _send,
            ),
            SizedBox(height: 12.h),
          ],
        ),
      ),
    ),
  );

  Widget _emailField() => TextFormField(
    controller: _email,
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.email],
    autocorrect: false,
    textInputAction: TextInputAction.done,
    onFieldSubmitted: (_) => _send(),
    decoration: InputDecoration(
      labelText: 'Email',
      hintText: 'you@example.com',
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r)),
      contentPadding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 14.h),
    ),
    validator: (v) =>
        Validators.isEmail(v ?? '') ? null : 'Enter a valid email address',
  );
}
