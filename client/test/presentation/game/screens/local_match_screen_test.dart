import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/core/providers/audio_provider.dart';
import 'package:client/presentation/game/providers/game_provider.dart';
import 'package:client/presentation/game/screens/local_match_screen.dart';
import 'package:client/presentation/game/widgets/local_match_game_over_overlay.dart';

class _FakeAudioController extends Fake implements AudioController {
  @override
  Future<void> stopMusic() async {}

  @override
  Future<void> playMenuMusic() async {}
}

class _FakeGameStateNotifier extends GameStateNotifier {
  final GameState _initial;

  _FakeGameStateNotifier(this._initial);

  @override
  GameState build() => _initial;
}

void main() {
  testWidgets(
    'LocalMatchGameOverOverlay covers full screen including AppBar',
    (tester) async {
      final finished = GameEngine.createInitialState(9, 6, ['p1', 'p2'])
          .copyWith(isGameOver: true, winner: () => 'p1', turnCount: 10);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioProvider.overrideWithValue(_FakeAudioController()),
            gameStateProvider.overrideWith(
              () => _FakeGameStateNotifier(finished),
            ),
          ],
          child: const MaterialApp(home: LocalMatchScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      final screenRect = tester.getRect(find.byType(LocalMatchScreen));
      final overlayRect = tester.getRect(
        find.byType(LocalMatchGameOverOverlay),
      );
      expect(overlayRect, screenRect);
      expect(overlayRect.top, 0);
      expect(find.text('Play Again'), findsOneWidget);
      expect(find.text('Review'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('LocalMatchGameOverOverlay Back button pops the match route', (
    tester,
  ) async {
    final finished = GameEngine.createInitialState(9, 6, ['p1', 'p2'])
        .copyWith(isGameOver: true, winner: () => 'p1', turnCount: 10);

    final router = GoRouter(
      initialLocation: '/setup',
      routes: [
        GoRoute(
          path: '/setup',
          builder: (context, state) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => context.push('/local_match'),
                child: const Text('OPEN MATCH'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/local_match',
          builder: (context, state) => const LocalMatchScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioProvider.overrideWithValue(_FakeAudioController()),
          gameStateProvider.overrideWith(
            () => _FakeGameStateNotifier(finished),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('OPEN MATCH'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('Back'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('OPEN MATCH'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
