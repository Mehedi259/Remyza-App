import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_routes.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/interfaces/i_auth_repository.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/utils/snackbar_helper.dart';

/// What the OTP screen is verifying. Registration verifies the phone by SMS;
/// login verifies the registered email.
class VerificationArgs {
  final String? phoneNumber;
  final String? email;
  final String? maskedEmail;

  /// Registration form, resubmitted to resend the SMS code.
  final SignupRequest? signup;

  const VerificationArgs.register({
    required String this.phoneNumber,
    this.signup,
  }) : email = null,
       maskedEmail = null;

  const VerificationArgs.login({required String this.email, this.maskedEmail})
    : phoneNumber = null,
      signup = null;

  bool get isLogin => email != null && email!.isNotEmpty;

  /// Where the code was sent, for display.
  String get destination => isLogin
      ? (maskedEmail?.isNotEmpty == true ? maskedEmail! : email!)
      : (phoneNumber ?? '');
}

class VerificationController extends GetxController {
  final IAuthRepository _authRepository;

  VerificationController(this._authRepository);
  // ─── OTP Text Controllers ──────────────────────────────────────────────────
  final TextEditingController otp1Controller = TextEditingController();
  final TextEditingController otp2Controller = TextEditingController();
  final TextEditingController otp3Controller = TextEditingController();
  final TextEditingController otp4Controller = TextEditingController();
  final TextEditingController otp5Controller = TextEditingController();
  final TextEditingController otp6Controller = TextEditingController();

  // ─── Focus Nodes ──────────────────────────────────────────────────────────
  final FocusNode otp1FocusNode = FocusNode();
  final FocusNode otp2FocusNode = FocusNode();
  final FocusNode otp3FocusNode = FocusNode();
  final FocusNode otp4FocusNode = FocusNode();
  final FocusNode otp5FocusNode = FocusNode();
  final FocusNode otp6FocusNode = FocusNode();

  // ─── Observable OTP digits ────────────────────────────────────────────────
  final RxString otp1 = ''.obs;
  final RxString otp2 = ''.obs;
  final RxString otp3 = ''.obs;
  final RxString otp4 = ''.obs;
  final RxString otp5 = ''.obs;
  final RxString otp6 = ''.obs;

  // ─── Observable State ─────────────────────────────────────────────────────
  final RxBool isLoading = false.obs;
  final RxString phoneNumber = ''.obs;
  final RxString email = ''.obs;
  final RxBool isLogin = false.obs;
  SignupRequest? _signup;
  final RxInt remainingSeconds = 60.obs;
  final RxBool canResend = false.obs;
  Timer? _timer;

  // ─── Form ─────────────────────────────────────────────────────────────────
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  // ─── Public Getters ───────────────────────────────────────────────────────
  String get fullOtp =>
      '${otp1.value}${otp2.value}${otp3.value}${otp4.value}${otp5.value}${otp6.value}';
  String get timerText {
    final m = (remainingSeconds.value ~/ 60).toString().padLeft(1, '0');
    final s = (remainingSeconds.value % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // ─── Lifecycle ────────────────────────────────────────────────────────────

  @override
  void onInit() {
    super.onInit();
    _startTimer();
  }

  @override
  void onClose() {
    _stopTimer();
    otp1Controller.dispose();
    otp2Controller.dispose();
    otp3Controller.dispose();
    otp4Controller.dispose();
    otp5Controller.dispose();
    otp6Controller.dispose();
    otp1FocusNode.dispose();
    otp2FocusNode.dispose();
    otp3FocusNode.dispose();
    otp4FocusNode.dispose();
    otp5FocusNode.dispose();
    otp6FocusNode.dispose();
    super.onClose();
  }

  // ─── Public API ───────────────────────────────────────────────────────────

  /// Configures the screen for registration (phone) or login (email).
  void configure(VerificationArgs args) {
    isLogin.value = args.isLogin;
    phoneNumber.value = args.isLogin ? '' : (args.phoneNumber ?? '');
    email.value = args.isLogin ? args.email! : '';
    _signup = args.signup;
  }

  /// Handles single OTP field change — auto-moves focus
  void onOtpChanged(String value, int index, BuildContext context) {
    _updateOtpValue(value, index);
    if (value.isNotEmpty && index < 6) _focusNext(index);
    if (value.isEmpty && index > 1) _focusPrev(index);
  }

  /// Pastes OTP from clipboard
  Future<void> handlePasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final digits = (data?.text ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length >= 6) {
        _fillAllOtpFields(digits.substring(0, 6));
        otp6FocusNode.requestFocus();
      }
    } catch (_) {
      debugPrint('Failed to paste code');
    }
  }

  /// Verifies OTP and routes to business setup when no profile exists yet.
  Future<void> verifyCode(BuildContext context) async {
    if (isLoading.value) return;
    final otp = fullOtp;
    if (otp.length < 6) {
      SnackbarHelper.showError('Please enter all 6 digits.');
      return;
    }

    isLoading.value = true;
    try {
      final result = isLogin.value
          ? await _authRepository.verifyOtp(email: email.value, otp: otp)
          : await _authRepository.verifyOtp(
              phoneNumber: phoneNumber.value,
              otp: otp,
            );
      Get.find<SessionService>().setUser(result.user);
      if (context.mounted) {
        context.go(
          result.businessProfileExists
              ? AppRoutes.home
              : AppRoutes.businessSetup,
        );
      }
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (e) {
      SnackbarHelper.showError('Verification failed. Please try again.');
    } finally {
      isLoading.value = false;
    }
  }

  /// Resends OTP
  Future<void> resendCode() async {
    if (!canResend.value || isLoading.value) return;

    isLoading.value = true;
    try {
      if (isLogin.value) {
        await _authRepository.sendLoginOtp(email.value);
      } else {
        final signup = _signup;
        if (signup == null) {
          SnackbarHelper.showError(
            'Please go back and submit your details again to get a new code.',
          );
          return;
        }
        await _authRepository.signup(signup);
      }
      _clearAllFields();
      _startTimer();
      otp1FocusNode.requestFocus();
      SnackbarHelper.showSuccess(
        isLogin.value
            ? 'A new code was sent to your email.'
            : 'A new code was sent by SMS.',
      );
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } catch (e) {
      SnackbarHelper.showError('Failed to resend OTP.');
    } finally {
      isLoading.value = false;
    }
  }

  // ─── Private Helpers ──────────────────────────────────────────────────────

  void _updateOtpValue(String value, int index) {
    switch (index) {
      case 1:
        otp1.value = value;
        break;
      case 2:
        otp2.value = value;
        break;
      case 3:
        otp3.value = value;
        break;
      case 4:
        otp4.value = value;
        break;
      case 5:
        otp5.value = value;
        break;
      case 6:
        otp6.value = value;
        break;
    }
  }

  void _focusNext(int i) {
    switch (i) {
      case 1:
        otp2FocusNode.requestFocus();
        break;
      case 2:
        otp3FocusNode.requestFocus();
        break;
      case 3:
        otp4FocusNode.requestFocus();
        break;
      case 4:
        otp5FocusNode.requestFocus();
        break;
      case 5:
        otp6FocusNode.requestFocus();
        break;
    }
  }

  void _focusPrev(int i) {
    switch (i) {
      case 2:
        otp1FocusNode.requestFocus();
        break;
      case 3:
        otp2FocusNode.requestFocus();
        break;
      case 4:
        otp3FocusNode.requestFocus();
        break;
      case 5:
        otp4FocusNode.requestFocus();
        break;
      case 6:
        otp5FocusNode.requestFocus();
        break;
    }
  }

  void _fillAllOtpFields(String digits) {
    final controllers = [
      otp1Controller,
      otp2Controller,
      otp3Controller,
      otp4Controller,
      otp5Controller,
      otp6Controller,
    ];
    final observables = [otp1, otp2, otp3, otp4, otp5, otp6];
    for (int i = 0; i < 6; i++) {
      controllers[i].text = digits[i];
      observables[i].value = digits[i];
    }
  }

  void _clearAllFields() {
    for (final c in [
      otp1Controller,
      otp2Controller,
      otp3Controller,
      otp4Controller,
      otp5Controller,
      otp6Controller,
    ]) {
      c.clear();
    }
    for (final o in [otp1, otp2, otp3, otp4, otp5, otp6]) {
      o.value = '';
    }
  }

  void _startTimer() {
    remainingSeconds.value = 60;
    canResend.value = false;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (remainingSeconds.value > 0) {
        remainingSeconds.value--;
      } else {
        canResend.value = true;
        t.cancel();
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }
}
