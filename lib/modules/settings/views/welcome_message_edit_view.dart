import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../shared/widgets/setup_form.dart';
import '../../../shared/widgets/app_button.dart';
import '../controllers/auto_capture_controller.dart';

class WelcomeMessageEditView extends StatefulWidget {
  const WelcomeMessageEditView({super.key});
  @override
  State<WelcomeMessageEditView> createState() => _WelcomeMessageEditViewState();
}

class _WelcomeMessageEditViewState extends State<WelcomeMessageEditView> {
  late final AutoCaptureController _controller;
  @override
  void initState() {
    super.initState();
    _controller = Get.find<AutoCaptureController>();
    _controller.initializeWelcomeMessage();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: setupAppBar(context, 'Welcome Message'),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(26.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Preview',
              style: TextStyle(fontSize: 16.sp, color: const Color(0xFF64748B)),
            ),
            SizedBox(height: 14.h),
            Center(
              child: Container(
                width: 280.w,
                padding: EdgeInsets.all(12.r),
                decoration: BoxDecoration(
                  color: const Color(0xFF181818),
                  borderRadius: BorderRadius.circular(14.r),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 18,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: EdgeInsets.all(10.r),
                      decoration: BoxDecoration(
                        color: const Color(0xFF303030),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Obx(
                            () => Text(
                              'Chesera ${_controller.cheseraNumber.value}',
                              style: TextStyle(
                                fontSize: 10.sp,
                                color: Colors.white38,
                              ),
                            ),
                          ),
                          SizedBox(height: 6.h),
                          Obx(
                            () => Text(
                              _controller.tempMessageText.value,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.sp,
                                color: Colors.white,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      'Delivered',
                      style: TextStyle(fontSize: 9.sp, color: Colors.white38),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 50.h),
            Text(
              'Tone',
              style: TextStyle(fontSize: 16.sp, color: const Color(0xFF64748B)),
            ),
            SizedBox(height: 12.h),
            Obx(
              () => Row(
                children: ['Professional', 'Friendly', 'Casual'].map((tone) {
                  final selected = _controller.currentTone.value == tone;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: tone == 'Casual' ? 0 : 8.w,
                      ),
                      child: InkWell(
                        onTap: () => _controller.setTone(tone),
                        borderRadius: BorderRadius.circular(30.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(vertical: 10.h),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFFEFF6FF)
                                : const Color(0xFFF8F9FC),
                            borderRadius: BorderRadius.circular(30.r),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : const Color(0xFFEBEDF0),
                            ),
                          ),
                          child: Text(
                            tone,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.sp,
                              color: selected
                                  ? AppColors.primary
                                  : const Color(0xFF949CA9),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            SizedBox(height: 48.h),
            Obx(
              () => AppButton(
                text: 'Save Template',
                isLoading: _controller.isSaving.value,
                onPressed: () async {
                  if (await _controller.saveWelcomeMessage() &&
                      context.mounted) {
                    context.pop();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
