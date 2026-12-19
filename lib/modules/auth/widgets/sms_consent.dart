import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_colors.dart';

class SmsConsent extends StatelessWidget {
  const SmsConsent({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 26.w,
        height: 28.h,
        child: Checkbox(
          value: value,
          onChanged: (v) => onChanged(v ?? false),
          activeColor: AppColors.primary,
          side: const BorderSide(color: Color(0xFFDDE1E7)),
        ),
      ),
      SizedBox(width: 8.w),
      Expanded(
        child: Text.rich(
          TextSpan(
            children: [
              const TextSpan(
                text:
                    'By continuing, you agree to receive SMS/RCS messages from Chesera for account verification and login security. Msg and data rates may apply. Msg frequency varies. Reply HELP for help or STOP to opt out. View our ',
              ),
              WidgetSpan(
                child: InkWell(
                  onTap: () => context.push(AppRoutes.privacyPolicy),
                  child: Text(
                    'Privacy Policy',
                    style: TextStyle(color: AppColors.primary, fontSize: 11.sp),
                  ),
                ),
              ),
              const TextSpan(text: ' and '),
              WidgetSpan(
                child: InkWell(
                  onTap: () => context.push(AppRoutes.termsOfService),
                  child: Text(
                    'Terms.',
                    style: TextStyle(color: AppColors.primary, fontSize: 11.sp),
                  ),
                ),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: 11.sp,
            color: const Color(0xFF64748B),
            height: 1.5,
          ),
        ),
      ),
    ],
  );
}
