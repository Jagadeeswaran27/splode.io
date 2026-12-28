import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/online/models/online_lobby_models.dart';

/// Displays the copyable 5-digit room code and immutable room settings.
class OnlineRoomCodeCard extends StatelessWidget {
  final OnlineLobbySnapshot lobby;

  const OnlineRoomCodeCard({super.key, required this.lobby});

  void _copyCode(BuildContext context) {
    Clipboard.setData(ClipboardData(text: lobby.code));
    SplodeHaptics.lightImpact();
    SplodeSnackbar.show(
      context: context,
      message: 'Room code ${lobby.code} copied!',
      type: SnackbarType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: SplodeColors.surfaceElevated.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: SplodeColors.gold.withValues(alpha: 0.42),
          width: 1.3,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'ROOM CODE',
                style: SplodeTextStyles.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: SplodeColors.gold,
                  letterSpacing: 2.6,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: SplodeColors.teal.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: SplodeColors.teal.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  'UNRANKED',
                  style: SplodeTextStyles.outfit(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: SplodeColors.teal,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _copyCode(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    lobby.code,
                    style: SplodeTextStyles.outfit(
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                      color: SplodeColors.goldHighlight,
                      letterSpacing: 10,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.copy_rounded,
                    size: 20,
                    color: SplodeColors.gold,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              _MetaChip(icon: Icons.grid_4x4_rounded, label: lobby.gridLabel),
              _MetaChip(
                icon: Icons.timer_outlined,
                label: '${lobby.turnSeconds}s',
              ),
              _MetaChip(
                icon: Icons.groups_rounded,
                label: '${lobby.players.length}/${lobby.maxPlayers}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white70),
          const SizedBox(width: 5),
          Text(
            label,
            style: SplodeTextStyles.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}
