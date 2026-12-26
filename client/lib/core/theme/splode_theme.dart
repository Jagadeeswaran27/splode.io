import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';

/// Builds the application's dark Material theme using [SplodeColors].
ThemeData buildSplodeDarkTheme(BuildContext context) {
  return ThemeData(
    brightness: Brightness.dark,
    primaryColor: SplodeColors.boardSurface,
    scaffoldBackgroundColor: SplodeColors.background,
    colorScheme: const ColorScheme.dark(
      primary: SplodeColors.gold,
      secondary: SplodeColors.teal,
      error: SplodeColors.danger,
      surface: SplodeColors.surface,
    ),
    textTheme: GoogleFonts.interTextTheme(
      Theme.of(context).textTheme.apply(bodyColor: Colors.white),
    ),
  );
}
