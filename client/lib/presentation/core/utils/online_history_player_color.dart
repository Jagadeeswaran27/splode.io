import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/online_history_models.dart';

/// Presentation helper mapping pure-Dart [OnlineHistoryPlayer.colorValue] to [Color].
extension OnlineHistoryPlayerColorX on OnlineHistoryPlayer {
  Color get color => Color(colorValue);
}
