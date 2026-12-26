import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/game/screens/offline_match_setup_screen.dart';
import 'package:client/presentation/game/widgets/pass_and_play_player_row.dart';

void main() {
  testWidgets('enforces 1 bot max and Easy/Medium only difficulties', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: OfflineMatchSetupScreen())),
    );
    await tester.pump();

    expect(find.text('0/1 BOT'), findsOneWidget);

    // Add a 3rd player.
    await tester.tap(find.text('Add Player'));
    await tester.pump();
    expect(find.byType(PassAndPlayPlayerRow), findsNWidgets(3));

    // Open P2 role menu — only Easy Bot and Medium Bot exist.
    final roleDropdowns = find.byIcon(Icons.keyboard_arrow_down_rounded);
    await tester.tap(roleDropdowns.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Easy Bot'), findsOneWidget);
    expect(find.text('Medium Bot'), findsOneWidget);
    expect(find.textContaining('Hard'), findsNothing);
    expect(find.textContaining('Expert'), findsNothing);

    // Select Easy Bot for P2.
    await tester.tap(find.text('Easy Bot'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('1/1 BOT'), findsOneWidget);
    expect(find.text('EASY BOT'), findsOneWidget);

    // Open P3 role menu — bot options show (1 max) and are disabled.
    await tester.tap(roleDropdowns.last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Easy Bot (1 max)'), findsOneWidget);
    expect(find.text('Medium Bot (1 max)'), findsOneWidget);

    // Dismiss menu by tapping Human.
    await tester.tap(find.text('Human'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Switch P2 back to Human — bot slot opens again.
    await tester.tap(find.text('EASY BOT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Human'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('0/1 BOT'), findsOneWidget);
  });

  testWidgets('auto-swaps colors when selecting another player color', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: OfflineMatchSetupScreen())),
    );
    await tester.pump();

    final rows = find.byType(PassAndPlayPlayerRow);
    expect(rows, findsNWidgets(2));

    PassAndPlayPlayerRow rowAt(int i) =>
        tester.widget<PassAndPlayPlayerRow>(rows.at(i));

    final initialP1Color = rowAt(0).seat.color;
    final initialP2Color = rowAt(1).seat.color;
    expect(initialP1Color, isNot(initialP2Color));

    // P1 taps the swatch matching P2's color (swap icon).
    final swapInP1 = find.descendant(
      of: rows.at(0),
      matching: find.byIcon(Icons.swap_horiz_rounded),
    );
    expect(swapInP1, findsOneWidget);

    await tester.tap(swapInP1);
    await tester.pump();

    expect(rowAt(0).seat.color, initialP2Color);
    expect(rowAt(1).seat.color, initialP1Color);
    expect(tester.takeException(), isNull);
  });
}
