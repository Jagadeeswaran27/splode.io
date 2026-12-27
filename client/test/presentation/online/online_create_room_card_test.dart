import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/online/widgets/online_create_room_card.dart';

void main() {
  testWidgets('filters grid sizes by selected player count and is unranked', (
    tester,
  ) async {
    int? createdMaxPlayers;
    int? createdRows;
    int? createdCols;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OnlineCreateRoomCard(
              isLoading: false,
              isOnline: true,
              onCreate: ({
                required maxPlayers,
                required rows,
                required cols,
                required turnSeconds,
              }) {
                createdMaxPlayers = maxPlayers;
                createdRows = rows;
                createdCols = cols;
              },
            ),
          ),
        ),
      ),
    );

    // Always unranked — no Ranked option displayed.
    expect(find.text('UNRANKED'), findsOneWidget);
    expect(find.text('Ranked'), findsNothing);

    // Default 2 players shows 6×4, 9×6, and 12×8.
    expect(find.text('6×4'), findsOneWidget);
    expect(find.text('9×6'), findsOneWidget);
    expect(find.text('12×8'), findsOneWidget);

    // Select 6×4 while at 2 players.
    await tester.tap(find.text('6×4'));
    await tester.pumpAndSettle();

    // Switching to 3 players hides 6×4 and auto-switches to 9×6.
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    expect(find.text('6×4'), findsNothing);
    expect(find.text('9×6'), findsOneWidget);
    expect(find.text('12×8'), findsOneWidget);

    // Creating the room sends the auto-adjusted valid grid size.
    await tester.tap(find.text('Create Room'));
    await tester.pump();
    expect(createdMaxPlayers, 3);
    expect(createdRows, 9);
    expect(createdCols, 6);
  });
}
