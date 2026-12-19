import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/snackbar_helper.dart';
import 'package:remyza/core/constants/app_routes.dart';

/// Shared look for the billing screens (matches My Plan).
class BillingColors {
  BillingColors._();

  static const blue = Color(0xFF2563EB);
  static const blueSoft = Color(0xFFEFF6FF);
  static const ink = Color(0xFF0F172A);
  static const body = Color(0xFF475569);
  static const muted = Color(0xFF94A3B8);
  static const subtle = Color(0xFF64748B);
  static const green = Color(0xFF22C55E);
  static const greenSoft = Color(0xFFF0FDF4);
  static const amber = Color(0xFFB45309);
  static const amberSoft = Color(0xFFFFF7ED);
  static const red = Color(0xFFEF4444);
  static const redSoft = Color(0xFFFEF2F2);
  static const border = Color(0xFFE2E8F0);
}

TextStyle billingText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = BillingColors.body,
  double? height,
}) => TextStyle(
  color: color,
  fontSize: size.sp,
  fontFamily: 'Inter',
  fontWeight: weight,
  height: height,
);

ShapeDecoration billingCardDecoration({
  Color? borderColor,
  double radius = 16,
}) => ShapeDecoration(
  color: Colors.white,
  shape: RoundedRectangleBorder(
    side: borderColor == null
        ? BorderSide.none
        : BorderSide(width: 2.w, color: borderColor),
    borderRadius: BorderRadius.circular(radius.r),
  ),
  shadows: const [
    BoxShadow(color: Color(0x0F000000), blurRadius: 6, offset: Offset(0, 1)),
  ],
);

class BillingCard extends StatelessWidget {
  const BillingCard({
    super.key,
    required this.child,
    this.borderColor,
    this.padding,
  });

  final Widget child;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding ?? EdgeInsets.all(16.w),
    decoration: billingCardDecoration(borderColor: borderColor),
    child: child,
  );
}

PreferredSizeWidget billingAppBar(
  BuildContext context,
  String title, {
  bool close = false,
}) {
  return AppBar(
    backgroundColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: true,
    automaticallyImplyLeading: false,
    leading: Padding(
      padding: EdgeInsets.only(left: 16.w),
      child: Center(
        child: Semantics(
          button: true,
          label: close ? 'Close' : 'Back',
          child: GestureDetector(
            onTap: () =>
                context.canPop() ? context.pop() : context.go(AppRoutes.home),
            child: Container(
              width: 32.r,
              height: 32.r,
              decoration: ShapeDecoration(
                color: Colors.black.withValues(alpha: 0.05),
                shape: const CircleBorder(),
              ),
              child: Icon(
                close ? Icons.close_rounded : Icons.arrow_back_ios_new_rounded,
                size: close ? 18.r : 14.r,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    ),
    title: Text(
      title,
      style: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 18.sp,
        fontFamily: 'Nunito Sans',
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class BillingPrimaryButton extends StatelessWidget {
  const BillingPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(double.infinity, 48.h)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      ),
      textStyle: WidgetStatePropertyAll(
        billingText(15, weight: FontWeight.w700),
      ),
    );
    final child = loading
        ? SizedBox(
            width: 18.r,
            height: 18.r,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outlined ? BillingColors.blue : Colors.white,
            ),
          )
        : Text(label, textAlign: TextAlign.center);
    final onTap = loading ? null : onPressed;
    if (outlined) {
      return OutlinedButton(
        onPressed: onTap,
        style: style.copyWith(
          foregroundColor: const WidgetStatePropertyAll(BillingColors.blue),
          side: const WidgetStatePropertyAll(
            BorderSide(color: BillingColors.blue),
          ),
        ),
        child: child,
      );
    }
    return FilledButton(
      onPressed: onTap,
      style: style.copyWith(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? BillingColors.blue.withValues(alpha: 0.4)
              : BillingColors.blue,
        ),
        foregroundColor: const WidgetStatePropertyAll(Colors.white),
      ),
      child: child,
    );
  }
}

/// Small coloured pill ("Free setup", "Popular", "DEMO").
class BillingBadge extends StatelessWidget {
  const BillingBadge(
    this.text, {
    super.key,
    this.color = BillingColors.green,
    this.background = BillingColors.greenSoft,
  });

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
    decoration: ShapeDecoration(
      color: background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
    ),
    child: Text(
      text,
      style: billingText(11, weight: FontWeight.w700, color: color),
    ),
  );
}

/// Opens a public web page (Terms, Privacy, store settings) outside the app.
Future<void> openExternalUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (url.isEmpty || uri == null) {
    SnackbarHelper.showError('This link is not available right now.');
    return;
  }
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) SnackbarHelper.showError("Couldn't open the link.");
  } catch (_) {
    SnackbarHelper.showError("Couldn't open the link.");
  }
}

final _thousands = RegExp(r'(\d)(?=(\d{3})+(?!\d))');

/// `1000` → `1,000`.
String formatCredits(int value) {
  final sign = value < 0 ? '-' : '';
  return '$sign${value.abs().toString().replaceAllMapped(_thousands, (m) => '${m[1]},')}';
}
