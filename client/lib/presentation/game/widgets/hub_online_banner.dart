import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// The bottom banner for "ONLINE MULTIPLAYER".
///
/// Designed with a minimal, uncluttered layout:
/// - Single globe icon.
/// - Clear title.
/// - Configurable status badge (defaults to "SOON").
class HubOnlineBanner extends StatefulWidget {
  final VoidCallback onTap;
  final bool isOnline;
  final String badgeLabel;

  const HubOnlineBanner({
    super.key,
    required this.onTap,
    this.isOnline = true,
    this.badgeLabel = 'SOON',
  });

  @override
  State<HubOnlineBanner> createState() => _HubOnlineBannerState();
}

class _HubOnlineBannerState extends State<HubOnlineBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) => _pressController.forward();
  void _onTapUp(TapUpDetails _) => _pressController.reverse();
  void _onTapCancel() => _pressController.reverse();

  @override
  Widget build(BuildContext context) {
    final isLive = widget.badgeLabel != 'SOON';
    const amber = SplodeColors.gold;

    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) =>
          Transform.scale(scale: _scaleAnimation.value, child: child),
      child: GestureDetector(
        onTapDown: _onTapDown,
        onTapUp: _onTapUp,
        onTapCancel: _onTapCancel,
        onTap: () {
          SplodeHaptics.lightImpact();
          widget.onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: const Color(0xFF161616).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isLive
                  ? amber.withValues(alpha: 0.35)
                  : Colors.white.withValues(alpha: 0.08),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Globe Icon
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isLive
                      ? amber.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.05),
                  border: Border.all(
                    color: isLive
                        ? amber.withValues(alpha: 0.35)
                        : Colors.white.withValues(alpha: 0.10),
                  ),
                ),
                child: Center(
                  child: Icon(
                    widget.isOnline
                        ? Icons.public_rounded
                        : Icons.wifi_off_rounded,
                    color: isLive ? amber : Colors.white54,
                    size: 19,
                  ),
                ),
              ),

              const SizedBox(width: 14),

              // Title
              Expanded(
                child: Text(
                  'ONLINE MULTIPLAYER',
                  style: SplodeTextStyles.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isLive ? Colors.white : Colors.white70,
                    letterSpacing: 0.5,
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // Status Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isLive
                      ? amber.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  widget.badgeLabel,
                  style: SplodeTextStyles.inter(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: isLive ? amber : Colors.white38,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
