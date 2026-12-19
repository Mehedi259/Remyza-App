import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/interfaces/i_settings_repository.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/snackbar_helper.dart';

class SendEmailView extends StatefulWidget {
  /// Prefills the form, e.g. for a number-change request.
  final String? initialSubject;
  final String? initialMessage;

  const SendEmailView({super.key, this.initialSubject, this.initialMessage});

  @override
  State<SendEmailView> createState() => _SendEmailViewState();
}

class _SendEmailViewState extends State<SendEmailView> {
  final _subjectController = TextEditingController();
  final _emailController = TextEditingController();
  final _messageController = TextEditingController();

  /// The backend accepts a single attachment.
  final List<String> _attachments = [];
  File? _attachment;
  bool _sending = false;

  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _emailController.text = Get.find<SessionService>().user.value?.email ?? '';
    _subjectController.text = widget.initialSubject ?? '';
    _messageController.text = widget.initialMessage ?? '';
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _emailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (_sending || !_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      await Get.find<ISettingsRepository>().submitFeedback(
        subject: _subjectController.text.trim(),
        email: _emailController.text.trim(),
        message: _messageController.text.trim(),
        attachment: _attachment,
      );
      SnackbarHelper.showSuccess(
        'Thank you! Your support request has been submitted successfully.',
      );
      if (mounted) context.pop();
    } on ApiException catch (e) {
      SnackbarHelper.showError(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: EdgeInsets.only(left: 16.w),
          child: Center(
            child: GestureDetector(
              onTap: () => context.pop(),
              child: Container(
                width: 32.r,
                height: 32.r,
                decoration: ShapeDecoration(
                  color: Colors.black.withValues(alpha: 0.05),
                  shape: const CircleBorder(),
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 14.r,
                  color: const Color(0xFF021649),
                ),
              ),
            ),
          ),
        ),
        title: Text(
          'Send Email',
          style: TextStyle(
            color: const Color(0xFF021649),
            fontSize: 18.sp,
            fontFamily: 'Nunito Sans',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 26.w,
                    vertical: 16.h,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Subject Input Group
                      _buildInputCard(
                        title: 'Subject',
                        child: TextFormField(
                          controller: _subjectController,
                          validator: (val) => val == null || val.trim().isEmpty
                              ? 'Please enter a subject'
                              : null,
                          decoration: _buildInputDecoration(
                            'Short title of your issue or suggestion',
                          ),
                          style: _buildInputTextStyle(),
                        ),
                      ),
                      SizedBox(height: 16.h),

                      // Email Address Input Group
                      _buildInputCard(
                        title: 'Email Address',
                        child: TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Please enter your email';
                            }
                            if (!GetUtils.isEmail(val.trim())) {
                              return 'Please enter a valid email address';
                            }
                            return null;
                          },
                          decoration: _buildInputDecoration('Write your email'),
                          style: _buildInputTextStyle(),
                        ),
                      ),
                      SizedBox(height: 16.h),

                      // Message Input Group
                      _buildInputCard(
                        title: 'Message',
                        child: Container(
                          height: 200.h,
                          decoration: ShapeDecoration(
                            color: const Color(0xFFDBE6F5),
                            shape: RoundedRectangleBorder(
                              side: BorderSide(
                                width: 0.50,
                                color: const Color(0xFF89A9D4),
                              ),
                              borderRadius: BorderRadius.circular(8.r),
                            ),
                          ),
                          child: Stack(
                            children: [
                              TextFormField(
                                controller: _messageController,
                                maxLines: null,
                                expands: true,
                                textAlignVertical: TextAlignVertical.top,
                                validator: (val) =>
                                    val == null || val.trim().isEmpty
                                    ? 'Please enter your message'
                                    : null,
                                decoration: InputDecoration(
                                  hintText: 'Please explain what happened...',
                                  hintStyle: TextStyle(
                                    color: Colors.black.withValues(alpha: 0.40),
                                    fontSize: 14.sp,
                                    fontFamily: 'Inter',
                                    fontWeight: FontWeight.w400,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.fromLTRB(
                                    16.w,
                                    16.h,
                                    16.w,
                                    64.h,
                                  ),
                                ),
                                style: _buildInputTextStyle(),
                              ),
                              Positioned(
                                left: 12.w,
                                bottom: 12.h,
                                child: Row(
                                  children: [
                                    IconButton.filledTonal(
                                      tooltip: 'Attach a file',
                                      style: IconButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFFEAF3FF,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10.r,
                                          ),
                                        ),
                                      ),
                                      onPressed: () async {
                                        try {
                                          final result =
                                              await FilePicker.pickFiles();
                                          final file = result?.files.single;
                                          if (file?.path != null && mounted) {
                                            setState(() {
                                              _attachment = File(file!.path!);
                                              _attachments
                                                ..clear()
                                                ..add(file.name);
                                            });
                                          }
                                        } catch (_) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Unable to attach files. Please try again.',
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                      icon: const Icon(Icons.add),
                                    ),
                                    if (_attachments.isNotEmpty)
                                      Padding(
                                        padding: EdgeInsets.only(left: 8.w),
                                        child: Text(
                                          _attachments.first,
                                          style: TextStyle(fontSize: 12.sp),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: 40.h),
                    ],
                  ),
                ),
              ),

              // Bottom Submit Button
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 16.h),
                child: GestureDetector(
                  onTap: _submitForm,
                  child: Container(
                    width: double.infinity,
                    height: 50.h,
                    decoration: ShapeDecoration(
                      color: const Color(0xFF0249AA),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                    ),
                    child: Center(
                      child: _sending
                          ? SizedBox(
                              width: 20.r,
                              height: 20.r,
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Submit',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.sp,
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputCard({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.r),
      decoration: ShapeDecoration(
        color: const Color(0xFFEBF3FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.r)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: const Color(0xFF1E1E1E),
              fontSize: 16.sp,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 10.h),
          child,
        ],
      ),
    );
  }

  InputDecoration _buildInputDecoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: Colors.black.withValues(alpha: 0.40),
        fontSize: 14.sp,
        fontFamily: 'Inter',
        fontWeight: FontWeight.w400,
      ),
      filled: true,
      fillColor: const Color(0xFFDBE6F5),
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.r),
        borderSide: BorderSide(width: 0.50, color: const Color(0xFF89A9D4)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.r),
        borderSide: BorderSide(width: 0.50, color: const Color(0xFF89A9D4)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.r),
        borderSide: BorderSide(width: 1.0, color: const Color(0xFF0249AA)),
      ),
    );
  }

  TextStyle _buildInputTextStyle() {
    return TextStyle(
      color: Colors.black,
      fontSize: 14.sp,
      fontFamily: 'Inter',
      fontWeight: FontWeight.w400,
    );
  }
}
