import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/services/online_ws_service.dart';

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
  _TestableMatchNotifier(super.ref, super.ws);

  void enterConnecting() {
    state = state.copyWith(phase: OnlineMatchPhase.connecting);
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
          onlineMatchProvider.overrideWith((ref) {
            notifier = _TestableMatchNotifier(ref, ref.watch(onlineWsServiceProvider));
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
          onlineMatchProvider.overrideWith((ref) {
            notifier = _TestableMatchNotifier(ref, ref.watch(onlineWsServiceProvider));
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
  });
}
