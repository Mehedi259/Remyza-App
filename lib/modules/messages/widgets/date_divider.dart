import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Centered day heading between chat messages ("Today", "Yesterday", ...).
class DateDivider extends StatelessWidget {
  final String label;
  const DateDivider({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 12.h),
      child: Center(
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
          decoration: ShapeDecoration(
            color: const Color(0xFFF1F5F9),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20.r),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: const Color(0xFF94A3B8),
              fontSize: 12.sp,
              fontFamily: 'Inter',
            ),
          ),
        ),
      ),
    );
  }
}

/// True when [index] starts a new day in [dates] (so a divider goes above it).
bool startsNewDay(List<DateTime?> dates, int index) {
  final current = dates[index];
  if (current == null) return index == 0;
  if (index == 0) return true;
  final prev = dates[index - 1];
  return prev == null ||
      prev.year != current.year ||
      prev.month != current.month ||
      prev.day != current.day;
}
