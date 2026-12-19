import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Pretty-prints API traffic to the terminal. Debug builds only.
///
/// JWTs are shortened to `head…tail` and passwords are hidden, so the output
/// is safe to paste into issues or chats.
class ApiLogger {
  ApiLogger._();

  static const _maxBodyChars = 4000;
  static const _width = 90;
  static const _encoder = JsonEncoder.withIndent('  ');

  static const _tokenKeys = {
    'access',
    'refresh',
    'token',
    'access_token',
    'refresh_token',
    'id_token',
  };
  static const _secretKeys = {
    'password',
    'old_password',
    'new_password',
    'current_password',
    'confirm_password',
    'password1',
    'password2',
  };

  static final _jwtPattern = RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]+');

  // ─── Public API ───────────────────────────────────────────────────────────

  static void logRequest(http.BaseRequest request, {bool isRetry = false}) {
    if (!kDebugMode) return;
    final lines = <String>[
      '${request.method} ${request.url}${isRetry ? '  (retry)' : ''}',
      ..._headerLines(request.headers),
    ];

    if (request is http.Request && request.body.isNotEmpty) {
      lines
        ..add('Body:')
        ..addAll(_indent(_formatBody(request.body)));
    } else if (request is http.MultipartRequest) {
      if (request.fields.isNotEmpty) {
        lines.add('Fields:');
        for (final e in request.fields.entries) {
          lines.add('  ${e.key}: ${_maskValue(e.key, e.value)}');
        }
      }
      if (request.files.isNotEmpty) {
        lines.add('Files:');
        for (final f in request.files) {
          lines.add(
            '  ${f.field}: ${f.filename ?? '(no name)'} '
            '(${f.contentType}, ${f.length} bytes)',
          );
        }
      }
    }

    _printBox('REQUEST', lines);
  }

  static void logResponse(
    http.BaseRequest request,
    int status,
    String body,
    Duration elapsed,
  ) {
    if (!kDebugMode) return;
    final icon = status >= 200 && status < 300
        ? '✅'
        : status >= 500
        ? '❌'
        : '⚠️';
    final lines = <String>['${request.method} ${request.url}'];
    if (body.isEmpty) {
      lines.add('Body: (empty)');
    } else {
      lines
        ..add('Body:')
        ..addAll(_indent(_formatBody(body)));
    }
    _printBox('RESPONSE $icon $status (${elapsed.inMilliseconds} ms)', lines);
  }

  static void logError(http.BaseRequest request, Object error, Duration elapsed) {
    if (!kDebugMode) return;
    _printBox('ERROR ❌ (${elapsed.inMilliseconds} ms)', [
      '${request.method} ${request.url}',
      '${error.runtimeType}: ${_maskJwts(error.toString())}',
    ]);
  }

  // ─── Formatting ───────────────────────────────────────────────────────────

  static void _printBox(String title, List<String> lines) {
    final head = '┌${'─' * (_width - title.length - 2)} $title';
    final out = StringBuffer(head);
    for (final line in lines) {
      out.write('\n│ $line');
    }
    out.write('\n└${'─' * (_width - 1)}');
    debugPrint(out.toString());
  }

  static List<String> _headerLines(Map<String, String> headers) {
    if (headers.isEmpty) return const [];
    return [
      'Headers:',
      for (final e in headers.entries)
        '  ${e.key}: ${_maskHeader(e.key, e.value)}',
    ];
  }

  static List<String> _indent(String text) =>
      text.split('\n').map((l) => '  $l').toList();

  static String _formatBody(String body) {
    String text;
    try {
      text = _encoder.convert(_maskJson(jsonDecode(body)));
    } catch (_) {
      text = _maskJwts(body);
    }
    if (text.length > _maxBodyChars) {
      final rest = text.length - _maxBodyChars;
      text = '${text.substring(0, _maxBodyChars)}\n… ($rest more chars)';
    }
    return text;
  }

  // ─── Masking ──────────────────────────────────────────────────────────────

  static String _maskHeader(String key, String value) {
    if (key.toLowerCase() == 'authorization') {
      final parts = value.split(' ');
      if (parts.length == 2) return '${parts[0]} ${_maskToken(parts[1])}';
      return _maskToken(value);
    }
    return _maskJwts(value);
  }

  static dynamic _maskJson(dynamic value, [String? key]) {
    if (value is Map) {
      return {
        for (final e in value.entries)
          e.key: _maskJson(e.value, e.key.toString()),
      };
    }
    if (value is List) return value.map((v) => _maskJson(v, key)).toList();
    if (value is String) return _maskValue(key, value);
    return value;
  }

  static String _maskValue(String? key, String value) {
    final k = key?.toLowerCase();
    if (k != null && _secretKeys.contains(k)) return '••••';
    if (k != null && _tokenKeys.contains(k)) return _maskToken(value);
    return _maskJwts(value);
  }

  static String _maskJwts(String text) =>
      text.replaceAllMapped(_jwtPattern, (m) => _maskToken(m[0]!));

  static String _maskToken(String token) {
    if (token.length <= 20) return '••••';
    return '${token.substring(0, 10)}…'
        '${token.substring(token.length - 6)} (len ${token.length})';
  }
}
