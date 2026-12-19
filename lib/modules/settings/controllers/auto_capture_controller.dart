import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_settings_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../data/models/settings_models.dart';

class AutoCaptureController extends GetxController {
  final ISettingsRepository _repository = Get.find<ISettingsRepository>();

  final RxString cheseraNumber = 'Pending assignment'.obs;
  final RxBool hasNumber = false.obs;
  // TODO(api): no backend setting for auto-create lead; kept local.
  final RxBool autoCreateLead = true.obs;
  final RxString welcomeMessage = ''.obs;

  final RxInt simulationStep = 0.obs;
  final RxBool isSimulating = false.obs;

  // Welcome message presets: the backend only accepts the preset keys
  // professional / friendly / casual, never free text.
  final RxList<WelcomePreset> presets = <WelcomePreset>[].obs;
  final RxString currentTone = 'Professional'.obs;
  final RxString tempMessageText = ''.obs;
  final RxInt characterCount = 0.obs;
  final RxBool isSaving = false.obs;

  @override
  void onInit() {
    super.onInit();
    loadNumber();
    loadWelcomeMessage();
  }

  Future<void> loadNumber() async {
    try {
      final number = await _repository.getCheseraNumber();
      hasNumber.value = number.phoneNumber != null;
      cheseraNumber.value = number.phoneNumber ?? 'Pending assignment';
    } catch (e) {
      Get.log('Error loading Chesera number: $e');
    }
  }

  Future<void> loadWelcomeMessage() async {
    try {
      final state = await _repository.getWelcomeMessage();
      presets.assignAll(state.templates);
      final selected = state.templates.firstWhereOrNull(
        (t) => t.key == state.selectedKey,
      );
      if (selected != null) currentTone.value = selected.label;
      welcomeMessage.value =
          state.selectedMessage ?? _presetFor(currentTone.value)?.message ?? '';
      initializeWelcomeMessage();
    } catch (e) {
      Get.log('Error loading welcome message: $e');
    }
  }

  WelcomePreset? _presetFor(String tone) => presets.firstWhereOrNull(
    (p) => p.key == tone.toLowerCase() || p.label == tone,
  );

  void initializeWelcomeMessage() {
    final text = _presetFor(currentTone.value)?.message ?? welcomeMessage.value;
    updateMessageText(text);
  }

  void updateMessageText(String text) {
    tempMessageText.value = text;
    characterCount.value = text.length;
  }

  /// Selecting a tone previews that backend preset.
  void setTone(String tone) {
    currentTone.value = tone;
    final preset = _presetFor(tone);
    if (preset != null) updateMessageText(preset.message);
  }

  /// Kept for the tone chips; presets come from the backend, so this only
  /// refreshes the preview.
  void regenerateWithAI() => setTone(currentTone.value);

  Future<bool> saveWelcomeMessage() async {
    if (isSaving.value) return false;
    try {
      isSaving.value = true;
      await _repository.selectWelcomeTemplate(currentTone.value.toLowerCase());
      welcomeMessage.value = tempMessageText.value;
      SnackbarHelper.showSuccess('Welcome message saved successfully!');
      return true;
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  void toggleAutoCreateLead(bool value) {
    autoCreateLead.value = value;
  }

  Future<void> copyNumberToClipboard() async {
    if (!hasNumber.value) {
      SnackbarHelper.showError(
        'Your Chesera number has not been assigned yet.',
      );
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: cheseraNumber.value));
      SnackbarHelper.showSuccess('Chesera number copied to clipboard!');
    } catch (e) {
      SnackbarHelper.showError('Failed to copy number: $e');
    }
  }

  // TODO(api): no test endpoint; the auto-capture test is a local demo.
  void testAutoCapture() {
    SnackbarHelper.showSuccess('Test Auto-Capture simulated successfully!');
  }

  /// Runs the local pipeline demo. Returns true once all steps completed;
  /// the view shows the success popup and navigates.
  Future<bool> startSimulation() async {
    if (isSimulating.value) return false;
    isSimulating.value = true;
    simulationStep.value = 0;

    for (int i = 1; i <= 4; i++) {
      await Future.delayed(const Duration(milliseconds: 1200));
      if (isClosed) return false;
      simulationStep.value = i;
    }

    // Let the last step's pop animation play before the success popup.
    await Future.delayed(const Duration(milliseconds: 600));
    if (isClosed) return false;
    isSimulating.value = false;
    return true;
  }
}
