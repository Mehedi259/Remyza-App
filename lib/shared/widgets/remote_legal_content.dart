import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:get/get.dart';

import '../../core/interfaces/i_settings_repository.dart';
import '../../core/services/session_service.dart';

/// Shows legal HTML from the backend. `/terms/` and `/privacy/` require a
/// signed-in user, so before login (or on failure) [fallback] is shown.
class RemoteLegalContent extends StatefulWidget {
  final Future<String?> Function(ISettingsRepository repository) load;
  final Widget fallback;

  const RemoteLegalContent({
    super.key,
    required this.load,
    required this.fallback,
  });

  @override
  State<RemoteLegalContent> createState() => _RemoteLegalContentState();
}

class _RemoteLegalContentState extends State<RemoteLegalContent> {
  String? _html;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (Get.find<SessionService>().isLoggedIn) _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final html = await widget.load(Get.find<ISettingsRepository>());
      if (mounted) setState(() => _html = html);
    } catch (_) {
      // Keep the bundled copy.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final html = _html;
    if (html == null) return widget.fallback;
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 16.h),
      child: HtmlWidget(
        html,
        textStyle: TextStyle(
          color: const Color(0xFF475569),
          fontSize: 13.sp,
          fontFamily: 'Inter',
          height: 1.6,
        ),
      ),
    );
  }
}
