import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../../data/models/user_model.dart';
import '../interfaces/i_auth_repository.dart';
import '../interfaces/i_settings_repository.dart';
import '../interfaces/i_storage_service.dart';

/// App-wide session state: the signed-in user and login status.
/// [authState] notifies the router so it can redirect on login/logout.
class SessionService extends GetxService {
  SessionService(this._storage, this._auth, this._settings);

  final IStorageService _storage;
  final IAuthRepository _auth;
  final ISettingsRepository _settings;

  final Rxn<UserModel> user = Rxn<UserModel>();
  final ValueNotifier<bool> authState = ValueNotifier(false);

  /// Changes every time a session ends, so per-session state can be reset.
  int sessionEpoch = 0;

  bool get isLoggedIn => _storage.hasSession;

  @override
  void onInit() {
    super.onInit();
    authState.value = isLoggedIn;
  }

  void setUser(UserModel value) {
    user.value = value;
    authState.value = isLoggedIn;
  }

  Future<UserModel?> loadMe() async {
    if (!isLoggedIn) return null;
    try {
      user.value = await _settings.getMe();
    } catch (e) {
      debugPrint('Failed to load current user: $e');
    }
    return user.value;
  }

  Future<void> logout() async {
    await _auth.logout();
    onSessionEnded();
  }

  /// Called after logout, account deletion or a failed token refresh.
  void onSessionEnded() {
    sessionEpoch++;
    user.value = null;
    authState.value = false;
  }
}
