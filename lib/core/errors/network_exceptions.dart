import 'dart:convert';

import 'app_exceptions.dart';

/// Converts any backend error body into an [ApiException].
///
/// The backend uses several shapes (see `app_api_cl.md` §2):
/// validation `{"field": ["msg"]}` or `{"field": "msg"}`, detail
/// `{"detail": "msg"}`, SimpleJWT `{"detail", "code", "messages"}`,
/// setup wrapper `{"success": false, "detail": {...}}`, Sent.dm
/// `{"success": false, "message", "hint"}` and HTML 500 pages.
class NetworkExceptions {
  NetworkExceptions._();

  static const _metaKeys = {
    'success',
    'code',
    'messages',
    'request_id',
    'data',
  };

  static ApiException fromResponse(int statusCode, String rawBody) {
    dynamic body;
    try {
      body = rawBody.isEmpty ? null : jsonDecode(rawBody);
    } catch (_) {
      body = null;
    }

    final fieldErrors = <String, String>{};
    String? message;
    String? code;

    if (body is Map) {
      code = body['code']?.toString();

      // Sent.dm provider/config errors.
      // DRF's APIException turns every value into a string ("False").
      final failed = body['success'] == false || body['success'] == 'False';
      if (failed && body['message'] is String) {
        final hint = body['hint'];
        message = hint is String && hint.isNotEmpty
            ? hint
            : body['message'] as String;
      }

      final detail = body['detail'];
      if (detail is String) {
        message ??= detail;
      } else if (detail is Map) {
        _collect(detail, fieldErrors);
      }

      _collect(
        body,
        fieldErrors,
        skip: {..._metaKeys, 'detail', 'message', 'hint'},
      );

      // Readiness errors carry per-field explanations.
      final messages = body['messages'];
      if (messages is Map) {
        messages.forEach((k, v) {
          if (v is String) fieldErrors.putIfAbsent(k.toString(), () => v);
        });
      }

      if (message == null && fieldErrors.isNotEmpty) {
        final entry = fieldErrors.entries.firstWhere(
          (e) => e.key == 'non_field_errors',
          orElse: () => fieldErrors.entries.first,
        );
        message = _describe(entry.key, entry.value);
      }
    } else if (body is List && body.isNotEmpty) {
      message = body.first.toString();
    }

    return ApiException(
      statusCode: statusCode,
      message: message ?? _fallback(statusCode),
      fieldErrors: fieldErrors,
      code: code,
      body: body,
    );
  }

  static ApiException network([Object? error]) => const ApiException(
    message: 'No connection. Check your internet and try again.',
  );

  static ApiException timeout() => const ApiException(
    message: 'The server took too long to respond. Please try again.',
  );

  static void _collect(
    Map source,
    Map<String, String> into, {
    Set<String> skip = const {},
  }) {
    source.forEach((key, value) {
      final k = key.toString();
      if (skip.contains(k)) return;
      final msg = _firstMessage(value);
      if (msg != null) into.putIfAbsent(k, () => msg);
    });
  }

  static String? _firstMessage(dynamic value) {
    if (value is String) return value;
    if (value is List && value.isNotEmpty) return _firstMessage(value.first);
    return null;
  }

  static String _describe(String field, String msg) {
    const generic = [
      'This field',
      'Ensure this field',
      'Enter a valid',
      'Must be',
      '"',
    ];
    if (field == 'non_field_errors' || !generic.any(msg.startsWith)) {
      return msg;
    }
    final label = field.replaceAll('_', ' ');
    return '${label[0].toUpperCase()}${label.substring(1)}: $msg';
  }

  static String _fallback(int statusCode) {
    if (statusCode == 401) {
      return 'Your session has expired. Please log in again.';
    }
    if (statusCode == 402) return "You're out of leads.";
    if (statusCode == 403) return 'You do not have access to this feature.';
    if (statusCode == 404) return 'The requested item was not found.';
    if (statusCode >= 500) {
      return 'Something went wrong on our side. Please try again.';
    }
    return 'Request failed. Please try again.';
  }
}
