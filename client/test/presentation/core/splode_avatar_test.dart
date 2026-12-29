import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/widgets/splode_avatar.dart';

void main() {
  testWidgets('shows guest outline icon when avatarUrl is null or empty', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SplodeAvatar(avatarUrl: '  ', isGuest: true, radius: 20),
        ),
      ),
    );

    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });

  testWidgets('ignores non-http avatarUrl and renders signed-in fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SplodeAvatar(
            avatarUrl: 'javascript:alert(1)',
            isGuest: false,
            radius: 20,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });

  testWidgets('uses CachedNetworkImage inside ClipOval for valid https URL', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SplodeAvatar(
            avatarUrl: 'https://lh3.googleusercontent.com/test-avatar',
            radius: 20,
          ),
        ),
      ),
    );

    expect(find.byType(ClipOval), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsOneWidget);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
