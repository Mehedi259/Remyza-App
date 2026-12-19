import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/api_endpoints.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/errors/network_exceptions.dart';
import '../../core/interfaces/i_storage_service.dart';
import '../../core/utils/api_logger.dart';

/// Thin HTTP layer over `package:http`.
///
/// - Adds `Authorization: Bearer <access>` for authenticated calls.
/// - On a 401 `token_not_valid` it refreshes once (refresh tokens rotate, so
///   the new refresh token is stored) and retries the request. If the refresh
///   fails, tokens are cleared and [onSessionExpired] fires.
/// - Returns the decoded JSON body (or `null` for empty bodies) and throws
///   [ApiException] for anything that is not 2xx.
class ApiClient {
  ApiClient(this._storage, {http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiEndpoints.baseUrl;

  final IStorageService _storage;
  final http.Client _client;
  final String _baseUrl;

  static const _timeout = Duration(seconds: 30);
  static const _uploadTimeout = Duration(minutes: 2);

  /// Called after a failed refresh; the app routes to login.
  VoidCallback? onSessionExpired;

  Future<bool>? _refreshing;

  // ─── Public API ───────────────────────────────────────────────────────────

  /// [headers] are added to this request only; [timeout] overrides the
  /// default 30s (purchase verification uses 60s).
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
    Map<String, String>? headers,
    Duration? timeout,
  }) => _send(
    () async {
      final request = http.Request('GET', _uri(path, query));
      if (headers != null) request.headers.addAll(headers);
      return request;
    },
    auth: auth,
    timeout: timeout ?? _timeout,
  );

  Future<dynamic> post(
    String path, {
    Object? body,
    bool auth = true,
    Map<String, String>? headers,
    Duration? timeout,
  }) => _send(
    () async => _jsonRequest('POST', path, body, headers),
    auth: auth,
    timeout: timeout ?? _timeout,
  );

  Future<dynamic> patch(String path, {Object? body, bool auth = true}) =>
      _send(() async => _jsonRequest('PATCH', path, body), auth: auth);

  Future<dynamic> put(String path, {Object? body, bool auth = true}) =>
      _send(() async => _jsonRequest('PUT', path, body), auth: auth);

  Future<dynamic> delete(String path, {bool auth = true}) =>
      _send(() async => http.Request('DELETE', _uri(path)), auth: auth);

  /// Multipart request. [files] are rebuilt on retry, so pass factories.
  Future<dynamic> multipart(
    String method,
    String path, {
    Map<String, String> fields = const {},
    List<Future<http.MultipartFile> Function()> files = const [],
  }) => _send(
    () async {
      final request = http.MultipartRequest(method, _uri(path))
        ..fields.addAll(fields);
      for (final build in files) {
        request.files.add(await build());
      }
      return request;
    },
    timeout: _uploadTimeout,
  );

  /// Returns `data` for enveloped responses (`{success, message, data}`),
  /// otherwise the body itself (raw DRF responses).
  static dynamic unwrap(dynamic body) {
    if (body is Map && body.containsKey('success') && body.containsKey('data')) {
      return body['data'];
    }
    return body;
  }

  // ─── Internals ────────────────────────────────────────────────────────────

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final base = path.startsWith('http') ? Uri.parse(path) : Uri.parse('$_baseUrl$path');
    final params = <String, String>{
      ...base.queryParameters,
      if (query != null)
        for (final e in query.entries)
          if (e.value != null && e.value.toString().isNotEmpty)
            e.key: e.value.toString(),
    };
    return base.replace(queryParameters: params.isEmpty ? null : params);
  }

  http.Request _jsonRequest(
    String method,
    String path,
    Object? body, [
    Map<String, String>? headers,
  ]) {
    final request = http.Request(method, _uri(path))
      ..headers['Content-Type'] = 'application/json';
    if (headers != null) request.headers.addAll(headers);
    if (body != null) request.body = jsonEncode(body);
    return request;
  }

  Future<dynamic> _send(
    Future<http.BaseRequest> Function() build, {
    bool auth = true,
    Duration timeout = _timeout,
    bool isRetry = false,
  }) async {
    final request = await build();
    request.headers['Accept'] = 'application/json';
    final token = _storage.accessToken;
    if (auth && token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    ApiLogger.logRequest(request, isRetry: isRetry);
    final stopwatch = Stopwatch()..start();

    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException catch (e) {
      ApiLogger.logError(request, e, stopwatch.elapsed);
      throw NetworkExceptions.timeout();
    } on SocketException catch (e) {
      ApiLogger.logError(request, e, stopwatch.elapsed);
      throw NetworkExceptions.network(e);
    } on http.ClientException catch (e) {
      ApiLogger.logError(request, e, stopwatch.elapsed);
      throw NetworkExceptions.network(e);
    }

    final status = response.statusCode;
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    ApiLogger.logResponse(request, status, body, stopwatch.elapsed);

    if (status >= 200 && status < 300) {
      if (body.isEmpty) return null;
      try {
        return jsonDecode(body);
      } catch (_) {
        return body;
      }
    }

    final error = NetworkExceptions.fromResponse(status, body);
    if (status == 401 && auth && !isRetry && _storage.refreshToken != null) {
      if (await _refreshTokens()) {
        return _send(build, auth: auth, timeout: timeout, isRetry: true);
      }
      throw error;
    }
    if (status == 401 && auth && _storage.hasSession) {
      await _expireSession();
    }
    throw error;
  }

  /// Single-flight refresh so parallel 401s trigger one refresh call.
  Future<bool> _refreshTokens() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final refresh = _storage.refreshToken;
    if (refresh == null || refresh.isEmpty) return false;
    final request = http.Request('POST', _uri(ApiEndpoints.tokenRefresh))
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      })
      ..body = jsonEncode({'refresh': refresh});
    ApiLogger.logRequest(request);
    final stopwatch = Stopwatch()..start();
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      final response = await http.Response.fromStream(streamed).timeout(_timeout);
      ApiLogger.logResponse(
        request,
        response.statusCode,
        response.body,
        stopwatch.elapsed,
      );
      if (response.statusCode == 200) {
        final data = unwrap(jsonDecode(response.body));
        if (data is Map && data['access'] is String) {
          await _storage.saveTokens(
            access: data['access'] as String,
            refresh: (data['refresh'] as String?) ?? refresh,
          );
          return true;
        }
      }
      if (response.statusCode == 400 || response.statusCode == 401) {
        await _expireSession();
      }
    } catch (e) {
      ApiLogger.logError(request, e, stopwatch.elapsed);
      debugPrint('Token refresh failed: $e');
    }
    return false;
  }

  Future<void> _expireSession() async {
    await _storage.clearTokens();
    onSessionExpired?.call();
  }
}
