import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/online_ws_service.dart';
import 'package:client/data/services/social_service.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/social/providers/presence_challenge_provider.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

class _FakeWsService extends OnlineWsService {
  final _controller = StreamController<OnlineWsEvent>.broadcast();
  final List<String> sentTypes = [];
  bool connected = true;
  int disconnectCalls = 0;

  @override
  bool get isConnected => connected;

  @override
  Stream<OnlineWsEvent> get events => _controller.stream;

  @override
  void send(String type, [Map<String, dynamic>? payload]) {
    sentTypes.add(type);
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls++;
    connected = false;
  }

  void emit(String type, Map<String, dynamic> payload) {
    _controller.add(OnlineWsEvent(type: type, payload: payload));
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

class _NoopSocialService extends SocialService {
  _NoopSocialService()
    : super(clientProvider: () => throw UnimplementedError());

  @override
  Future<SocialSnapshot> fetchSnapshot() async => const SocialSnapshot();

  @override
  void Function()? subscribeToFriendships({
    required String userId,
    required void Function() onChange,
    required void Function(String? deletedFriendshipId) onDelete,
  }) => null;
}

User _makeUser(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-27T00:00:00.000Z',
);

void main() {
  test('tracks presence.snapshot and presence.update lifecycle', () async {
    final ws = _FakeWsService();
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        onlineWsServiceProvider.overrideWith((ref) {
          ref.onDispose(ws.dispose);
          return ws;
        }),
        socialServiceProvider.overrideWithValue(_NoopSocialService()),
      ],
    );
    addTearDown(container.dispose);

    container.read(presenceChallengeProvider);
    await pumpEventQueue();
    expect(ws.sentTypes, contains('presence.subscribe'));

    ws.emit('presence.snapshot', {
      'statuses': {'u-2': 'online', 'u-3': 'in_match'},
    });
    await pumpEventQueue();

    var state = container.read(presenceChallengeProvider);
    expect(state.statusFor('u-2'), FriendPresenceStatus.online);
    expect(state.statusFor('u-3'), FriendPresenceStatus.inMatch);
    expect(state.statusFor('u-4'), FriendPresenceStatus.offline);

    final offlineMs = DateTime.utc(2026, 12, 30, 8, 0).millisecondsSinceEpoch;
    ws.emit('presence.update', {
      'user_id': 'u-2',
      'status': 'offline',
      'last_seen_ms': offlineMs,
    });
    await pumpEventQueue();
    state = container.read(presenceChallengeProvider);
    expect(state.statusFor('u-2'), FriendPresenceStatus.offline);
    expect(
      state.lastSeenFor('u-2')?.millisecondsSinceEpoch,
      offlineMs,
    );

    ws.emit('presence.update', {'user_id': 'u-2', 'status': 'online'});
    await pumpEventQueue();
    state = container.read(presenceChallengeProvider);
    expect(state.statusFor('u-2'), FriendPresenceStatus.online);
    expect(state.lastSeenFor('u-2'), isNull);
  });

  test('handles incoming accept -> matchStartSignal and outgoing cancel',
      () async {
    final ws = _FakeWsService();
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        onlineWsServiceProvider.overrideWith((ref) {
          ref.onDispose(ws.dispose);
          return ws;
        }),
        socialServiceProvider.overrideWithValue(_NoopSocialService()),
      ],
    );
    addTearDown(container.dispose);

    container.read(presenceChallengeProvider);
    await pumpEventQueue();

    ws.emit('challenge.incoming', {
      'challenge_id': 'c-1',
      'from_user_id': 'u-2',
      'from_username': 'Maya',
      'from_rating': 1300,
      'rows': 9,
      'cols': 6,
      'turn_seconds': 30,
      'expires_at_ms': DateTime.now().millisecondsSinceEpoch + 45000,
    });
    await pumpEventQueue();

    expect(
      container.read(presenceChallengeProvider).incomingChallenge?.fromUsername,
      'Maya',
    );

    container
        .read(presenceChallengeProvider.notifier)
        .respondIncoming(accept: true);
    expect(ws.sentTypes, contains('challenge.respond'));

    // match.found arriving right after accept must increment matchStartSignal.
    ws.emit('match.found', {
      'snapshot': {
        'match_id': 'm-1',
        'mode': 'casual',
        'turn_seconds': 30,
        'turn_deadline_ms': 0,
        'players': [
          {
            'user_id': 'u-1',
            'username': 'Hero',
            'seat_index': 0,
            'color': '#D4A44C',
            'rating': 1250,
          },
          {
            'user_id': 'u-2',
            'username': 'Maya',
            'seat_index': 1,
            'color': '#F5F0E8',
            'rating': 1300,
          },
        ],
        'state': {
          'rows': 2,
          'cols': 2,
          'players': ['u-1', 'u-2'],
          'current_player_index': 0,
          'is_game_over': false,
          'turn_count': 0,
          'board': [
            [
              {'owner_id': null, 'orb_count': 0},
              {'owner_id': null, 'orb_count': 0},
            ],
            [
              {'owner_id': null, 'orb_count': 0},
              {'owner_id': null, 'orb_count': 0},
            ],
          ],
        },
      },
    });
    await pumpEventQueue();
    expect(container.read(presenceChallengeProvider).matchStartSignal, 1);

    // Outgoing challenge sent -> cancel -> cleared.
    ws.emit('challenge.sent', {
      'challenge_id': 'c-2',
      'target_user_id': 'u-2',
      'rows': 6,
      'cols': 4,
      'turn_seconds': 15,
      'expires_at_ms': DateTime.now().millisecondsSinceEpoch + 45000,
    });
    await pumpEventQueue();
    expect(
      container.read(presenceChallengeProvider).outgoingChallenge?.challengeId,
      'c-2',
    );
    container.read(presenceChallengeProvider.notifier).cancelOutgoing();
    expect(ws.sentTypes, contains('challenge.cancel'));
    expect(container.read(presenceChallengeProvider).outgoingChallenge, isNull);
  });

  test('disconnects idle socket when moved to background', () async {
    final ws = _FakeWsService();
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        onlineWsServiceProvider.overrideWith((ref) {
          ref.onDispose(ws.dispose);
          return ws;
        }),
        socialServiceProvider.overrideWithValue(_NoopSocialService()),
      ],
    );
    addTearDown(container.dispose);

    container.read(presenceChallengeProvider);
    await pumpEventQueue();

    container.read(presenceChallengeProvider.notifier).setForeground(false);
    await pumpEventQueue();

    expect(ws.disconnectCalls, 1);
    expect(container.read(presenceChallengeProvider).statuses, isEmpty);
  });

  test('clears presence and notifies when session.replaced arrives while idle',
      () async {
    final ws = _FakeWsService();
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        onlineWsServiceProvider.overrideWith((ref) {
          ref.onDispose(ws.dispose);
          return ws;
        }),
        socialServiceProvider.overrideWithValue(_NoopSocialService()),
      ],
    );
    addTearDown(container.dispose);

    container.read(presenceChallengeProvider);
    await pumpEventQueue();
    ws.emit('presence.snapshot', {
      'statuses': {'u-2': 'online'},
    });
    await pumpEventQueue();
    expect(
      container.read(presenceChallengeProvider).statusFor('u-2'),
      FriendPresenceStatus.online,
    );

    ws.emit('session.replaced', {
      'code': 'session_replaced',
      'message': 'Your account was connected from another device.',
    });
    await pumpEventQueue();

    final state = container.read(presenceChallengeProvider);
    expect(state.statuses, isEmpty);
    expect(
      state.noticeMessage,
      'Your account was connected from another device.',
    );
  });
}
