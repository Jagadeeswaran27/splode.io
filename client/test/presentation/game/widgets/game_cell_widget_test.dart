import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/game/widgets/game_cell_widget.dart';

void main() {
  const config = MatchConfig(
    rows: 4,
    cols: 4,
    players: [
      PlayerConfig(id: 'p1', name: 'You', colorValue: 0xFFD4A44C),
      PlayerConfig(id: 'p2', name: 'Opponent', colorValue: 0xFFF5F0E8),
    ],
  );

  testWidgets('tapping opponent cell triggers haptic and shake without onTap', (
    tester,
  ) async {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add('${call.arguments}');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GameCellWidget(
            cell: const Cell(ownerId: 'p2', orbCount: 1),
            matchConfig: config,
            row: 1,
            col: 1,
            cellSize: 60,
            totalRows: 4,
            totalCols: 4,
            isOpponentCell: true,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(GameCellWidget));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    expect(tapped, isFalse);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));

    final transform = tester.widget<Transform>(
      find.descendant(
        of: find.byType(GameCellWidget),
        matching: find.byType(Transform),
      ),
    );
    expect(transform.transform.getTranslation().x, isNot(0.0));
  });

  testWidgets('tapping own or empty cell invokes onTap normally', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GameCellWidget(
            cell: const Cell(),
            matchConfig: config,
            row: 0,
            col: 0,
            cellSize: 60,
            totalRows: 4,
            totalCols: 4,
            isOpponentCell: false,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(GameCellWidget));
    expect(tapped, isTrue);
  });
}
