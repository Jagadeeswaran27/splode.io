import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/push_notification_service.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';

/// Persisted push notification preferences stored on `public.profiles`
/// alongside the current OS-level notification permission status.
class NotificationPrefs extends Equatable {
  final bool friendRequests;
  final bool matchInvites;
  final NotificationPermissionStatus permissionStatus;
  final bool isLoading;

  const NotificationPrefs({
    this.friendRequests = true,
    this.matchInvites = true,
    this.permissionStatus = NotificationPermissionStatus.notDetermined,
    this.isLoading = false,
  });

  bool get isPermissionGranted =>
      permissionStatus == NotificationPermissionStatus.granted;

  NotificationPrefs copyWith({
    bool? friendRequests,
    bool? matchInvites,
    NotificationPermissionStatus? permissionStatus,
    bool? isLoading,
  }) {
    return NotificationPrefs(
      friendRequests: friendRequests ?? this.friendRequests,
      matchInvites: matchInvites ?? this.matchInvites,
      permissionStatus: permissionStatus ?? this.permissionStatus,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  @override
  List<Object> get props => [
    friendRequests,
    matchInvites,
    permissionStatus,
    isLoading,
  ];
}

final notificationPrefsProvider =
    NotifierProvider<NotificationPrefsNotifier, NotificationPrefs>(
      NotificationPrefsNotifier.new,
    );

class NotificationPrefsNotifier extends Notifier<NotificationPrefs> {
  @override
  NotificationPrefs build() {
    final user = ref.watch(currentUserProvider);
    if (user == null) return const NotificationPrefs();

    Future.microtask(() {
      if (ref.mounted) _load(user.id);
    });
    return const NotificationPrefs(isLoading: true);
  }

  Future<void> _load(String userId) async {
    final push = ref.read(pushNotificationServiceProvider);
    final statusFuture = push.getPermissionStatus();

    try {
      final row = await ref
          .read(supabaseClientProvider)
          .from('profiles')
          .select('notify_friend_requests, notify_match_invites')
          .eq('id', userId)
          .maybeSingle();
      final status = await statusFuture;

      if (!ref.mounted) return;
      state = NotificationPrefs(
        friendRequests: row?['notify_friend_requests'] as bool? ?? true,
        matchInvites: row?['notify_match_invites'] as bool? ?? true,
        permissionStatus: status,
      );
    } catch (e) {
      final status = await statusFuture;
      AppLogger.warn(
        'NotificationPrefsNotifier',
        'Failed to load notification prefs',
        error: e,
      );
      if (ref.mounted) {
        state = state.copyWith(permissionStatus: status, isLoading: false);
      }
    }
  }

  /// Re-checks device permission status (e.g. on app resume from OS settings)
  /// and syncs the FCM token if permission was newly granted.
  Future<void> refreshPermissionStatus() async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final push = ref.read(pushNotificationServiceProvider);
    final nextStatus = await push.getPermissionStatus();
    if (!ref.mounted) return;

    final wasGranted = state.isPermissionGranted;
    if (nextStatus != state.permissionStatus) {
      state = state.copyWith(permissionStatus: nextStatus);
    }
    if (!wasGranted && nextStatus == NotificationPermissionStatus.granted) {
      unawaited(push.syncTokenForUser(user.id));
    }
  }

  /// Uses the native OS prompt when `notDetermined`, falling through to
  /// Android's app notification settings when already denied.
  Future<void> enableNotifications() async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final push = ref.read(pushNotificationServiceProvider);
    if (state.permissionStatus == NotificationPermissionStatus.notDetermined) {
      await push.requestPermission();
      final updatedStatus = await push.getPermissionStatus();
      if (!ref.mounted) return;

      state = state.copyWith(permissionStatus: updatedStatus);
      if (updatedStatus == NotificationPermissionStatus.granted) {
        unawaited(push.syncTokenForUser(user.id));
        return;
      }
    }

    await push.openNotificationSettings();
  }

  Future<void> setFriendRequests(bool enabled) async {
    if (!state.isPermissionGranted) return;
    await _save(state.copyWith(friendRequests: enabled));
  }

  Future<void> setMatchInvites(bool enabled) async {
    if (!state.isPermissionGranted) return;
    await _save(state.copyWith(matchInvites: enabled));
  }

  Future<void> _save(NotificationPrefs next) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final previous = state;
    state = next;

    try {
      await ref.read(supabaseClientProvider).rpc(
        'update_notification_preferences',
        params: {
          'p_friend_requests': next.friendRequests,
          'p_match_invites': next.matchInvites,
        },
      );
    } catch (e) {
      AppLogger.warn(
        'NotificationPrefsNotifier',
        'Failed to persist notification prefs',
        error: e,
      );
      if (ref.mounted) state = previous;
    }
  }
}
