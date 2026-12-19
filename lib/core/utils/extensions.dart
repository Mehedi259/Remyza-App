import 'dart:ui';

/// Null-tolerant readers for decoded JSON maps.
extension JsonMapX on Map<String, dynamic> {
  String str(String key) => this[key]?.toString() ?? '';

  int integer(String key) {
    final v = this[key];
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  bool boolean(String key) {
    final v = this[key];
    if (v is bool) return v;
    return v?.toString().toLowerCase() == 'true';
  }

  Map<String, dynamic> obj(String key) {
    final v = this[key];
    return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  }

  List<Map<String, dynamic>> objList(String key) {
    final v = this[key];
    if (v is! List) return const [];
    return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
}

extension NameX on String {
  /// `"John Doe"` → `"JD"`, `""` → `"?"`.
  String get initials {
    final parts = trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty);
    final result = parts.map((e) => e[0]).take(2).join().toUpperCase();
    return result.isEmpty ? '?' : result;
  }

  /// Stable avatar colour derived from the text.
  Color get avatarColor {
    const colors = [
      Color(0xFFEF4444),
      Color(0xFF7C3AED),
      Color(0xFF3B82F6),
      Color(0xFF22C55E),
      Color(0xFFF59E0B),
      Color(0xFF2563EB),
    ];
    return colors[codeUnits.fold<int>(0, (a, b) => a + b) % colors.length];
  }
}
