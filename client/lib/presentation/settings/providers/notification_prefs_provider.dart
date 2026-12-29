import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/push_notification_service.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';

/// Persisted push notification preferences stored on `public.profiles`.
class NotificationPrefs extends Equatable {
  final bool friendRequests;
  final bool matchInvites;
  final bool isLoading;

  const NotificationPrefs({
    this.friendRequests = true,
    this.matchInvites = true,
    this.isLoading = false,
  });

  NotificationPrefs copyWith({
    bool? friendRequests,
    bool? matchInvites,
    bool? isLoading,
  }) {
    return NotificationPrefs(
      friendRequests: friendRequests ?? this.friendRequests,
      matchInvites: matchInvites ?? this.matchInvites,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  @override
  List<Object> get props => [friendRequests, matchInvites, isLoading];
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
    try {
      final row = await ref
          .read(supabaseClientProvider)
          .from('profiles')
          .select('notify_friend_requests, notify_match_invites')
          .eq('id', userId)
          .maybeSingle();

      if (!ref.mounted) return;
      if (row == null) {
        state = state.copyWith(isLoading: false);
        return;
      }
      state = NotificationPrefs(
        friendRequests: row['notify_friend_requests'] as bool? ?? true,
        matchInvites: row['notify_match_invites'] as bool? ?? true,
      );
    } catch (e) {
      AppLogger.warn(
        'NotificationPrefsNotifier',
        'Failed to load notification prefs',
        error: e,
      );
      if (ref.mounted) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> setFriendRequests(bool enabled) async {
    await _save(state.copyWith(friendRequests: enabled), askPerm: enabled);
  }

  Future<void> setMatchInvites(bool enabled) async {
    await _save(state.copyWith(matchInvites: enabled), askPerm: enabled);
  }

  Future<void> _save(NotificationPrefs next, {required bool askPerm}) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final previous = state;
    state = next;

    if (askPerm) {
      final push = ref.read(pushNotificationServiceProvider);
      await push.requestPermission();
      unawaited(push.syncTokenForUser(user.id));
    }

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
