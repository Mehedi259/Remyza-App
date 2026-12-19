import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

import '../constants/app_routes.dart';
import '../services/session_service.dart';

/// Redirects between the public auth flow and the signed-in app.
class AuthGuard {
  AuthGuard._();

  /// Reachable without a session.
  static const _public = {
    AppRoutes.onboarding,
    AppRoutes.login,
    AppRoutes.verification,
    AppRoutes.personalInfo,
    AppRoutes.privacyPolicy,
    AppRoutes.termsOfService,
  };

  /// Signed-in users skip these.
  static const _authOnly = {
    AppRoutes.onboarding,
    AppRoutes.login,
    AppRoutes.personalInfo,
  };

  static String? redirect(BuildContext context, GoRouterState state) {
    final loggedIn = Get.find<SessionService>().isLoggedIn;
    final path = state.matchedLocation;
    if (!loggedIn && !_public.contains(path)) return AppRoutes.login;
    if (loggedIn && _authOnly.contains(path)) return AppRoutes.home;
    return null;
  }
}
