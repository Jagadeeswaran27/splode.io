import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';

/// Device-level notification permission state used by Settings UI.
enum NotificationPermissionStatus { granted, notDetermined, denied, unsupported }

/// Parsed push payload emitted when a user taps a Splode notification.
class PushTapEvent {
  final String type;
  final Map<String, dynamic> data;

  const PushTapEvent({required this.type, required this.data});
}

/// Parsed push payload emitted when a message arrives while the app is open.
class PushForegroundEvent {
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;

  const PushForegroundEvent({
    required this.type,
    required this.title,
    required this.body,
    required this.data,
  });
}

final pushNotificationServiceProvider = Provider<PushNotificationService>((ref) {
  final service = PushNotificationService(
    clientProvider: () => ref.read(supabaseClientProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Handles Android FCM initialization, token registration, and notification taps.
/// Safely no-ops on unsupported platforms or when Firebase config is absent.
class PushNotificationService {
  static const _settingsChannel = MethodChannel('com.splode.app/settings');
  static const _autoPromptedKey = 'notif_permission_auto_prompted';

  final SupabaseClient Function() _clientProvider;

  bool _initialized = false;
  bool _available = false;
  String? _lastSyncedToken;
  String? _lastSyncedUserId;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  final _tapController = StreamController<PushTapEvent>.broadcast();
  final _foregroundController =
      StreamController<PushForegroundEvent>.broadcast();

  PushNotificationService({required this._clientProvider});

  Stream<PushTapEvent> get onTap => _tapController.stream;
  Stream<PushForegroundEvent> get onForegroundMessage =>
      _foregroundController.stream;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> ensureInitialized() async {
    if (!_isAndroid) return false;
    if (_initialized) return _available;
    _initialized = true;

    try {
      await Firebase.initializeApp();
      _available = true;

      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(_emitTap);
      _foregroundSub = FirebaseMessaging.onMessage.listen(_emitForeground);
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        Future.microtask(() => _emitTap(initial));
      }
      return true;
    } catch (e) {
      AppLogger.warn(
        'PushNotificationService',
        'Firebase init skipped or failed',
        error: e,
      );
      _available = false;
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (!await ensureInitialized()) return false;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      AppLogger.warn(
        'PushNotificationService',
        'Notification permission request failed',
        error: e,
      );
      return false;
    }
  }

  /// Checks current OS-level notification permission without prompting.
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    if (!await ensureInitialized()) {
      return NotificationPermissionStatus.unsupported;
    }
    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      return switch (settings.authorizationStatus) {
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional =>
          NotificationPermissionStatus.granted,
        AuthorizationStatus.notDetermined =>
          NotificationPermissionStatus.notDetermined,
        AuthorizationStatus.denied ||
        AuthorizationStatus.deniedPermanently =>
          NotificationPermissionStatus.denied,
      };
    } catch (e) {
      AppLogger.warn(
        'PushNotificationService',
        'Failed to read notification permission status',
        error: e,
      );
      return NotificationPermissionStatus.denied;
    }
  }

  /// Opens the device's notification settings screen for Splode.io.
  Future<bool> openNotificationSettings() async {
    if (!_isAndroid) return false;
    try {
      final opened = await _settingsChannel.invokeMethod<bool>(
        'openNotificationSettings',
      );
      return opened ?? false;
    } catch (e) {
      AppLogger.warn(
        'PushNotificationService',
        'Failed to open notification settings',
        error: e,
      );
      return false;
    }
  }

  /// Registers the current device's FCM token for [userId] and subscribes to refreshes.
  Future<void> syncTokenForUser(
    String userId, {
    bool requestOsPermission = false,
  }) async {
    if (!await ensureInitialized()) return;

    try {
      final messaging = FirebaseMessaging.instance;
      if (requestOsPermission) {
        await _maybeAutoRequestPermission(messaging);
      }
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _upsertToken(userId, token);
      }

      _tokenRefreshSub ??= messaging.onTokenRefresh.listen((newToken) {
        final activeUserId = _lastSyncedUserId ?? userId;
        if (newToken.isNotEmpty && activeUserId.isNotEmpty) {
          unawaited(_upsertToken(activeUserId, newToken));
        }
      });
    } catch (e) {
      AppLogger.warn(
        'PushNotificationService',
        'Failed to sync FCM token',
        error: e,
      );
    }
  }

  Future<void> _maybeAutoRequestPermission(FirebaseMessaging messaging) async {
    final status = await getPermissionStatus();
    if (status != NotificationPermissionStatus.notDetermined) return;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_autoPromptedKey) ?? false) return;
    await prefs.setBool(_autoPromptedKey, true);

    await messaging.requestPermission();
  }

  /// Removes this device's token before sign-out so alerts stop arriving.
  Future<void> clearCurrentToken() async {
    if (!_available) return;
    try {
      final token =
          _lastSyncedToken ?? await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _clientProvider().rpc(
          'delete_device_token',
          params: {'p_token': token},
        );
      }
    } catch (e) {
      AppLogger.warn(
        'PushNotificationService',
        'Failed to delete FCM token on sign-out',
        error: e,
      );
    } finally {
      _lastSyncedToken = null;
      _lastSyncedUserId = null;
    }
  }

  Future<void> _upsertToken(String userId, String token) async {
    if (_lastSyncedUserId == userId && _lastSyncedToken == token) return;
    await _clientProvider().rpc(
      'upsert_device_token',
      params: {'p_token': token, 'p_platform': 'android'},
    );
    _lastSyncedUserId = userId;
    _lastSyncedToken = token;
  }

  void _emitTap(RemoteMessage message) {
    final type = (message.data['type'] as String?)?.trim() ?? '';
    if (type.isEmpty || _tapController.isClosed) return;
    _tapController.add(PushTapEvent(type: type, data: message.data));
  }

  void _emitForeground(RemoteMessage message) {
    final type = (message.data['type'] as String?)?.trim() ?? '';
    final body = message.notification?.body?.trim() ?? '';
    if (type.isEmpty || body.isEmpty || _foregroundController.isClosed) return;
    _foregroundController.add(
      PushForegroundEvent(
        type: type,
        title: message.notification?.title?.trim() ?? '',
        body: body,
        data: message.data,
      ),
    );
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _openedAppSub?.cancel();
    _foregroundSub?.cancel();
    _tapController.close();
    _foregroundController.close();
  }
}
