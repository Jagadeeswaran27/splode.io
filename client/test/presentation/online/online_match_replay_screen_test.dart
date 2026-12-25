import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/online/models/online_history_models.dart';
import 'package:client/presentation/online/providers/online_history_provider.dart';
import 'package:client/presentation/online/screens/online_match_replay_screen.dart';
import 'package:client/presentation/online/services/online_history_service.dart';

OnlineHistoryMatch _replayMatch() {
  return OnlineHistoryMatch(
    id: 'replay-1',
    mode: 'ranked',
    rows: 6,
    cols: 4,
    turnSeconds: 30,
    status: 'finished',
    winnerId: 'u1',
    endReason: 'elimination',
    turnCount: 3,
    startedAt: DateTime.utc(2026, 12, 25, 10, 0),
    endedAt: DateTime.utc(2026, 12, 25, 10, 3),
    players: const [
      OnlineHistoryPlayer(
        userId: 'u1',
        username: 'Hero',
        seatIndex: 0,
        color: Color(0xFFD4A44C),
        ratingBefore: 1200,
        ratingAfter: 1214,
        ratingDelta: 14,
        result: 'win',
      ),
      OnlineHistoryPlayer(
        userId: 'u2',
        username: 'Rival',
        seatIndex: 1,
        color: Color(0xFFF5F0E8),
        ratingBefore: 1200,
        ratingAfter: 1186,
        ratingDelta: -14,
        result: 'loss',
      ),
    ],
  );
}

List<GameState> _threeMoveHistory(OnlineHistoryMatch match) {
  return OnlineHistoryService.reconstructHistory(
    match,
    [
      OnlineHistoryMove(
        turnNumber: 1,
        userId: 'u1',
        row: 0,
        col: 0,
        causedExplosion: false,
        playedAt: DateTime.utc(2026, 12, 25, 10, 0, 10),
      ),
      OnlineHistoryMove(
        turnNumber: 2,
        userId: 'u2',
        row: 5,
        col: 3,
        causedExplosion: false,
        playedAt: DateTime.utc(2026, 12, 25, 10, 0, 20),
      ),
      OnlineHistoryMove(
        turnNumber: 3,
        userId: 'u1',
        row: 0,
        col: 0,
        causedExplosion: true,
        playedAt: DateTime.utc(2026, 12, 25, 10, 0, 30),
      ),
    ],
  );
}

void main() {
  testWidgets('steps through replay moves and opens MatchReplaySheet', (
    tester,
  ) async {
    final match = _replayMatch();
    final history = _threeMoveHistory(match);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineMatchReplayProvider(match).overrideWith((_) async => history),
        ],
        child: MaterialApp(home: OnlineMatchReplayScreen(match: match)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('FINAL POSITION'), findsOneWidget);
    expect(find.text('Move 3 · R1 · C1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.navigate_before_rounded));
    await tester.pump();
    expect(find.text('VIEWING REPLAY'), findsOneWidget);
    expect(find.text('Move 2 · R6 · C4'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.skip_previous_rounded));
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.history_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('MATCH REPLAY'), findsOneWidget);
    expect(find.text('BLAST'), findsOneWidget);

    await tester.tap(find.text('Placed at R1 · C1 · Corner').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('FINAL POSITION'), findsOneWidget);
    expect(find.text('Move 3 · R1 · C1'), findsOneWidget);
  });

  testWidgets('handles 0-move match gracefully', (tester) async {
    final match = _replayMatch();
    final emptyHistory = OnlineHistoryService.reconstructHistory(
      match,
      const [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineMatchReplayProvider(match)
              .overrideWith((_) async => emptyHistory),
        ],
        child: MaterialApp(home: OnlineMatchReplayScreen(match: match)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('No moves were recorded for this match.'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });
}
