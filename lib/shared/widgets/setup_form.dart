import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_colors.dart';

class SetupField extends StatefulWidget {
  const SetupField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.required = true,
    this.lines = 1,
    this.keyboardType,
    this.options,
    this.help,
    this.secret = false,
    this.icon,
    this.plain = false,
  });
  final String label;
  final TextEditingController controller;
  final String? hint, help;
  final bool required, secret;
  final bool plain;
  final int lines;
  final TextInputType? keyboardType;
  final List<String>? options;
  final IconData? icon;

  @override
  State<SetupField> createState() => _SetupFieldState();
}

class _SetupFieldState extends State<SetupField> {
  bool _showSecret = false;
  @override
  Widget build(BuildContext context) {
    final decoration = InputDecoration(
      hintText: widget.hint,
      hintStyle: TextStyle(
        color: const Color(0xFF949CA9),
        fontFamily: 'Inter',
        fontSize: 13.sp,
      ),
      filled: true,
      fillColor: widget.plain
          ? const Color(0xFFF8F9FA)
          : const Color(0xFFF4F3FF),
      isDense: true,
      contentPadding: EdgeInsets.symmetric(
        horizontal: 14.w,
        vertical: widget.plain ? 11.h : 14.h,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10.r),
        borderSide: widget.plain
            ? const BorderSide(color: Color(0xFFDDE1E7))
            : BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10.r),
        borderSide: const BorderSide(color: AppColors.primary),
      ),
      prefixIcon: widget.icon == null
          ? null
          : Icon(widget.icon, size: 18.r, color: const Color(0xFF949CA9)),
      suffixIcon: widget.secret
          ? IconButton(
              tooltip: _showSecret ? 'Hide token' : 'Show token',
              onPressed: () => setState(() => _showSecret = !_showSecret),
              icon: Icon(
                _showSecret
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18.r,
              ),
            )
          : null,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: 20.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF172033),
                  ),
                ),
              ),
              if (widget.help != null)
                IconButton(
                  tooltip: 'About ${widget.label}',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.info_outline,
                    size: 16.r,
                    color: AppColors.primary,
                  ),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      backgroundColor: const Color(0xFF0F172A),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.label,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                      content: Text(
                        widget.help!,
                        style: const TextStyle(
                          color: Colors.white70,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 8.h),
          if (widget.options != null)
            DropdownButtonFormField<String>(
              key: ValueKey('${widget.label}-${widget.controller.text}'),
              initialValue: widget.options!.contains(widget.controller.text)
                  ? widget.controller.text
                  : null,
              isExpanded: true,
              decoration: decoration,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.sp,
                color: const Color(0xFF172033),
              ),
              items: widget.options!
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(s, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (v) => widget.controller.text = v ?? '',
              validator: (v) => widget.required && (v == null || v.isEmpty)
                  ? 'Select ${widget.label.toLowerCase()}'
                  : null,
            )
          else
            TextFormField(
              controller: widget.controller,
              decoration: decoration,
              maxLines: widget.lines,
              obscureText: widget.secret && !_showSecret,
              autocorrect: !widget.secret,
              enableSuggestions: !widget.secret,
              keyboardType:
                  widget.keyboardType ??
                  (widget.lines > 1
                      ? TextInputType.multiline
                      : TextInputType.text),
              style: TextStyle(fontSize: 14.sp, color: const Color(0xFF172033)),
              validator: (value) {
                final v = (value ?? '').trim();
                if (widget.required && v.isEmpty) {
                  return '${widget.label.replaceAll(RegExp(r'\s*\*$'), '')} is required';
                }
                if (v.isEmpty) return null;
                if (widget.keyboardType == TextInputType.emailAddress &&
                    !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v)) {
                  return 'Enter a valid email address';
                }
                if (widget.keyboardType == TextInputType.url) {
                  final uri = Uri.tryParse(v);
                  if (uri == null ||
                      !['http', 'https'].contains(uri.scheme) ||
                      uri.host.isEmpty) {
                    return 'Enter a full https:// URL';
                  }
                }
                if (widget.keyboardType == TextInputType.phone &&
                    v.replaceAll(RegExp(r'\D'), '').length < 7) {
                  return 'Enter a valid phone number';
                }
                if (widget.keyboardType == TextInputType.number &&
                    !RegExp(r'^\d+$').hasMatch(v)) {
                  return 'Use numbers only';
                }
                return null;
              },
            ),
        ],
      ),
    );
  }
}

class SetupSection extends StatelessWidget {
  const SetupSection({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: EdgeInsets.symmetric(vertical: 16.h),
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 11.sp,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
            color: const Color(0xFF7C7D91),
          ),
        ),
      ),
      Container(
        padding: EdgeInsets.fromLTRB(16.w, 18.h, 16.w, 0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18.r),
        ),
        child: Material(
          color: Colors.white,
          child: Column(children: children),
        ),
      ),
    ],
  );
}

class SetupNotice extends StatelessWidget {
  const SetupNotice({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.info_outline,
  });
  final String title, message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(18.r),
    margin: EdgeInsets.symmetric(vertical: 12.h),
    decoration: BoxDecoration(
      color: const Color(0xFFEDF3FF),
      borderRadius: BorderRadius.circular(16.r),
    ),
    child: Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 26.r),
        SizedBox(width: 14.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty)
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              Text(
                message,
                style: TextStyle(
                  fontSize: 12.sp,
                  color: const Color(0xFF64748B),
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

AppBar setupAppBar(BuildContext context, String title) => AppBar(
  backgroundColor: Colors.white,
  surfaceTintColor: Colors.transparent,
  centerTitle: true,
  title: Text(
    title,
    style: TextStyle(
      color: AppColors.textPrimary,
      fontSize: 18.sp,
      fontWeight: FontWeight.w700,
    ),
  ),
  leading: IconButton(
    tooltip: 'Back',
    onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
    icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
  ),
);
