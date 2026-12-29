import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/widgets/archive_list_skeleton.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/game/screens/battle_archive_screen.dart';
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
  testWidgets('switches smoothly between ONLINE and BOT tabs on 320px', (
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

    int onlineBuildCount = 0;
    int botBuildCount = 0;
    late _StubBotHistoryNotifier botNotifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineHistoryProvider.overrideWith(() {
            onlineBuildCount++;
            return _StubOnlineHistoryNotifier(
              OnlineHistoryListState(matches: [onlineMatch]),
            );
          }),
          botMatchHistoryProvider.overrideWith(() {
            botBuildCount++;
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

    expect(onlineBuildCount, 1);
    expect(botBuildCount, 0);

    expect(find.text('BATTLE ARCHIVE'), findsOneWidget);
    expect(find.byTooltip('What gets saved'), findsNothing);
    expect(find.text('vs Rival'), findsOneWidget);
    expect(find.text('RANKED'), findsOneWidget);

    await tester.tap(find.text('BOT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byTooltip('What gets saved'), findsOneWidget);
    expect(find.text('vs Hard Bot'), findsOneWidget);
    // One for the tab label, one for the legacy card metadata badge.
    expect(find.text('BOT'), findsNWidgets(2));
    expect(find.text('Filters'), findsOneWidget);

    await tester.tap(find.text('Filters'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('DIFFICULTY'), findsOneWidget);
    expect(find.text('DATE'), findsOneWidget);
    expect(find.text('Last 7 Days'), findsOneWidget);
    await tester.tap(find.text('Expert'));
    await tester.tap(find.text('Last 7 Days'));
    await tester.tap(find.text('APPLY FILTERS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Expert'), findsOneWidget);
    expect(find.text('Last 7d'), findsOneWidget);
    expect(find.text('2 filters active'), findsOneWidget);

    await tester.tap(find.byTooltip('What gets saved'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('What Gets Saved'), findsOneWidget);
    expect(find.text('SAVED'), findsOneWidget);
    expect(find.text('NOT SAVED'), findsOneWidget);
    await tester.tap(find.text('GOT IT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('What Gets Saved'), findsNothing);

    // Switching tabs back and forth (via tap and swipe) must not dispose providers.
    await tester.tap(find.text('ONLINE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Search opponent or room code'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-280, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byTooltip('What gets saved'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(280, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byTooltip('What gets saved'), findsNothing);

    expect(onlineBuildCount, 1);
    expect(botBuildCount, 1);
    expect(botNotifier.loadMoreCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows ArchiveListSkeleton while loading', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineHistoryProvider.overrideWith(
            () => _StubOnlineHistoryNotifier(
              const OnlineHistoryListState(isLoading: true),
            ),
          ),
          botMatchHistoryProvider.overrideWith(
            () => _StubBotHistoryNotifier(
              const BotHistoryListState(isLoading: true),
            ),
          ),
        ],
        child: const MaterialApp(home: BattleArchiveScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(ArchiveListSkeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('BOT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(ArchiveListSkeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
