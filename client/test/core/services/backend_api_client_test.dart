import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:client/core/services/backend_api_client.dart';

void main() {
  group('BackendApiClient', () {
    test('checkReady returns parsed JSON on 200', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:8080/readyz');
        return http.Response(
          jsonEncode({'status': 'ok', 'supabase': 'ok'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final api = BackendApiClient(
        baseUrl: 'http://localhost:8080',
        accessTokenProvider: () => null,
        httpClient: mockClient,
      );

      final result = await api.checkReady();
      expect(result['status'], 'ok');
      expect(result['supabase'], 'ok');
    });

    test('checkReady throws BackendApiException on 503', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({'status': 'error', 'supabase': 'unreachable'}),
          503,
        );
      });

      final api = BackendApiClient(
        baseUrl: 'http://localhost:8080',
        accessTokenProvider: () => null,
        httpClient: mockClient,
      );

      expect(
        () => api.checkReady(),
        throwsA(
          isA<BackendApiException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.message, 'message', 'unreachable'),
        ),
      );
    });

    test('fetchCurrentUser sends Bearer token and decodes user', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:8080/me');
        expect(request.headers['Authorization'], 'Bearer test-jwt');
        return http.Response(
          jsonEncode({'id': 'u-1', 'role': 'authenticated'}),
          200,
        );
      });

      final api = BackendApiClient(
        baseUrl: 'http://localhost:8080',
        accessTokenProvider: () => 'test-jwt',
        httpClient: mockClient,
      );

      final user = await api.fetchCurrentUser();
      expect(user['id'], 'u-1');
    });

    test('fetchCurrentUser throws when access token is missing', () async {
      final api = BackendApiClient(
        baseUrl: 'http://localhost:8080',
        accessTokenProvider: () => null,
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );

      expect(
        () => api.fetchCurrentUser(),
        throwsA(isA<BackendApiException>()),
      );
    });
  });
}
