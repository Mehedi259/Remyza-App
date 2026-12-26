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

/// What the OTP screen is verifying. The code always goes to the email.
class VerificationArgs {
  final String email;
  final String? maskedEmail;

  /// Registration form, resubmitted to resend the code. Null for login.
  final SignupRequest? signup;

  VerificationArgs.register({
    required SignupRequest this.signup,
    this.maskedEmail,
  }) : email = signup.email;

  const VerificationArgs.login({required this.email, this.maskedEmail})
    : signup = null;

  bool get isLogin => signup == null;

  /// Where the code was sent, for display.
  String get destination =>
      maskedEmail?.isNotEmpty == true ? maskedEmail! : email;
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

  /// Configures the screen for registration or login.
  void configure(VerificationArgs args) {
    isLogin.value = args.isLogin;
    email.value = args.email;
    _signup = args.signup;
  }

  /// Handles single OTP field change: moves focus, and verifies once the last
  /// missing digit is in.
  void onOtpChanged(String value, int index, BuildContext context) {
    // Fast typing, paste and iOS autofill can put several digits in one field.
    if (value.length > 1) {
      index = _spreadDigits(value, index);
    } else {
      _updateOtpValue(value, index);
    }
    if (value.isNotEmpty && fullOtp.length == 6) {
      FocusScope.of(context).unfocus();
      verifyCode(context);
      return;
    }
    if (value.isNotEmpty && index < 6) _focusNext(index);
    if (value.isEmpty && index > 1) _focusPrev(index);
  }

  /// Pastes OTP from clipboard and verifies it
  Future<void> handlePasteFromClipboard(BuildContext context) async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final digits = (data?.text ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length >= 6) {
        _spreadDigits(digits.substring(0, 6), 1);
        if (!context.mounted) return;
        FocusScope.of(context).unfocus();
        await verifyCode(context);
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
      final result = await _authRepository.verifyOtp(
        email: email.value,
        otp: otp,
        isSignup: !isLogin.value,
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
      // A rejected code is useless: start over so the next one auto-submits.
      if (e.statusCode == 400) {
        _clearAllFields();
        otp1FocusNode.requestFocus();
      }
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
      final signup = _signup;
      if (signup == null) {
        await _authRepository.sendLoginOtp(email.value);
      } else {
        await _authRepository.signup(signup);
      }
      _clearAllFields();
      _startTimer();
      otp1FocusNode.requestFocus();
      SnackbarHelper.showSuccess('A new code was sent to your email.');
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

  /// Writes [digits] into the fields from [index] on (a whole code always
  /// starts at the first field) and returns the last field written.
  int _spreadDigits(String digits, int index) {
    final start = digits.length >= 6 ? 1 : index;
    var last = start;
    for (var i = 0; i < digits.length && start + i <= 6; i++) {
      last = start + i;
      _otpControllers[last - 1].text = digits[i];
      _updateOtpValue(digits[i], last);
    }
    return last;
  }

  List<TextEditingController> get _otpControllers => [
    otp1Controller,
    otp2Controller,
    otp3Controller,
    otp4Controller,
    otp5Controller,
    otp6Controller,
  ];

  void _clearAllFields() {
    for (final c in _otpControllers) {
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
