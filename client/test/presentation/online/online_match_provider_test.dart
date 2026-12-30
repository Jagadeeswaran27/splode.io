import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/data/services/online_ws_service.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';

class _FakeGoTrueClient implements GoTrueClient {
  final Session? session;
  _FakeGoTrueClient(this.session);

  @override
  Session? get currentSession => session;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSupabaseClient implements SupabaseClient {
  @override
  final GoTrueClient auth;
  _FakeSupabaseClient(this.auth);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWsService extends OnlineWsService {
  final _controller = StreamController<OnlineWsEvent>.broadcast();

  @override
  Stream<OnlineWsEvent> get events => _controller.stream;

  void emit(String type, Map<String, dynamic> payload) {
    _controller.add(OnlineWsEvent(type: type, payload: payload));
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

class _TestableMatchNotifier extends OnlineMatchNotifier {
  void enterConnecting() {
    state = state.copyWith(phase: OnlineMatchPhase.connecting);
  }

  void enterQueued() {
    state = state.copyWith(phase: OnlineMatchPhase.queued, queueSize: 2);
  }
}

void main() {
  group('OnlineMatchNotifier queue.status race handling', () {
    test('ignores initial on-connect idle greeting while connecting', () async {
      final ws = _FakeWsService();
      late _TestableMatchNotifier notifier;

      final container = ProviderContainer(
        overrides: [
          onlineWsServiceProvider.overrideWith((ref) {
            ref.onDispose(ws.dispose);
            return ws;
          }),
          onlineMatchProvider.overrideWith(() {
            notifier = _TestableMatchNotifier();
            return notifier;
          }),
        ],
      );
      addTearDown(container.dispose);

      // Trigger provider initialization.
      container.read(onlineMatchProvider);
      notifier.enterConnecting();

      // Server sends initial greeting on fresh WebSocket connect.
      ws.emit('queue.status', {'status': 'idle', 'queue_size': 2});
      await Future<void>.delayed(Duration.zero);

      final afterIdle = container.read(onlineMatchProvider);
      expect(afterIdle.phase, OnlineMatchPhase.connecting);
      expect(afterIdle.queueSize, 2);

      // Server responds to queue.join.
      ws.emit('queue.status', {'status': 'queued', 'queue_size': 3});
      await Future<void>.delayed(Duration.zero);

      final afterQueued = container.read(onlineMatchProvider);
      expect(afterQueued.phase, OnlineMatchPhase.queued);
      expect(afterQueued.queueSize, 3);
    });

    test('resets connecting back to idle on server error', () async {
      final ws = _FakeWsService();
      late _TestableMatchNotifier notifier;

      final container = ProviderContainer(
        overrides: [
          onlineWsServiceProvider.overrideWith((ref) {
            ref.onDispose(ws.dispose);
            return ws;
          }),
          onlineMatchProvider.overrideWith(() {
            notifier = _TestableMatchNotifier();
            return notifier;
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(onlineMatchProvider);
      notifier.enterConnecting();

      ws.emit('error', {'code': 'invalid_pool', 'message': 'bad pool'});
      await Future<void>.delayed(Duration.zero);

      final afterError = container.read(onlineMatchProvider);
      expect(afterError.phase, OnlineMatchPhase.idle);
      expect(afterError.errorMessage, 'bad pool');
    });

    test('defers match.over overlay until winning chain reaction finishes',
        () async {
      final ws = _FakeWsService();
      final container = ProviderContainer(
        overrides: [
          onlineWsServiceProvider.overrideWith((ref) {
            ref.onDispose(ws.dispose);
            return ws;
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(onlineMatchProvider);

      Map<String, dynamic> boardState({
        required int orbCount,
        bool isGameOver = false,
        String? winner,
      }) =>
          {
            'rows': 2,
            'cols': 2,
            'players': ['u-1', 'u-2'],
            'current_player_index': 0,
            'is_game_over': isGameOver,
            'winner': ?winner,
            'turn_count': 3,
            'board': [
              [
                {'owner_id': 'u-1', 'orb_count': orbCount},
                {'orb_count': 0},
              ],
              [
                {'orb_count': 0},
                {'orb_count': 0},
              ],
            ],
          };

      final snap = {
        'match_id': 'm-1',
        'mode': 'ranked',
        'turn_seconds': 30,
        'turn_deadline_ms': 0,
        'players': [
          {
            'user_id': 'u-1',
            'username': 'Arun',
            'seat_index': 0,
            'color': '#F43F5E',
            'rating': 1200,
          },
          {
            'user_id': 'u-2',
            'username': 'Maya',
            'seat_index': 1,
            'color': '#06B6D4',
            'rating': 1200,
          },
        ],
        'state': boardState(orbCount: 1, isGameOver: true, winner: 'u-1'),
      };

      ws.emit('match.move_applied', {
        'snapshot': snap,
        'frames': [
          boardState(orbCount: 2),
          boardState(orbCount: 0),
          boardState(orbCount: 1, isGameOver: true, winner: 'u-1'),
        ],
      });
      ws.emit('match.over', {
        'snapshot': snap,
        'result': {
          'match_id': 'm-1',
          'mode': 'ranked',
          'winner_id': 'u-1',
          'end_reason': 'elimination',
          'turn_count': 3,
          'players': [
            {
              'user_id': 'u-1',
              'result': 'win',
              'rating_before': 1200,
              'rating_after': 1216,
              'rating_delta': 16,
            },
            {
              'user_id': 'u-2',
              'result': 'loss',
              'rating_before': 1200,
              'rating_after': 1184,
              'rating_delta': -16,
            },
          ],
        },
      });

      await Future<void>.delayed(const Duration(milliseconds: 50));
      final during = container.read(onlineMatchProvider);
      expect(during.isAnimating, isTrue);
      expect(during.phase, isNot(OnlineMatchPhase.finished));
      expect(during.result, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 1250));
      final after = container.read(onlineMatchProvider);
      expect(after.isAnimating, isFalse);
      expect(after.phase, OnlineMatchPhase.finished);
      expect(after.result?.winnerId, 'u-1');
    });

    test('never shows spectating in 2-player matches or during animation', () {
      final twoPlayerElim = OnlineMatchSnapshot.fromJson({
        'match_id': 'm-2p',
        'mode': 'casual',
        'room_code': '12345',
        'turn_seconds': 30,
        'turn_deadline_ms': 0,
        'players': const [
          {
            'user_id': 'u-1',
            'username': 'A',
            'seat_index': 0,
            'color': '#D4A44C',
            'rating': 1200,
          },
          {
            'user_id': 'u-2',
            'username': 'B',
            'seat_index': 1,
            'color': '#F5F0E8',
            'rating': 1200,
          },
        ],
        'state': {
          'rows': 2,
          'cols': 2,
          'players': const ['u-1', 'u-2'],
          'current_player_index': 0,
          'eliminated_players': const ['u-2'],
          'is_game_over': false,
          'turn_count': 4,
          'board': const [
            [
              {'owner_id': 'u-1', 'orb_count': 1},
              {'owner_id': null, 'orb_count': 0},
            ],
            [
              {'owner_id': null, 'orb_count': 0},
              {'owner_id': null, 'orb_count': 0},
            ],
          ],
        },
      });
      final twoPlayerState = OnlineMatchState(
        phase: OnlineMatchPhase.playing,
        myUserId: 'u-2',
        snapshot: twoPlayerElim,
        displayState: twoPlayerElim.state,
      );
      expect(twoPlayerState.isSpectating, isFalse);

      final threePlayerElim = OnlineMatchSnapshot.fromJson({
        'match_id': 'm-3p',
        'mode': 'casual',
        'room_code': '67890',
        'turn_seconds': 30,
        'turn_deadline_ms': 0,
        'players': const [
          {
            'user_id': 'u-1',
            'username': 'A',
            'seat_index': 0,
            'color': '#D4A44C',
            'rating': 1200,
          },
          {
            'user_id': 'u-2',
            'username': 'B',
            'seat_index': 1,
            'color': '#F5F0E8',
            'rating': 1200,
          },
          {
            'user_id': 'u-3',
            'username': 'C',
            'seat_index': 2,
            'color': '#14B8A6',
            'rating': 1200,
          },
        ],
        'state': {
          'rows': 2,
          'cols': 2,
          'players': const ['u-1', 'u-2', 'u-3'],
          'current_player_index': 0,
          'eliminated_players': const ['u-2'],
          'is_game_over': false,
          'turn_count': 4,
          'board': const [
            [
              {'owner_id': 'u-1', 'orb_count': 1},
              {'owner_id': null, 'orb_count': 0},
            ],
            [
              {'owner_id': null, 'orb_count': 0},
              {'owner_id': 'u-3', 'orb_count': 1},
            ],
          ],
        },
      });
      final stillAnimating = OnlineMatchState(
        phase: OnlineMatchPhase.playing,
        myUserId: 'u-2',
        snapshot: threePlayerElim,
        displayState: threePlayerElim.state.copyWith(eliminatedPlayers: const []),
        isAnimating: true,
      );
      expect(stillAnimating.isSpectating, isFalse);

      final animationDone = stillAnimating.copyWith(
        displayState: () => threePlayerElim.state,
        isAnimating: false,
      );
      expect(animationDone.isSpectating, isTrue);
    });

    test('populates myUserId on match.found when bypassing startQueue',
        () async {
      final ws = _FakeWsService();
      final user = User(
        id: 'u-challenger',
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-12-27T00:00:00.000Z',
      );
      final fakeSb = _FakeSupabaseClient(
        _FakeGoTrueClient(
          Session(
            accessToken: 'tok',
            tokenType: 'bearer',
            user: user,
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(fakeSb),
          onlineWsServiceProvider.overrideWith((ref) {
            ref.onDispose(ws.dispose);
            return ws;
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(onlineMatchProvider);

      ws.emit('match.found', {
        'snapshot': {
          'match_id': 'm-duel',
          'mode': 'casual',
          'turn_seconds': 30,
          'turn_deadline_ms': 0,
          'players': [
            {
              'user_id': 'u-challenger',
              'username': 'Jagadeeswaran',
              'seat_index': 0,
              'color': '#D4A44C',
              'rating': 1223,
            },
            {
              'user_id': 'u-guest',
              'username': 'Guest_6894a',
              'seat_index': 1,
              'color': '#F5F0E8',
              'rating': 1200,
            },
          ],
          'state': {
            'rows': 2,
            'cols': 2,
            'players': ['u-challenger', 'u-guest'],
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

      final matchState = container.read(onlineMatchProvider);
      expect(matchState.myUserId, 'u-challenger');
      expect(matchState.isMyTurn, isTrue);
    });

    test('cancels active search immediately when connectivity drops', () async {
      final ws = _FakeWsService();
      final connectivity = StreamController<bool>.broadcast();
      late _TestableMatchNotifier notifier;

      final container = ProviderContainer(
        overrides: [
          connectivityProvider.overrideWith((ref) => connectivity.stream),
          onlineWsServiceProvider.overrideWith((ref) {
            ref.onDispose(ws.dispose);
            return ws;
          }),
          onlineMatchProvider.overrideWith(() {
            notifier = _TestableMatchNotifier();
            return notifier;
          }),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await connectivity.close();
      });

      container.listen(onlineMatchProvider, (_, _) {});
      connectivity.add(true);
      await pumpEventQueue();
      expect(container.read(connectivityProvider).value, isTrue);
      notifier.enterQueued();

      connectivity.add(false);
      await pumpEventQueue();
      expect(container.read(connectivityProvider).value, isFalse);

      final afterDrop = container.read(onlineMatchProvider);
      expect(afterDrop.phase, OnlineMatchPhase.idle);
      expect(afterDrop.queueSize, 0);
      expect(afterDrop.errorMessage, 'Internet disconnected. Search canceled.');
    });

    test('handles session.replaced cleanly while queued', () async {
      final ws = _FakeWsService();
      late _TestableMatchNotifier notifier;

      final container = ProviderContainer(
        overrides: [
          onlineWsServiceProvider.overrideWith((ref) {
            ref.onDispose(ws.dispose);
            return ws;
          }),
          onlineMatchProvider.overrideWith(() {
            notifier = _TestableMatchNotifier();
            return notifier;
          }),
        ],
      );
      addTearDown(container.dispose);

      container.listen(onlineMatchProvider, (_, _) {});
      notifier.enterQueued();

      ws.emit('session.replaced', {
        'code': 'session_replaced',
        'message': 'Your account was connected from another device.',
      });
      await pumpEventQueue();

      final after = container.read(onlineMatchProvider);
      expect(after.phase, OnlineMatchPhase.idle);
      expect(after.queueSize, 0);
      expect(after.isReconnecting, isFalse);
      expect(
        after.errorMessage,
        'Search canceled — account active on another device.',
      );
    });
  });
}
