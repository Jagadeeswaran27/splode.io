import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/presentation/game/models/offline_lobby_player.dart';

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
    const baseSurface = Color(0xFF1C1C20);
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
          colors: [
            leftTint,
            baseSurface,
          ],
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
          // Glowing tapered player-color left edge bar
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
                // Top row: Seat badge + editable name + edit/remove affordance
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
                        style: GoogleFonts.outfit(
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
                        style: GoogleFonts.outfit(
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
                          hintStyle: GoogleFonts.outfit(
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
                // Bottom row: Color swatches (auto-swap) | Human / Bot selector
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: kPlayerColors.map((color) {
                          final isSelected = seat.color == color;
                          final isUsedByOther = takenByOthers.contains(color);
                          return _ColorSwatch(
                            color: color,
                            isSelected: isSelected,
                            isUsedByOther: isUsedByOther,
                            onTap: () => onSelectColor(color),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isHost)
                      _HostBadge(accent: accent)
                    else
                      _RoleSelector(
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

class _ColorSwatch extends StatelessWidget {
  final Color color;
  final bool isSelected;
  final bool isUsedByOther;
  final VoidCallback onTap;

  const _ColorSwatch({
    required this.color,
    required this.isSelected,
    required this.isUsedByOther,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Tooltip(
        message: isUsedByOther ? 'Swap color' : 'Select color',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 26,
          height: 26,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isSelected
                  ? Colors.white
                  : (isUsedByOther
                        ? Colors.white.withValues(alpha: 0.36)
                        : Colors.transparent),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.65),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isUsedByOther && !isSelected
                  ? color.withValues(alpha: 0.68)
                  : color,
            ),
            child: isUsedByOther && !isSelected
                ? const Center(
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      size: 12,
                      color: Colors.black87,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _HostBadge extends StatelessWidget {
  final Color accent;

  const _HostBadge({required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_rounded, size: 13.5, color: accent),
          const SizedBox(width: 5),
          Text(
            'HUMAN',
            style: GoogleFonts.outfit(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.white.withValues(alpha: 0.85),
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleSelector extends StatelessWidget {
  final OfflineLobbySeat seat;
  final bool botLimitReached;
  final ValueChanged<AiDifficulty?> onSelectRole;

  const _RoleSelector({
    required this.seat,
    required this.botLimitReached,
    required this.onSelectRole,
  });

  String get _label {
    if (!seat.isAi) return 'HUMAN';
    return seat.aiDifficulty == AiDifficulty.easy ? 'EASY BOT' : 'MED BOT';
  }

  @override
  Widget build(BuildContext context) {
    final botsDisabled = botLimitReached && !seat.isAi;
    final accent = seat.color;

    return PopupMenuButton<String>(
      color: const Color(0xFF1A1A1A),
      elevation: 10,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
      onSelected: (value) {
        if (value == 'human') {
          onSelectRole(null);
        } else {
          final diff = kPassAndPlayBotDifficulties.firstWhere(
            (d) => d.name == value,
          );
          onSelectRole(diff);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'human',
          child: Row(
            children: [
              const Icon(Icons.person_rounded, size: 16, color: Colors.white70),
              const SizedBox(width: 10),
              Text(
                'Human',
                style: GoogleFonts.inter(
                  color: !seat.isAi ? const Color(0xFFFFDF7D) : Colors.white,
                  fontWeight: !seat.isAi ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        ...kPassAndPlayBotDifficulties.map((diff) {
          final isCurrent = seat.isAi && seat.aiDifficulty == diff;
          final label = diff == AiDifficulty.easy ? 'Easy Bot' : 'Medium Bot';
          return PopupMenuItem(
            value: diff.name,
            enabled: !botsDisabled,
            child: Row(
              children: [
                Icon(
                  Icons.smart_toy_rounded,
                  size: 16,
                  color: isCurrent
                      ? const Color(0xFFFFDF7D)
                      : (botsDisabled ? Colors.white24 : Colors.white54),
                ),
                const SizedBox(width: 10),
                Text(
                  botsDisabled ? '$label (1 max)' : label,
                  style: GoogleFonts.inter(
                    color: isCurrent
                        ? const Color(0xFFFFDF7D)
                        : (botsDisabled ? Colors.white30 : Colors.white70),
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: seat.isAi
              ? accent.withValues(alpha: 0.20)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: seat.isAi
                ? accent.withValues(alpha: 0.58)
                : Colors.white.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              seat.isAi ? Icons.smart_toy_rounded : Icons.person_rounded,
              size: 13.5,
              color: seat.isAi ? accent : Colors.white.withValues(alpha: 0.9),
            ),
            const SizedBox(width: 5),
            Text(
              _label,
              style: GoogleFonts.outfit(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: seat.isAi ? accent : Colors.white.withValues(alpha: 0.9),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 14,
              color: seat.isAi ? accent : Colors.white70,
            ),
          ],
        ),
      ),
    );
  }
}
