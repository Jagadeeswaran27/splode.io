import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/match_config.dart';

/// Presentation helper mapping pure-Dart [PlayerConfig.colorValue] to [Color].
extension PlayerConfigColorX on PlayerConfig {
  Color get color => Color(colorValue);
}
