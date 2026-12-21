import 'package:flutter/foundation.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';

class EnvConfig {
  static String get supabaseUrl {
    final url = dotenv.env['SUPABASE_URL'];
    if (url == null || url.isEmpty) {
      throw Exception('SUPABASE_URL not found in .env');
    }
    return url;
  }

  static String get supabaseAnonKey {
    final key = dotenv.env['SUPABASE_ANON_KEY'];
    if (key == null || key.isEmpty) {
      throw Exception('SUPABASE_ANON_KEY not found in .env');
    }
    return key;
  }

  static String get googleWebClientId {
    final clientId = dotenv.env['GOOGLE_WEB_CLIENT_ID'];
    if (clientId == null || clientId.isEmpty) {
      throw Exception('GOOGLE_WEB_CLIENT_ID not found in .env');
    }
    return clientId;
  }

  /// Base URL for the Splode Go backend.
  ///
  /// Reads `BACKEND_URL` from `.env` if set; otherwise falls back to the
  /// local development server (`10.0.2.2:8080` on Android, `localhost:8080` elsewhere).
  static String get backendUrl {
    final configured = dotenv.env['BACKEND_URL']?.trim();
    if (configured != null && configured.isNotEmpty) {
      return configured.endsWith('/')
          ? configured.substring(0, configured.length - 1)
          : configured;
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080';
    }
    return 'http://localhost:8080';
  }

  /// WebSocket URL derived automatically from [backendUrl].
  static String get backendWsUrl {
    final uri = Uri.parse(backendUrl);
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    return uri.replace(scheme: wsScheme, path: '${uri.path}/ws').toString();
  }
}
