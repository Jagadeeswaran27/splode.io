import 'package:material_ui/material_ui.dart';

/// Parses a `#RRGGBB` or `#AARRGGBB` hex string into a [Color], returning
/// [fallback] when null, empty, or invalid.
Color parseHexColor(
  String? hex, {
  Color fallback = const Color(0xFFD4A44C),
}) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceFirst('#', '');
  final value = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  if (value == null) return fallback;
  return Color(value);
}
