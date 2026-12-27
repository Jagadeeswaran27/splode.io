import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/presentation/core/widgets/match_replay_sheet.dart';
import 'package:client/presentation/game/models/ai_difficulty_data.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/game/screens/bot_match_replay_screen.dart';

BotMatchRecord _sampleReplayRecord() => BotMatchRecord(
  id: 'bot-1',
  difficulty: 'hard',
  result: 'win',
  playedAt: DateTime.utc(2026, 12, 27, 12, 0),
  rows: 6,
  cols: 4,
  isRanked: true,
  bpDelta: 10,
  turnCount: 3,
  moves: const [
    BotMatchMove(playerIndex: 0, row: 0, col: 0),
    BotMatchMove(playerIndex: 1, row: 5, col: 3),
    BotMatchMove(playerIndex: 0, row: 0, col: 0),
  ],
);

void main() {
  test('BotMatchRecord round-trips moves and reconstructs history', () {
    final record = _sampleReplayRecord();
    final roundTripped = BotMatchRecord.fromJson(record.toJson());

    expect(roundTripped.id, 'bot-1');
    expect(roundTripped.hasReplay, isTrue);
    expect(roundTripped.boardLabel, '6×4');
    expect(roundTripped.bpDelta, 10);
    expect(roundTripped.moves, hasLength(3));

    final history = roundTripped.reconstructHistory();
    expect(history, hasLength(4)); // initial board + 3 moves
    expect(history.last.turnCount, 3);
    expect(history.last.lastMove?.causedExplosion, isTrue);
  });

  test('BotMatchRecord.toMatchConfig uses each bot difficulty color', () {
    for (final difficulty in AiDifficulty.values) {
      final record = BotMatchRecord(
        difficulty: difficulty.name,
        result: 'win',
        playedAt: DateTime.utc(2026, 12, 27),
      );
      final config = record.toMatchConfig();
      expect(config.players[0].colorValue, 0xFFD4A44C);
      expect(
        config.players[1].colorValue,
        kAiDifficulties[difficulty]!.color.toARGB32(),
      );
    }
  });

  test('legacy BotMatchRecord without moves parses safely', () {
    final legacy = BotMatchRecord.fromJson({
      'difficulty': 'medium',
      'result': 'loss',
      'played_at': '2026-12-27T10:00:00Z',
    });

    expect(legacy.hasReplay, isFalse);
    expect(legacy.moves, isEmpty);
    expect(legacy.bpDelta, 0);
  });

  testWidgets('lazy-loads moves for summary-only record when replay opens', (
    tester,
  ) async {
    String? fetchedId;
    final summaryOnly = BotMatchRecord(
      id: 'bot-lazy-42',
      difficulty: 'hard',
      result: 'win',
      playedAt: DateTime.utc(2026, 12, 27, 12, 0),
      rows: 6,
      cols: 4,
      isRanked: true,
      bpDelta: 10,
      turnCount: 3,
    );
    expect(summaryOnly.moves, isEmpty);
    expect(summaryOnly.hasReplay, isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          botMatchMovesFetcherProvider.overrideWithValue((id) async {
            fetchedId = id;
            return const [
              BotMatchMove(playerIndex: 0, row: 0, col: 0),
              BotMatchMove(playerIndex: 1, row: 5, col: 3),
              BotMatchMove(playerIndex: 0, row: 0, col: 0),
            ];
          }),
        ],
        child: MaterialApp(home: BotMatchReplayScreen(record: summaryOnly)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(fetchedId, 'bot-lazy-42');
    expect(find.text('FINAL POSITION'), findsOneWidget);
    expect(find.text('You vs Tactician Bot'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('steps through bot replay moves and opens MatchReplaySheet', (
    tester,
  ) async {
    final record = _sampleReplayRecord();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: BotMatchReplayScreen(record: record)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('RANKED BOT REPLAY'), findsOneWidget);
    expect(find.text('You vs Tactician Bot'), findsOneWidget);
    expect(find.text('FINAL POSITION'), findsOneWidget);
    expect(find.text('+10 BP'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.navigate_before_rounded));
    await tester.pump();
    expect(find.text('VIEWING REPLAY'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.skip_previous_rounded));
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);

    await tester.tap(find.byTooltip('Move list'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MatchReplaySheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders gracefully when legacy record has no moves', (
    tester,
  ) async {
    final legacy = BotMatchRecord(
      difficulty: 'easy',
      result: 'win',
      playedAt: DateTime.utc(2026, 12, 27),
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: BotMatchReplayScreen(record: legacy)),
      ),
    );
    await tester.pump();

    expect(
      find.text('Replay moves are not available for this match.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
