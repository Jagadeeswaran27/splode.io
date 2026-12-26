import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/presentation/game/models/offline_lobby_player.dart';
import 'package:client/presentation/game/widgets/pass_and_play_role_controls.dart';

/// Sleek full-width player strip card for Pass & Play setup.
class PassAndPlayPlayerRow extends StatelessWidget {
  final int index;
  final OfflineLobbySeat seat;
  final bool canRemove;
  final bool botLimitReached;
  final Set<Color> takenByOthers;
  final ValueChanged<Color> onSelectColor;
  final VoidCallback? onRemove;
  final ValueChanged<AiDifficulty?> onSelectRole;

  const PassAndPlayPlayerRow({
    super.key,
    required this.index,
    required this.seat,
    required this.canRemove,
    required this.botLimitReached,
    required this.takenByOthers,
    required this.onSelectColor,
    required this.onSelectRole,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isHost = index == 0;
    final accent = seat.color;
    const baseSurface = SplodeColors.surfaceElevated;
    final leftTint = Color.alphaBlend(
      accent.withValues(alpha: 0.22),
      baseSurface,
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: baseSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: 0.42),
          width: 1.2,
        ),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [leftTint, baseSurface],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: accent.withValues(alpha: 0.08),
            blurRadius: 20,
            spreadRadius: -4,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    accent.withValues(alpha: 0.55),
                    accent,
                    accent.withValues(alpha: 0.55),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.65),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.58),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        'P${index + 1}',
                        style: SplodeTextStyles.outfit(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: seat.nameController,
                        textInputAction: TextInputAction.done,
                        maxLength: 18,
                        buildCounter: (
                          _, {
                          required currentLength,
                          required isFocused,
                          maxLength,
                        }) => null,
                        style: SplodeTextStyles.outfit(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 4,
                          ),
                          hintText: seat.isAi
                              ? 'Bot ${index + 1}'
                              : 'Player ${index + 1}',
                          hintStyle: SplodeTextStyles.outfit(
                            color: Colors.white38,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600,
                          ),
                          suffixIcon: const Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: Colors.white54,
                          ),
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 22,
                            minHeight: 22,
                          ),
                        ),
                      ),
                    ),
                    if (canRemove && onRemove != null) ...[
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: onRemove,
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.8,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 11),
                Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.10),
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: kPlayerColors.map((color) {
                          return PassAndPlayColorSwatch(
                            color: color,
                            isSelected: seat.color == color,
                            isUsedByOther: takenByOthers.contains(color),
                            onTap: () => onSelectColor(color),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isHost)
                      PassAndPlayHostBadge(accent: accent)
                    else
                      PassAndPlayRoleSelector(
                        seat: seat,
                        botLimitReached: botLimitReached,
                        onSelectRole: onSelectRole,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
