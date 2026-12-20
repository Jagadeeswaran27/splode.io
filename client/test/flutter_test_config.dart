import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Preloads bundled Google Fonts before each test file runs so async
/// `FontLoader` completion does not fire a `fontsChange` system message
/// after a widget test finishes (which triggers a leftover frame callback
/// assertion in Flutter 3.47+).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();

  const bundledNormalWeights = <FontWeight>[
    FontWeight.w100,
    FontWeight.w300,
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
    FontWeight.w800,
    FontWeight.w900,
  ];
  const bundledItalicWeights = <FontWeight>[
    FontWeight.w400,
    FontWeight.w600,
    FontWeight.w700,
  ];

  for (final weight in bundledNormalWeights) {
    GoogleFonts.inter(fontWeight: weight);
  }
  for (final weight in bundledItalicWeights) {
    GoogleFonts.inter(fontWeight: weight, fontStyle: FontStyle.italic);
  }
  await GoogleFonts.pendingFonts();

  await testMain();
}
