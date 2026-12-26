import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';
import '../controllers/verification_controller.dart';

class VerificationView extends StatefulWidget {
  final VerificationArgs args;

  const VerificationView({super.key, required this.args});

  @override
  State<VerificationView> createState() => _VerificationViewState();
}

class _VerificationViewState extends State<VerificationView> {
  late final VerificationController controller;
  VerificationArgs get args => widget.args;
  @override
  void initState() {
    super.initState();
    controller = Get.find<VerificationController>()..configure(args);
  }

  @override
  void dispose() {
    Get.delete<VerificationController>(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      // Tapping outside the code fields closes the keyboard.
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 14.h),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Back Button Row
                        Align(
                          alignment: Alignment.centerLeft,
                          child: GestureDetector(
                            onTap: () => context.pop(),
                            child: Container(
                              width: 32.r,
                              height: 32.r,
                              decoration: ShapeDecoration(
                                color: Colors.black.withValues(alpha: 0.05),
                                shape: const CircleBorder(),
                              ),
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 14.r,
                                color: const Color(0xFF021649),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 24.h),

                        Text(
                          args.isLogin
                              ? 'Check your Email'
                              : 'Verify your Email',
                          style: TextStyle(
                            fontSize: 24.sp,
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                            height: 1.33,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          'Please enter the 6 digit code we sent to your email ${args.destination}. It can take a minute, so check your spam folder too.',
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontFamily: 'Inter',
                            color: const Color(0xFF949CA9),
                            height: 1.5,
                          ),
                        ),

                        SizedBox(height: 48.h),

                        _OtpFields(controller: controller),
                        SizedBox(height: 16.h),

                        Align(
                          alignment: Alignment.center,
                          child: GestureDetector(
                            onTap: () =>
                                controller.handlePasteFromClipboard(context),
                            child: Text(
                              'Paste Code',
                              style: TextStyle(
                                fontSize: 14.sp,
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),

                        SizedBox(height: 32.h),

                        Align(
                          alignment: Alignment.center,
                          child: Obx(
                            () => Column(
                              children: [
                                Text(
                                  "Didn't receive code?",
                                  style: TextStyle(
                                    fontSize: 14.sp,
                                    fontFamily: 'Inter',
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 8.h),
                                GestureDetector(
                                  onTap:
                                      controller.canResend.value &&
                                          !controller.isLoading.value
                                      ? () => controller.resendCode()
                                      : null,
                                  child: Text(
                                    controller.canResend.value
                                        ? 'Resend code'
                                        : 'Resend code (${controller.timerText})',
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      fontFamily: 'Inter',
                                      fontWeight: FontWeight.w500,
                                      color: controller.canResend.value
                                          ? Colors
                                                .red // Make "Resend code" red when active
                                          : const Color(0xFF949CA9),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 12.h),
                Obx(
                  () => AppButton(
                    text: 'Verify',
                    isLoading: controller.isLoading.value,
                    onPressed: () => controller.verifyCode(context),
                  ),
                ),

                SizedBox(height: 10.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OtpFields extends StatelessWidget {
  final VerificationController controller;

  const _OtpFields({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ExcludeSemantics(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              controller.codeController,
              controller.codeFocusNode,
            ]),
            builder: (context, _) {
              final code = controller.codeController.text;
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < VerificationController.codeLength; i++)
                    _CodeBox(
                      digit: i < code.length ? code[i] : '',
                      isActive:
                          controller.codeFocusNode.hasFocus && i == code.length,
                    ),
                ],
              );
            },
          ),
        ),
        // The real input: invisible, and on top of the boxes to take the taps.
        Positioned.fill(
          child: Semantics(
            label: 'Verification code',
            child: TextFormField(
              controller: controller.codeController,
              focusNode: controller.codeFocusNode,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              showCursor: false,
              enableInteractiveSelection: false,
              expands: true,
              maxLines: null,
              style: const TextStyle(color: Colors.transparent, fontSize: 1),
              decoration: const InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(
                  VerificationController.codeLength,
                ),
              ],
              onChanged: (value) => controller.onCodeChanged(value, context),
            ),
          ),
        ),
      ],
    );
  }
}

class _CodeBox extends StatelessWidget {
  final String digit;
  final bool isActive;

  const _CodeBox({required this.digit, required this.isActive});

  @override
  Widget build(BuildContext context) {
    final highlighted = digit.isNotEmpty || isActive;
    return Container(
      width: 48.w,
      height: 56.h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: highlighted ? AppColors.primary : const Color(0xFFE5E7EB),
          width: highlighted ? 1.5 : 1,
        ),
      ),
      child: Text(
        digit,
        style: TextStyle(
          fontSize: 20.sp,
          fontFamily: 'Inter',
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}
