import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

enum BattleLogTab { online, bot }

/// Segmented royal amber-gold toggle between `ONLINE` and `VS BOT` battle logs.
class BattleLogTabBar extends StatelessWidget {
  final BattleLogTab selected;
  final ValueChanged<BattleLogTab> onChanged;

  const BattleLogTabBar({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabPill(
              label: 'ONLINE',
              isSelected: selected == BattleLogTab.online,
              onTap: () => onChanged(BattleLogTab.online),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _TabPill(
              label: 'VS BOT',
              isSelected: selected == BattleLogTab.bot,
              onTap: () => onChanged(BattleLogTab.bot),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFD4A44C);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? accent.withValues(alpha: 0.48)
                : Colors.transparent,
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.8,
            color: isSelected ? const Color(0xFFFFDF7D) : Colors.white54,
          ),
        ),
      ),
    );
  }
}
