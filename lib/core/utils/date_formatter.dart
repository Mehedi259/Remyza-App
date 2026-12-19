import 'package:intl/intl.dart';

class DateFormatter {
  DateFormatter._();

  static DateTime? parse(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }

  /// `"2:00 PM"`
  static String time(DateTime? date) =>
      date == null ? '' : DateFormat('h:mm a').format(date);

  /// `"June 04, 2026"`
  static String longDate(DateTime? date) =>
      date == null ? '' : DateFormat('MMMM dd, yyyy').format(date);

  /// `"Nov 19, 2026"`
  static String shortDate(DateTime? date) =>
      date == null ? '' : DateFormat('MMM d, yyyy').format(date);

  /// Day heading for message lists: `Today`, `Yesterday`, or a date.
  static String dayLabel(DateTime? date, {DateTime? now}) {
    if (date == null) return '';
    final today = now ?? DateTime.now();
    final d = DateTime(date.year, date.month, date.day);
    final t = DateTime(today.year, today.month, today.day);
    final days = t.difference(d).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (date.year == today.year) return DateFormat('EEE, MMM d').format(date);
    return DateFormat('MMM d, yyyy').format(date);
  }

  /// Compact relative time used in lists: `now`, `2m`, `3h`, `Yesterday`,
  /// `4d`, then a date.
  static String compact(DateTime? date) {
    if (date == null) return '';
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return DateFormat('MMM d').format(date);
  }
}
