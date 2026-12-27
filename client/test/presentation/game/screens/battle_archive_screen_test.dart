import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/game/screens/battle_archive_screen.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/online/providers/online_history_provider.dart';

class _StubOnlineHistoryNotifier extends OnlineHistoryNotifier {
  final OnlineHistoryListState _initial;

  _StubOnlineHistoryNotifier(this._initial);

  @override
  OnlineHistoryListState build() => _initial;

  @override
  Future<void> loadInitial() async {}
}

class _StubBotHistoryNotifier extends BotHistoryNotifier {
  final BotHistoryListState _initial;
  int loadMoreCalls = 0;

  _StubBotHistoryNotifier(this._initial);

  @override
  BotHistoryListState build() => _initial;

  @override
  Future<void> loadInitial() async {}

  @override
  Future<void> loadMore() async {
    loadMoreCalls++;
  }
}

void main() {
  testWidgets('switches smoothly between ONLINE and VS BOT tabs on 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final onlineMatch = OnlineHistoryMatch(
      id: 'm-1',
      mode: 'ranked',
      rows: 9,
      cols: 6,
      turnSeconds: 30,
      status: 'finished',
      winnerId: 'u1',
      endReason: 'elimination',
      turnCount: 10,
      startedAt: DateTime.utc(2026, 12, 25, 10, 0),
      endedAt: DateTime.utc(2026, 12, 25, 10, 3),
      players: const [
        OnlineHistoryPlayer(
          userId: 'u1',
          username: 'Hero',
          seatIndex: 0,
          colorValue: 0xFFD4A44C,
          ratingBefore: 1200,
          ratingAfter: 1215,
          ratingDelta: 15,
          result: 'win',
        ),
        OnlineHistoryPlayer(
          userId: 'u2',
          username: 'Rival',
          seatIndex: 1,
          colorValue: 0xFFF5F0E8,
          ratingBefore: 1200,
          ratingAfter: 1185,
          ratingDelta: -15,
          result: 'loss',
        ),
      ],
    );

    final botMatch = BotMatchRecord(
      difficulty: 'hard',
      result: 'win',
      playedAt: DateTime.utc(2026, 12, 25, 9, 0),
    );

    late _StubBotHistoryNotifier botNotifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineHistoryProvider.overrideWith(
            () => _StubOnlineHistoryNotifier(
              OnlineHistoryListState(matches: [onlineMatch]),
            ),
          ),
          botMatchHistoryProvider.overrideWith(() {
            botNotifier = _StubBotHistoryNotifier(
              BotHistoryListState(records: [botMatch], hasMore: true),
            );
            return botNotifier;
          }),
        ],
        child: const MaterialApp(home: BattleArchiveScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('BATTLE ARCHIVE'), findsOneWidget);
    expect(find.byTooltip('What gets saved'), findsNothing);
    expect(find.text('vs Rival'), findsOneWidget);
    expect(find.text('RANKED'), findsOneWidget);

    await tester.tap(find.text('VS BOT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byTooltip('What gets saved'), findsOneWidget);
    expect(find.text('vs Hard Bot'), findsOneWidget);
    expect(find.text('BOT'), findsOneWidget);
    expect(find.text('LOAD MORE'), findsOneWidget);

    await tester.tap(find.byTooltip('What gets saved'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('What Gets Saved'), findsOneWidget);
    expect(find.text('SAVED IN DATABASE'), findsOneWidget);
    expect(find.text('NOT SAVED'), findsOneWidget);
    await tester.tap(find.text('GOT IT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('What Gets Saved'), findsNothing);

    await tester.tap(find.text('LOAD MORE'));
    await tester.pump();
    expect(botNotifier.loadMoreCalls, 1);
    expect(tester.takeException(), isNull);
  });
}
