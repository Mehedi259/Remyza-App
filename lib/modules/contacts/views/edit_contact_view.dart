import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import 'package:country_code_picker/country_code_picker.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../shared/widgets/app_button.dart';
import '../controllers/edit_contact_controller.dart';
import 'package:remyza/core/utils/dial_codes.dart';

class EditContactView extends GetView<EditContactController> {
  const EditContactView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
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
          'Edit Contact',
          style: GoogleFonts.nunitoSans(
            color: const Color(0xFF021649),
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Delete contact',
            icon: Icon(
              Icons.delete_outline_rounded,
              color: const Color(0xFFEF4444),
              size: 24.r,
            ),
            onPressed: () => _showDeleteConfirmation(context),
          ),
          SizedBox(width: 8.w),
        ],
      ),
      body: SafeArea(
        child: Obx(
          () => SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 16.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildAvatar(),
                SizedBox(height: 24.h),

                // Full Name field
                _buildFieldLabel('Full Name'),
                SizedBox(height: 8.h),
                _buildTextField(
                  controller: controller.fullNameController,
                  hintText: 'Enter full name',
                  icon: Icons.person_outline_rounded,
                ),
                SizedBox(height: 16.h),

                // Phone Number field
                _buildFieldLabel('Phone Number'),
                SizedBox(height: 8.h),
                _buildPhoneField(),
                SizedBox(height: 16.h),

                // Email field
                _buildFieldLabel('Email'),
                SizedBox(height: 8.h),
                _buildTextField(
                  controller: controller.emailController,
                  hintText: 'email@example.com (optional)',
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                ),
                SizedBox(height: 16.h),

                // Notes field
                _buildFieldLabel('Notes'),
                SizedBox(height: 8.h),
                _buildNotesField(),
                SizedBox(height: 32.h),

                // Save Changes button
                AppButton(
                  text: 'Save Changes',
                  backgroundColor: const Color(0xFF0249AA),
                  onPressed: () async {
                    if (await controller.saveContact() && context.mounted) {
                      context.pop();
                    }
                  },
                ),
                SizedBox(height: 40.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Initials avatar. Photos and colours are not stored by the backend, so
  /// they are not editable here.
  Widget _buildAvatar() {
    final name = controller.fullNameController.text.trim();
    final parts = name.split(RegExp(r'\s+'))..removeWhere((p) => p.isEmpty);
    final initials = parts.isEmpty
        ? '?'
        : parts.length == 1
        ? parts.first.substring(0, parts.first.length >= 2 ? 2 : 1)
        : '${parts[0][0]}${parts[1][0]}';
    return Center(
      child: CircleAvatar(
        radius: 42.r,
        backgroundColor: controller.selectedAvatarColor.value,
        child: Text(
          initials.toUpperCase(),
          style: GoogleFonts.inter(
            color: Colors.white,
            fontSize: 26.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.inter(
        color: const Color(0xFF021649),
        fontSize: 14.sp,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Container(
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          side: const BorderSide(width: 1, color: Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(12.r),
        ),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: GoogleFonts.inter(
          color: const Color(0xFF021649),
          fontSize: 14.sp,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: GoogleFonts.inter(
            color: const Color(0xFF949CA9),
            fontSize: 12.sp,
            fontWeight: FontWeight.w400,
          ),
          prefixIcon: Icon(icon, color: const Color(0xFF64748B), size: 16.r),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            horizontal: 16.w,
            vertical: 12.h,
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneField() {
    return Container(
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          side: const BorderSide(width: 1, color: Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(12.r),
        ),
      ),
      child: Row(
        children: [
          Container(
            margin: EdgeInsets.only(left: 12.w),
            decoration: ShapeDecoration(
              shape: RoundedRectangleBorder(
                side: const BorderSide(width: 1, color: Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(4.r),
              ),
            ),
            child: CountryCodePicker(
              onChanged: (code) {
                controller.selectedCountryCode.value = code.dialCode ?? '+1';
              },
              initialSelection: pickerSelectionForDialCode(
                controller.selectedCountryCode.value,
              ),
              favorite: const ['+1', 'US'],
              showCountryOnly: false,
              showOnlyCountryWhenClosed: false,
              alignLeft: false,
              padding: EdgeInsets.zero,
              textStyle: GoogleFonts.inter(
                color: const Color(0xFF64748B),
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: TextField(
              controller: controller.phoneController,
              keyboardType: TextInputType.phone,
              style: GoogleFonts.inter(
                color: const Color(0xFF021649),
                fontSize: 14.sp,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: 'Phone number',
                hintStyle: GoogleFonts.inter(
                  color: const Color(0xFF949CA9),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w400,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8.w,
                  vertical: 12.h,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesField() {
    return Container(
      height: 100.h,
      decoration: ShapeDecoration(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          side: const BorderSide(width: 1, color: Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(12.r),
        ),
      ),
      child: TextField(
        controller: controller.notesController,
        maxLines: null,
        style: GoogleFonts.inter(
          color: const Color(0xFF021649),
          fontSize: 14.sp,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: 'Add notes about this contact (optional)',
          hintStyle: GoogleFonts.inter(
            color: const Color(0xFF949CA9),
            fontSize: 12.sp,
            fontWeight: FontWeight.w400,
          ),
          prefixIcon: Icon(
            Icons.notes_rounded,
            color: const Color(0xFF64748B),
            size: 16.r,
          ),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            horizontal: 16.w,
            vertical: 12.h,
          ),
        ),
      ),
    );
  }

  void _showDeleteConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        title: Text(
          'Delete Contact',
          style: GoogleFonts.nunitoSans(
            fontWeight: FontWeight.w700,
            color: const Color(0xFF021649),
          ),
        ),
        content: Text(
          'Delete ${controller.fullNameController.text.trim().isEmpty ? 'this contact' : controller.fullNameController.text.trim()}? This action cannot be undone.',
          style: GoogleFonts.inter(
            color: const Color(0xFF64748B),
            fontSize: 14.sp,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              controller.deleteContact().then((deleted) {
                if (deleted && context.mounted) context.pop();
              });
            },
            child: Text(
              'Delete',
              style: GoogleFonts.inter(
                color: const Color(0xFFEF4444),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
