import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Small non-blocking chip that pops in when a pipeline step completes.
class StepDonePop extends StatelessWidget {
  const StepDonePop({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
    decoration: BoxDecoration(
      color: const Color(0xFF7C3AED),
      borderRadius: BorderRadius.circular(999),
      boxShadow: const [
        BoxShadow(
          color: Color(0x337C3AED),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.check_circle_rounded, color: Colors.white, size: 16.r),
        SizedBox(width: 6.w),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Inter',
            color: Colors.white,
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// Shows a bouncing success dialog that closes itself after [hold].
Future<void> showSimulationSuccess(
  BuildContext context, {
  Duration hold = const Duration(milliseconds: 1600),
}) {
  var closed = false;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 350),
    transitionBuilder: (context, animation, _, child) => ScaleTransition(
      scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: animation, child: child),
    ),
    pageBuilder: (dialogContext, _, _) {
      Future.delayed(hold, () {
        if (!closed && dialogContext.mounted) {
          closed = true;
          Navigator.of(dialogContext).pop();
        }
      });
      return const _SuccessCard();
    },
  );
}

class _SuccessCard extends StatelessWidget {
  const _SuccessCard();

  @override
  Widget build(BuildContext context) => Center(
    child: Material(
      color: Colors.transparent,
      child: Container(
        width: 260.w,
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 24.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20.r),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (context, t, child) =>
                  Transform.scale(scale: t, child: child),
              child: Container(
                width: 64.r,
                height: 64.r,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF22C55E),
                ),
                child: Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 36.r,
                ),
              ),
            ),
            SizedBox(height: 16.h),
            Text(
              'That\'s how auto-capture works',
              style: TextStyle(
                fontFamily: 'Inter',
                color: const Color(0xFF0F172A),
                fontSize: 16.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              'This was a preview with a sample message. Real texts to your Chesera number are captured the same way.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                color: const Color(0xFF64748B),
                fontSize: 12.sp,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
