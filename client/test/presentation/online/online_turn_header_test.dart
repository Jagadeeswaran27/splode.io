import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/widgets/online_turn_header.dart';

class _StubOnlineMatchNotifier extends OnlineMatchNotifier {
  final OnlineMatchState _initial;

  _StubOnlineMatchNotifier(this._initial);

  @override
  OnlineMatchState build() => _initial;
}

OnlineMatchSnapshot _fourPlayerSnapshot() {
  final state = GameEngine.createInitialState(
    9,
    6,
    const ['p1', 'p2', 'p3', 'p4'],
  ).copyWith(eliminatedPlayers: const ['p4']);
  return OnlineMatchSnapshot(
    matchId: 'room-m1',
    mode: 'casual',
    roomCode: '72066',
    turnSeconds: 30,
    turnDeadlineMs: DateTime.now().millisecondsSinceEpoch + 23000,
    players: const [
      OnlinePlayer(
        userId: 'p1',
        username: 'Jagadeeswaran M',
        seatIndex: 0,
        color: Color(0xFFD4A44C),
        rating: 1218,
      ),
      OnlinePlayer(
        userId: 'p2',
        username: 'Guest_0abe8',
        seatIndex: 1,
        color: Color(0xFFF5F0E8),
        rating: 1200,
      ),
      OnlinePlayer(
        userId: 'p3',
        username: 'Priya',
        seatIndex: 2,
        color: Color(0xFF14B8A6),
        rating: 1205,
      ),
      OnlinePlayer(
        userId: 'p4',
        username: 'Rival',
        seatIndex: 3,
        color: Color(0xFFF43F5E),
        rating: 1190,
      ),
    ],
    state: state,
  );
}

void main() {
  testWidgets(
    'shows single active-player pill for 4p and opens 2x2 roster popover on tap',
    (tester) async {
      final snap = _fourPlayerSnapshot();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            onlineMatchProvider.overrideWith(
              () => _StubOnlineMatchNotifier(
                OnlineMatchState(
                  phase: OnlineMatchPhase.playing,
                  myUserId: 'p3',
                  snapshot: snap,
                  displayState: snap.state,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: OnlineTurnHeader(snapshot: snap, myUserId: 'p3'),
            ),
          ),
        ),
      );
      await tester.pump();

      // Collapsed pill shows only the active player and stays compact.
      expect(find.text('Jagadeeswaran M'), findsOneWidget);
      expect(find.text('Guest_0abe8'), findsNothing);
      expect(find.text('Priya (You)'), findsNothing);
      expect(find.text('Rival'), findsNothing);
      expect(tester.getSize(find.byType(OnlineTurnHeader)).height, lessThan(60));

      // Tap pill to expand floating 2x2 roster popover.
      await tester.tap(find.text('Jagadeeswaran M'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('PLAYERS'), findsOneWidget);
      expect(find.text('3/4 ALIVE'), findsOneWidget);
      expect(find.text('Guest_0abe8'), findsOneWidget);
      expect(find.text('Priya (You)'), findsOneWidget);
      expect(find.text('Rival'), findsOneWidget);
      expect(find.text('OUT'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('PLAYERS'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
