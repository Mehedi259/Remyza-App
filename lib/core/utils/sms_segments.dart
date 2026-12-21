/// Dart port of the backend SMS segment algorithm (iap plan backend §7.2).
/// Both sides share the same 13 test vectors. The server stays authoritative;
/// it is kept for segment counts only (messages are no longer charged).
class SmsSegments {
  final String encoding;
  final int units;
  final int segments;

  const SmsSegments(this.encoding, this.units, this.segments);

  static final Set<int> _gsm7Basic = {
    ...'@£\$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞÆæßÉ !"#¤%&\'()*+,-./0123456789:;<=>?'
        .runes,
    ...'¡ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÑÜ§¿abcdefghijklmnopqrstuvwxyzäöñüà'.runes,
  };

  /// Each extension character costs 2 septets.
  static final Set<int> _gsm7Ext = {...'^{}\\[~]|€\f'.runes};

  /// [mode] is `carrier` (default) or `fixed_160`.
  static SmsSegments count(String text, {String mode = 'carrier'}) {
    if (text.isEmpty) return const SmsSegments('GSM-7', 0, 0);
    if (mode == 'fixed_160') {
      final n = text.runes.length; // Unicode code points, like Python len()
      return SmsSegments('FIXED', n, _ceilDiv(n, 160));
    }
    final runes = text.runes;
    if (runes.every((c) => _gsm7Basic.contains(c) || _gsm7Ext.contains(c))) {
      final units = runes.fold<int>(
        0,
        (sum, c) => sum + (_gsm7Ext.contains(c) ? 2 : 1),
      );
      return SmsSegments(
        'GSM-7',
        units,
        units <= 160 ? 1 : _ceilDiv(units, 153),
      );
    }
    // Dart String.length is already UTF-16 code units (emoji = 2).
    final units = text.length;
    return SmsSegments('UCS-2', units, units <= 70 ? 1 : _ceilDiv(units, 67));
  }

  static int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

  @override
  bool operator ==(Object other) =>
      other is SmsSegments &&
      other.encoding == encoding &&
      other.units == units &&
      other.segments == segments;

  @override
  int get hashCode => Object.hash(encoding, units, segments);

  @override
  String toString() => 'SmsSegments($encoding, $units, $segments)';
}
