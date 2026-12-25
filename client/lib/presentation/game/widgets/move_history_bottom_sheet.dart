import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/widgets/match_replay_sheet.dart';
import 'package:client/presentation/game/providers/game_provider.dart';

/// Connects the shared [MatchReplaySheet] to local and bot match providers.
class MoveHistoryBottomSheet extends ConsumerWidget {
  const MoveHistoryBottomSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(gameHistoryProvider);
    final viewIndex = ref.watch(viewIndexProvider);
    final matchConfig = ref.watch(matchConfigProvider);

    return MatchReplaySheet(
      history: history,
      viewIndex: viewIndex,
      matchConfig: matchConfig,
      onSelectIndex: (index) {
        ref.read(viewIndexProvider.notifier).state = index;
      },
    );
  }
}
