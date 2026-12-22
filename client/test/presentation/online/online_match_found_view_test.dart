import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/online/widgets/online_match_arena_card.dart';

OnlineMatchSnapshot _sampleSnapshot() => OnlineMatchSnapshot(
  matchId: 'm-1',
  mode: 'ranked',
  turnSeconds: 30,
  turnDeadlineMs: 0,
  players: const [
    OnlinePlayer(
      userId: 'u-2',
      username: 'Maya',
      seatIndex: 0,
      color: Color(0xFF06B6D4),
      rating: 1280,
    ),
    OnlinePlayer(
      userId: 'u-1',
      username: 'Arun',
      seatIndex: 1,
      color: Color(0xFFF43F5E),
      rating: 1240,
    ),
  ],
  state: GameState(
    board: List.generate(
      6,
      (_) => List.generate(4, (_) => const Cell()),
    ),
    rows: 6,
    cols: 4,
    players: const ['u-2', 'u-1'],
    currentPlayerIndex: 0,
    isGameOver: false,
    turnCount: 0,
  ),
);

void main() {
  testWidgets(
    'OnlineMatchArenaCard morphs in-place from Searching to Match Found',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF111111),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: OnlineMatchArenaCard(
                  isMatched: false,
                  username: 'Arun',
                  blastPoints: 1240,
                  mode: OnlineMode.ranked,
                  grid: OnlineGridOption.small,
                  timeControl: OnlineTimeControl.rapid,
                  elapsedSeconds: 4,
                  onCancel: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('FINDING MATCH'), findsOneWidget);
      expect(find.text('Searching…'), findsOneWidget);
      expect(find.text('0:04'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      // Flip the SAME mounted card to matched state.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF111111),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: OnlineMatchArenaCard(
                  isMatched: true,
                  username: 'Arun',
                  blastPoints: 1240,
                  mode: OnlineMode.ranked,
                  grid: OnlineGridOption.small,
                  timeControl: OnlineTimeControl.rapid,
                  elapsedSeconds: 4,
                  onCancel: () {},
                  snapshot: _sampleSnapshot(),
                  myUserId: 'u-1',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1050));

      expect(find.text('MATCH FOUND'), findsOneWidget);
      expect(find.text('YOU'), findsOneWidget);
      expect(find.text('OPPONENT'), findsOneWidget);
      expect(find.text('Arun'), findsOneWidget);
      expect(find.text('1240 BP'), findsOneWidget);
      expect(find.text('Maya'), findsOneWidget);
      expect(find.text('1280 BP'), findsOneWidget);
      expect(find.text('MOVES FIRST'), findsOneWidget);
      expect(find.text('RANKED · 6×4 · 30s'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('ENTERING ARENA'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('OnlineMatchArenaCard renders cleanly on narrow mobile (320px)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF111111),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: OnlineMatchArenaCard(
                isMatched: true,
                username: 'Arun',
                blastPoints: 1240,
                mode: OnlineMode.ranked,
                grid: OnlineGridOption.small,
                timeControl: OnlineTimeControl.rapid,
                elapsedSeconds: 4,
                onCancel: () {},
                snapshot: _sampleSnapshot(),
                myUserId: 'u-1',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1050));

    expect(tester.takeException(), isNull);
  });
}
