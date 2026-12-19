import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_business_repository.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/setup_form.dart';
import '../../business/controllers/business_setup_controller.dart';
import '../../business/views/business_setup_view.dart';

class WhatsAppConfigurationView extends StatefulWidget {
  const WhatsAppConfigurationView({super.key});
  @override
  State<WhatsAppConfigurationView> createState() =>
      _WhatsAppConfigurationViewState();
}

class _WhatsAppConfigurationViewState extends State<WhatsAppConfigurationView> {
  final _data = BusinessSetupController();
  final _form = GlobalKey<FormState>();
  bool _loading = true, _saving = false;

  /// WhatsApp details were saved before; the token itself is never sent back.
  bool _hasSavedToken = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  IBusinessRepository get _business => Get.find<IBusinessRepository>();

  Future<void> _load() async {
    try {
      await _data.load();
      _hasSavedToken = _data.field('wabaId').text.trim().isNotEmpty;
      final saved = await _business.getWhatsAppConfig();
      if (saved != null) {
        if (saved.wabaId.isNotEmpty) _data.field('wabaId').text = saved.wabaId;
        if (saved.phoneNumberId.isNotEmpty) {
          _data.field('whatsappPhoneId').text = saved.phoneNumberId;
        }
        _hasSavedToken = _hasSavedToken || saved.wabaId.isNotEmpty;
      }
    } catch (_) {
      /* Leave fields editable if the saved configuration is unavailable. */
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final wabaId = _data.field('wabaId').text.trim();
    final phoneId = _data.field('whatsappPhoneId').text.trim();
    final token = _data.field('accessToken').text.trim();
    // Saved before and no new token typed: update the IDs, keep the token.
    if (token.isEmpty) {
      await _saveToBusinessProfile(wabaId, phoneId, null);
      if (mounted) setState(() => _saving = false);
      return;
    }
    try {
      final result = await _business.connectWhatsApp(
        wabaId: wabaId,
        phoneNumberId: phoneId,
        accessToken: token,
      );
      await _data.save();
      SnackbarHelper.showSuccess(
        result.message.isEmpty
            ? 'WhatsApp connection requested.'
            : result.message,
      );
    } on ApiException catch (e) {
      // Without a paid plan or Sender Profile, store the credentials on the
      // business profile; they are used once messaging is activated.
      if (e.isForbidden || e.hasField('profile')) {
        await _saveToBusinessProfile(wabaId, phoneId, token);
      } else {
        SnackbarHelper.showError(e.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveToBusinessProfile(
    String wabaId,
    String phoneId,
    String? token,
  ) async {
    try {
      await _business.updateProfile({
        'sentdm_whatsapp_waba_id': wabaId,
        'sentdm_whatsapp_phone_number_id': phoneId,
        'sentdm_whatsapp_access_token': ?token,
      });
      await _data.save();
      SnackbarHelper.showSuccess(
        'WhatsApp details saved. They will be connected once messaging is activated.',
      );
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: setupAppBar(context, 'Whatsapp Configuration'),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 8.h),
              child: Form(
                key: _form,
                child: Column(
                  children: [
                    WhatsAppFields(
                      controller: _data,
                      hasSavedToken: _hasSavedToken,
                    ),
                    SizedBox(height: 20.h),
                    const SetupNotice(
                      title: 'Ready to Finalize',
                      message: 'Review your WhatsApp configuration.',
                      icon: Icons.check_circle_outline,
                    ),
                    SizedBox(height: 18.h),
                    AppButton(
                      text: '⊙ Finish Setup',
                      isLoading: _saving,
                      onPressed: _save,
                    ),
                    SizedBox(height: 32.h),
                  ],
                ),
              ),
            ),
          ),
  );
}
