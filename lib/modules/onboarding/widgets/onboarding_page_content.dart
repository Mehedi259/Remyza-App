import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/constants/app_colors.dart';
import 'onboarding_content_model.dart';

class OnboardingPageContent extends StatelessWidget {
  final OnboardingContentModel pageData;
  const OnboardingPageContent({super.key, required this.pageData});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(height: 30.h),
      Expanded(
        flex: 7,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20.w),
          child: Image.asset(pageData.imagePath, fit: BoxFit.contain),
        ),
      ),
      SizedBox(height: 20.h),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 20.w),
        child: Column(
          children: [
            Text(
              pageData.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 24.sp,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
            SizedBox(height: 12.h),
            Text(
              pageData.description,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16.sp,
                fontWeight: FontWeight.w400,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
      const Spacer(flex: 2),
    ],
  );
}
