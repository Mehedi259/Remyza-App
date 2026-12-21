import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_auth_repository.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/services/iap_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../shared/widgets/setup_form.dart';
import '../../../shared/widgets/app_button.dart';

class DeleteAccountView extends StatefulWidget {
  const DeleteAccountView({super.key});
  @override
  State<DeleteAccountView> createState() => _DeleteAccountViewState();
}

class _DeleteAccountViewState extends State<DeleteAccountView> {
  final _confirmation = TextEditingController();
  bool _deleting = false;

  Future<void> _delete() async {
    setState(() => _deleting = true);
    try {
      await Get.find<IAuthRepository>().deleteAccount();
      Get.find<SessionService>().onSessionEnded();
      SnackbarHelper.showSuccess('Your account has been deleted.');
      if (mounted) context.go(AppRoutes.login);
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: setupAppBar(context, 'Delete Account'),
    body: SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 16.h),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 38.r,
                        backgroundColor: const Color(0xFFFFF2F4),
                        child: Text(
                          '!',
                          style: TextStyle(
                            fontSize: 36.sp,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 18.h),
                    Center(
                      child: Text(
                        'This cannot be undone',
                        style: TextStyle(
                          fontSize: 20.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      'Permanently deleting your account will remove all your data from our servers. This action is irreversible.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: const Color(0xFF949CA9),
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 18.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(14.r),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3F5),
                        border: Border.all(color: const Color(0xFFFADCE1)),
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'You will lose:',
                            style: TextStyle(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFEF4444),
                            ),
                          ),
                          for (final item in [
                            'All contacts and leads',
                            'All conversations and SMS history',
                            'AI settings and history',
                            'Dedicated SMS number',
                            'Billing history and invoices',
                            'Your unused leads, including purchased extra leads, will be permanently lost',
                          ])
                            Padding(
                              padding: EdgeInsets.only(top: 12.h),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.cancel,
                                    size: 14.r,
                                    color: const Color(0xFFF8C5CC),
                                  ),
                                  SizedBox(width: 10.w),
                                  Expanded(
                                    child: Text(
                                      item,
                                      style: TextStyle(
                                        fontSize: 13.sp,
                                        color: const Color(0xFFDA5B67),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    _SubscriptionWarning(),
                    SizedBox(height: 18.h),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Type '),
                          TextSpan(
                            text: 'DELETE',
                            style: TextStyle(
                              color: const Color(0xFFEF4444),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const TextSpan(text: ' to confirm'),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    TextField(
                      controller: _confirmation,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'DELETE',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: const BorderSide(
                            color: Color(0xFFE5E7EB),
                          ),
                        ),
                      ),
                      autocorrect: false,
                    ),
                  ],
                ),
              ),
            ),
            AppButton(
              text: 'Permanently Delete Account',
              backgroundColor: const Color(0xFFEF4444),
              isLoading: _deleting,
              onPressed: _confirmation.text == 'DELETE' ? _delete : null,
            ),
            SizedBox(height: 12.h),
            SizedBox(
              width: double.infinity,
              height: 48.h,
              child: OutlinedButton(
                onPressed: () => context.pop(),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  foregroundColor: const Color(0xFF949CA9),
                ),
                child: const Text('Keep My Account'),
              ),
            ),
            SizedBox(height: 8.h),
          ],
        ),
      ),
    ),
  );
}

/// Deleting the account does not cancel a store subscription (Apple 5.1.1(v),
/// Google): tell the user and link to the store's subscription settings.
class _SubscriptionWarning extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<CreditsService>()) return const SizedBox.shrink();
    final credits = Get.find<CreditsService>();
    return Obx(() {
      final sub = credits.subscription.value;
      if (sub == null || !sub.isEntitled || !sub.willRenew) {
        return const SizedBox.shrink();
      }
      return Container(
        width: double.infinity,
        margin: EdgeInsets.only(top: 18.h),
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          border: Border.all(color: const Color(0xFFFED7AA)),
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Deleting your account does '),
                  const TextSpan(
                    text: 'not',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(
                    text:
                        ' cancel your ${sub.storeName} subscription — cancel it first.',
                  ),
                ],
              ),
              style: TextStyle(
                fontSize: 13.sp,
                color: const Color(0xFFB45309),
                height: 1.5,
              ),
            ),
            SizedBox(height: 8.h),
            OutlinedButton(
              onPressed: () => Get.find<IapService>().openManageSubscription(),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB45309),
                side: const BorderSide(color: Color(0xFFB45309)),
              ),
              child: const Text('Manage subscription'),
            ),
          ],
        ),
      );
    });
  }
}
