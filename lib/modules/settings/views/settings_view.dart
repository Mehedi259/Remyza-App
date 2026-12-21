import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/services/credits_service.dart';
import '../../../core/services/iap_service.dart';
import '../../../core/services/session_service.dart';
import '../../billing/widgets/billing_ui.dart';
import '../controllers/settings_controller.dart';
import '../widgets/settings_tile.dart';

class SettingsView extends GetView<SettingsController> {
  const SettingsView({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      title: Text(
        'Settings',
        style: TextStyle(
          color: const Color(0xFF021649),
          fontSize: 18.sp,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    body: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(26.w, 8.h, 26.w, 120.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _card([
            InkWell(
              onTap: () => context.push(AppRoutes.profile),
              child: Padding(
                padding: EdgeInsets.all(12.r),
                child: Obx(() {
                  final user = controller.user.value;
                  final name = user?.fullName ?? '';
                  final picture = user?.profilePicture;
                  final contact = (user?.email.isNotEmpty ?? false)
                      ? user!.email
                      : user?.phoneNumber ?? '';
                  return Row(
                    children: [
                      Container(
                        width: 54.r,
                        height: 54.r,
                        clipBehavior: Clip.antiAlias,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
                          ),
                        ),
                        alignment: Alignment.center,
                        child: picture != null && picture.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: picture,
                                width: 54.r,
                                height: 54.r,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => _initials(name),
                              )
                            : _initials(name),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isEmpty
                                  ? (user == null ? '…' : 'Add your name')
                                  : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (contact.isNotEmpty)
                              Text(
                                contact,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  color: const Color(0xFF949CA9),
                                ),
                              ),
                            Text(
                              'Edit Profile',
                              style: TextStyle(
                                fontSize: 11.sp,
                                color: const Color(0xFF0249AA),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Color(0xFFE2E8F0)),
                    ],
                  );
                }),
              ),
            ),
          ]),
          _heading('ACCOUNT'),
          _card([
            _tile(
              context,
              Icons.credit_card,
              'My Plan',
              AppRoutes.myPlan,
              trailing: Obx(() {
                final label = controller.planLabel.value;
                final wallet = Get.find<CreditsService>().wallet.value;
                if (label == null && wallet == null) {
                  return const SizedBox.shrink();
                }
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (label != null) _badge(label, const Color(0xFF2563EB)),
                    if (wallet != null) ...[
                      SizedBox(width: 6.w),
                      _badge(
                        wallet.balance == 1
                            ? '1 lead'
                            : '${formatCredits(wallet.balance)} leads',
                        wallet.lowBalance
                            ? const Color(0xFFB45309)
                            : const Color(0xFF22C55E),
                      ),
                    ],
                  ],
                );
              }),
            ),
            _tile(
              context,
              Icons.bolt_rounded,
              'Buy Leads',
              AppRoutes.buyCredits,
              color: const Color(0xFF22C55E),
            ),
            SettingsTile(
              icon: Icons.restore_rounded,
              iconColor: const Color(0xFF64748B),
              iconBgColor: const Color(0xFF64748B).withValues(alpha: .08),
              title: 'Restore Purchases',
              trailing: Obx(
                () => Get.find<IapService>().state.value is PurchaseRestoring
                    ? SizedBox(
                        width: 16.r,
                        height: 16.r,
                        child: const CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right, color: Color(0xFFE2E8F0)),
              ),
              onTap: () => Get.find<IapService>().restore(),
            ),
            _tile(
              context,
              Icons.chat_bubble_outline,
              'My SMS Number',
              AppRoutes.smsNumber,
              color: const Color(0xFF9B51E0),
              trailing: Obx(
                () => ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 110.w),
                  child: Text(
                    controller.smsNumber.value ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.sp,
                      color: const Color(0xFF9B51E0),
                    ),
                  ),
                ),
              ),
            ),
            SettingsTile(
              icon: Icons.notifications_none,
              iconColor: const Color(0xFFEAB308),
              iconBgColor: const Color(0xFFFFFBEA),
              title: 'Notifications',
              // The switch turns all notifications on or off; the row opens
              // the per-type preferences.
              onTap: () => context.push(AppRoutes.notificationPrefs),
              trailing: Obx(
                () => SizedBox(
                  height: 24.h,
                  child: Switch(
                    value: controller.isNotificationsEnabled.value,
                    onChanged: controller.toggleNotifications,
                    activeThumbColor: Colors.white,
                    activeTrackColor: const Color(0xFF22C55E),
                  ),
                ),
              ),
            ),
          ]),
          _heading('BUSINESS'),
          _card([
            _tile(
              context,
              Icons.business_outlined,
              'Business Info',
              AppRoutes.businessSetup,
              color: const Color(0xFF9B51E0),
            ),
            _tile(
              context,
              Icons.auto_awesome_outlined,
              'AI Settings',
              AppRoutes.aiSettings,
              color: const Color(0xFF2563EB),
            ),
            _tile(
              context,
              Icons.chat_outlined,
              'WhatsApp Configuration',
              AppRoutes.whatsappConfiguration,
              color: const Color(0xFF22C55E),
            ),
          ]),
          _heading('LEGAL'),
          _card([
            _tile(
              context,
              Icons.help_outline,
              'Help Center',
              AppRoutes.helpSupport,
            ),
            _tile(
              context,
              Icons.shield_outlined,
              'Privacy Policy',
              AppRoutes.privacyPolicy,
            ),
            _tile(
              context,
              Icons.description_outlined,
              'Terms of Service',
              AppRoutes.termsOfService,
              color: const Color(0xFF64748B),
            ),
          ]),
          SizedBox(height: 64.h),
          _card([
            SettingsTile(
              icon: Icons.delete_outline_rounded,
              iconColor: const Color(0xFFEF6C6C),
              iconBgColor: const Color(0xFFFFF4F4),
              title: 'Delete Account',
              isDestructive: true,
              onTap: () => context.push(AppRoutes.deleteAccount),
            ),
            SettingsTile(
              icon: Icons.logout,
              iconColor: const Color(0xFFEF6C6C),
              iconBgColor: const Color(0xFFFFF4F4),
              title: 'Log Out',
              isDestructive: true,
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Log out?'),
                    content: const Text(
                      'You will need a new sign-in code to log back in.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFEF4444),
                        ),
                        child: const Text('Log Out'),
                      ),
                    ],
                  ),
                );
                if (confirmed != true) return;
                await Get.find<SessionService>().logout();
                if (context.mounted) context.go(AppRoutes.login);
              },
            ),
          ]),
        ],
      ),
    ),
  );
  Widget _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    final initials = parts.isEmpty
        ? '?'
        : parts.length == 1
        ? parts.first.substring(0, parts.first.length >= 2 ? 2 : 1)
        : '${parts[0][0]}${parts[1][0]}';
    return Text(
      initials.toUpperCase(),
      style: TextStyle(
        color: Colors.white,
        fontSize: 18.sp,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: EdgeInsets.only(top: 22.h, bottom: 10.h),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13.sp,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF172033),
      ),
    ),
  );
  Widget _card(List<Widget> children) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14.r),
      boxShadow: const [
        BoxShadow(
          color: Color(0x08000000),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Column(children: children),
  );
  Widget _badge(String title, Color color) => Container(
    padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(5.r),
    ),
    child: Text(
      title,
      style: TextStyle(
        color: color,
        fontSize: 10.sp,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
  Widget _tile(
    BuildContext context,
    IconData icon,
    String title,
    String route, {
    Color color = const Color(0xFF5386BD),
    Widget? trailing,
  }) => SettingsTile(
    icon: icon,
    iconColor: color,
    iconBgColor: color.withValues(alpha: .08),
    title: title,
    trailing: trailing,
    onTap: () => context.push(route),
  );
}
