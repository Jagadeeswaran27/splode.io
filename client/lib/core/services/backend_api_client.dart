import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:client/core/config/env_config.dart';
import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';

final backendApiClientProvider = Provider<BackendApiClient>((ref) {
  final client = BackendApiClient(
    baseUrl: EnvConfig.backendUrl,
    accessTokenProvider: () =>
        ref.read(supabaseClientProvider).auth.currentSession?.accessToken,
  );
  ref.onDispose(client.dispose);
  return client;
});

class BackendApiException implements Exception {
  final String message;
  final int? statusCode;

  const BackendApiException(this.message, {this.statusCode});

  @override
  String toString() =>
      statusCode != null ? '[$statusCode] $message' : message;
}

class BackendApiClient {
  final String baseUrl;
  final String? Function() accessTokenProvider;
  final http.Client _httpClient;

  BackendApiClient({
    required this.baseUrl,
    required this.accessTokenProvider,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<Map<String, dynamic>> checkReady() async {
    final response = await _httpClient
        .get(_uri('/readyz'), headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 10));

    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> fetchCurrentUser() async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      throw const BackendApiException('Not signed in to Supabase');
    }

    final response = await _httpClient
        .get(
          _uri('/me'),
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 10));

    return _decodeObject(response);
  }

  /// Returns the signed-in player's active online match snapshot, or `null`
  /// when they are not currently in a match.
  Future<Map<String, dynamic>?> fetchActiveMatch() async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      return null;
    }

    final response = await _httpClient
        .get(
          _uri('/v1/matches/active'),
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 6));

    if (response.statusCode == 404) {
      return null;
    }
    return _decodeObject(response);
  }

  /// Returns the signed-in player's active custom room lobby, or `null`.
  Future<Map<String, dynamic>?> fetchActiveRoom() async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      return null;
    }

    final response = await _httpClient
        .get(
          _uri('/v1/rooms/active'),
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 6));

    if (response.statusCode == 404) {
      return null;
    }
    return _decodeObject(response);
  }

  /// Permanently deletes the signed-in user's account via the Go backend.
  Future<void> deleteAccount() async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      throw const BackendApiException('Not signed in to Supabase');
    }

    final response = await _httpClient
        .delete(
          _uri('/v1/account'),
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 15));

    _decodeObject(response);
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    final Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(response.body);
      body = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (e) {
      AppLogger.warn(
        'BackendApiClient',
        'Non-JSON response body (status ${response.statusCode})',
        error: e,
      );
      throw BackendApiException(
        'Invalid response from backend',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errorMsg = body['error']?.toString() ??
          body['supabase']?.toString() ??
          'Request failed';
      throw BackendApiException(errorMsg, statusCode: response.statusCode);
    }

    return body;
  }

  void dispose() {
    _httpClient.close();
  }
}
