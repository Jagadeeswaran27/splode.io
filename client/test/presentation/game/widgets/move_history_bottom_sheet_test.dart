import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/domain/models/move_record.dart';
import 'package:client/presentation/game/providers/game_provider.dart';
import 'package:client/presentation/game/widgets/move_history_bottom_sheet.dart';
import 'package:client/presentation/game/widgets/move_mini_grid.dart';

class _FixedMatchConfigNotifier extends MatchConfigNotifier {
  final MatchConfig initial;
  _FixedMatchConfigNotifier(this.initial);
  @override
  MatchConfig build() => initial;
}

class _FixedGameHistoryNotifier extends GameHistoryNotifier {
  final List<GameState> initial;
  _FixedGameHistoryNotifier(this.initial);
  @override
  List<GameState> build() => initial;
}

class _FixedViewIndexNotifier extends ViewIndexNotifier {
  final int initial;
  _FixedViewIndexNotifier(this.initial);
  @override
  int build() => initial;
}

void main() {
  const config = MatchConfig(
    rows: 9,
    cols: 6,
    players: [
      PlayerConfig(id: 'p1', name: 'Player 1', colorValue: 0xFFD4A44C),
      PlayerConfig(id: 'p2', name: 'Lumi Bot', colorValue: 0xFFF5F0E8, isAi: true),
    ],
  );

  group('MoveRecord helpers', () {
    test('formats grid label and tactical zone', () {
      const corner = MoveRecord(
        playerId: 'p1',
        row: 0,
        col: 0,
        turnNumber: 1,
        causedExplosion: false,
      );
      const edge = MoveRecord(
        playerId: 'p2',
        row: 0,
        col: 3,
        turnNumber: 2,
        causedExplosion: false,
      );
      const center = MoveRecord(
        playerId: 'p1',
        row: 4,
        col: 2,
        turnNumber: 3,
        causedExplosion: true,
      );

      expect(corner.toGridLabel(), 'R1 · C1');
      expect(corner.zoneLabel(9, 6), 'Corner');
      expect(edge.toGridLabel(), 'R1 · C4');
      expect(edge.zoneLabel(9, 6), 'Edge');
      expect(center.toGridLabel(), 'R5 · C3');
      expect(center.zoneLabel(9, 6), 'Center');
    });
  });

  group('MoveHistoryBottomSheet Widget Tests', () {
    testWidgets('shows empty state before any moves are played', (tester) async {
      final initial = GameEngine.createInitialState(9, 6, ['p1', 'p2']);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchConfigProvider.overrideWith(
              () => _FixedMatchConfigNotifier(config),
            ),
            gameHistoryProvider.overrideWith(
              () => _FixedGameHistoryNotifier([initial]),
            ),
            viewIndexProvider.overrideWith(() => _FixedViewIndexNotifier(0)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: MoveHistoryBottomSheet()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('MATCH REPLAY'), findsOneWidget);
      expect(find.text('No moves yet'), findsOneWidget);
      expect(
        find.text('Play a move to start building replay history.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders mini-grid, zone phrasing, and BLAST chip', (
      tester,
    ) async {
      final start = GameEngine.createInitialState(9, 6, ['p1', 'p2']);
      final after1 = GameEngine.processMove(start, 0, 0, 'p1').last;
      final after2 = after1.copyWith(
        lastMove: () => const MoveRecord(
          playerId: 'p2',
          row: 4,
          col: 2,
          turnNumber: 2,
          causedExplosion: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchConfigProvider.overrideWith(
              () => _FixedMatchConfigNotifier(config),
            ),
            gameHistoryProvider.overrideWith(
              () => _FixedGameHistoryNotifier([start, after1, after2]),
            ),
            viewIndexProvider.overrideWith(() => _FixedViewIndexNotifier(2)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: MoveHistoryBottomSheet()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('MATCH REPLAY'), findsOneWidget);
      expect(find.text('2 moves · Tap any row to inspect'), findsOneWidget);
      expect(find.byType(MoveMiniGrid), findsNWidgets(2));
      expect(find.text('Placed at R1 · C1 · Corner'), findsOneWidget);
      expect(find.text('Placed at R5 · C3 · Center'), findsOneWidget);
      expect(find.text('BLAST'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders without overflow on narrow mobile (320px)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final start = GameEngine.createInitialState(9, 6, ['p1', 'p2']);
      final after1 = start.copyWith(
        lastMove: () => const MoveRecord(
          playerId: 'p1',
          row: 0,
          col: 0,
          turnNumber: 1,
          causedExplosion: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchConfigProvider.overrideWith(
              () => _FixedMatchConfigNotifier(config),
            ),
            gameHistoryProvider.overrideWith(
              () => _FixedGameHistoryNotifier([start, after1]),
            ),
            viewIndexProvider.overrideWith(() => _FixedViewIndexNotifier(1)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: MoveHistoryBottomSheet()),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });
}
