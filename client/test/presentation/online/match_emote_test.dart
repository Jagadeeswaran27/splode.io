import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/data/services/online_ws_service.dart';
import 'package:client/domain/models/match_emote.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/widgets/match_emote_bubble.dart';
import 'package:client/presentation/online/widgets/match_emote_picker.dart';

class _FakeWsService extends OnlineWsService {
  final _controller = StreamController<OnlineWsEvent>.broadcast();
  final List<String> sentEmotes = [];

  @override
  Stream<OnlineWsEvent> get events => _controller.stream;

  @override
  void sendEmote({required String matchId, required String emoteId}) {
    sentEmotes.add('$matchId:$emoteId');
  }

  void emit(String type, Map<String, dynamic> payload) {
    _controller.add(OnlineWsEvent(type: type, payload: payload));
  }

  @override
  Future<void> dispose() async => _controller.close();
}

void main() {
  test('MatchEmote.fromId resolves known IDs and rejects unknown', () {
    expect(MatchEmote.fromId('boom'), MatchEmote.boom);
    expect(MatchEmote.fromId('mind_blown'), MatchEmote.mindBlown);
    expect(MatchEmote.fromId('free_text'), isNull);
    expect(MatchEmote.fromId(null), isNull);
  });

  test('OnlineMatchNotifier throttles sendEmote and displays received emotes',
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
    ws.emit('match.found', {
      'snapshot': {
        'match_id': 'm-emote',
        'mode': 'casual',
        'turn_seconds': 30,
        'turn_deadline_ms': 0,
        'players': [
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

    final notifier = container.read(onlineMatchProvider.notifier);
    expect(notifier.sendEmote(MatchEmote.boom), isTrue);
    expect(notifier.sendEmote(MatchEmote.crown), isFalse); // cooldown active
    expect(ws.sentEmotes, ['m-emote:boom']);

    ws.emit('match.emote', {
      'match_id': 'm-emote',
      'user_id': 'u-2',
      'emote_id': 'popcorn',
    });
    await pumpEventQueue();

    final active = container.read(onlineMatchProvider).activeEmote;
    expect(active?.userId, 'u-2');
    expect(active?.emote, MatchEmote.popcorn);
  });

  testWidgets('MatchEmoteSheet selects emote and MatchEmoteBubble renders', (
    tester,
  ) async {
    MatchEmote? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              MatchEmoteSheet(onSelect: (e) => picked = e),
              const MatchEmoteBubble(
                event: ActiveEmoteEvent(
                  seq: 1,
                  matchId: 'm-1',
                  userId: 'u-1',
                  emote: MatchEmote.mindBlown,
                ),
                accentColor: SplodeColors.gold,
                alignLeft: true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.descendant(
        of: find.byType(MatchEmoteBubble),
        matching: find.text('Big Brain'),
      ),
      findsOneWidget,
    );
    expect(find.text('BOOM!'), findsOneWidget);
    await tester.tap(find.text('BOOM!'));
    expect(picked, MatchEmote.boom);
    expect(tester.takeException(), isNull);
  });
}
