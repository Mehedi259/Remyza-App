import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:remyza/core/errors/app_exceptions.dart';
import 'package:remyza/data/datasources/api_client.dart';

import '../../mocks/mock_storage_service.dart';

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  const base = 'https://api.test/api/v1';

  test('adds bearer token, query and trailing-slash path', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return _json(200, {'count': 0, 'results': []});
    });
    final api = ApiClient(
      MockStorageService(loggedIn: true),
      client: client,
      baseUrl: base,
    );

    await api.get('/leads/', query: {'stage': 'hot', 'search': null, 'page': 1});

    expect(captured.url.toString(), '$base/leads/?stage=hot&page=1');
    expect(captured.headers['Authorization'], 'Bearer test-access');
  });

  test('refreshes once on token_not_valid, stores rotated tokens and retries', () async {
    final storage = MockStorageService(loggedIn: true);
    var leadCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/auth/token/refresh/')) {
        expect(jsonDecode(request.body), {'refresh': 'test-refresh'});
        return _json(200, {
          'success': true,
          'data': {'access': 'new-access', 'refresh': 'new-refresh'},
        });
      }
      leadCalls++;
      if (request.headers['Authorization'] == 'Bearer test-access') {
        return _json(401, {'detail': 'expired', 'code': 'token_not_valid'});
      }
      return _json(200, {'total': 3});
    });
    final api = ApiClient(storage, client: client, baseUrl: base);

    final body = await api.get('/leads/stats/');

    expect(body, {'total': 3});
    expect(leadCalls, 2);
    expect(storage.accessToken, 'new-access');
    expect(storage.refreshToken, 'new-refresh');
  });

  test('clears the session when the refresh token is rejected', () async {
    final storage = MockStorageService(loggedIn: true);
    var expired = false;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/auth/token/refresh/')) {
        return _json(401, {'detail': 'Token is blacklisted', 'code': 'token_not_valid'});
      }
      return _json(401, {'detail': 'expired', 'code': 'token_not_valid'});
    });
    final api = ApiClient(storage, client: client, baseUrl: base)
      ..onSessionExpired = () => expired = true;

    await expectLater(api.get('/me/'), throwsA(isA<ApiException>()));
    expect(expired, isTrue);
    expect(storage.hasSession, isFalse);
  });

  test('unwrap returns data for enveloped responses only', () {
    expect(ApiClient.unwrap({'success': true, 'data': {'a': 1}}), {'a': 1});
    expect(ApiClient.unwrap({'count': 1, 'results': []}), {'count': 1, 'results': []});
  });
}
