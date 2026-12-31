import 'dart:ui' as dart_ui;

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/core/utils/player_config_color.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';

/// Blurred Victory/Defeat modal overlay shown when a local or bot match ends.
class LocalMatchGameOverOverlay extends StatelessWidget {
  final PlayerConfig winnerConfig;
  final int? bpChange;
  final VoidCallback onPlayAgain;
  final VoidCallback onReviewMatch;
  final VoidCallback onBack;

  const LocalMatchGameOverOverlay({
    super.key,
    required this.winnerConfig,
    required this.bpChange,
    required this.onPlayAgain,
    required this.onReviewMatch,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final winnerColor = winnerConfig.color;
    final titleText = winnerConfig.isAi ? 'DEFEAT' : 'VICTORY';

    return Stack(
      children: [
        Positioned.fill(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 600),
            builder: (context, value, _) {
              return BackdropFilter(
                filter: dart_ui.ImageFilter.blur(
                  sigmaX: 12 * value,
                  sigmaY: 12 * value,
                ),
                child: Container(
                  color: Colors.black.withValues(alpha: 0.4 * value),
                ),
              );
            },
          ),
        ),
        Positioned.fill(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 800),
            curve: Curves.elasticOut,
            builder: (context, value, _) {
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Transform.scale(
                        scale: value.clamp(0.0, double.infinity),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 24),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: [
                              BoxShadow(
                                color: winnerColor.withValues(alpha: 0.15),
                                blurRadius: 40,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(32),
                            child: BackdropFilter(
                              filter: dart_ui.ImageFilter.blur(
                                sigmaX: 16,
                                sigmaY: 16,
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: winnerColor.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(32),
                                  border: Border.all(
                                    color: winnerColor.withValues(alpha: 0.3),
                                    width: 1,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 28,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      titleText,
                                      textAlign: TextAlign.center,
                                      style: SplodeTextStyles.inter(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                        color: winnerColor,
                                        letterSpacing: 10,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '${winnerConfig.name} WINS',
                                      textAlign: TextAlign.center,
                                      style: SplodeTextStyles.outfit(
                                        fontSize: 32,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        height: 1.1,
                                      ),
                                    ),
                                    if (bpChange != null && bpChange != 0) ...[
                                      const SizedBox(height: 22),
                                      Center(
                                        child: _BpChangeAnimation(
                                          bpChange: bpChange!,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 28),
                                    AuthButton(
                                      text: 'Play Again',
                                      icon: const Icon(Icons.refresh_rounded),
                                      style: AuthButtonStyle.primary,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 15,
                                      ),
                                      onPressed: onPlayAgain,
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _FrostedActionButton(
                                            text: 'Review',
                                            icon: Icons.history_rounded,
                                            onPressed: onReviewMatch,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: _FrostedActionButton(
                                            text: 'Back',
                                            icon: Icons.arrow_back_rounded,
                                            onPressed: onBack,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FrostedActionButton extends StatelessWidget {
  final String text;
  final IconData icon;
  final VoidCallback onPressed;

  const _FrostedActionButton({
    required this.text,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final fgColor = Colors.white.withValues(alpha: 0.9);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.16),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: fgColor, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: SplodeTextStyles.outfit(
                    color: fgColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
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

class _BpChangeAnimation extends StatefulWidget {
  final int bpChange;

  const _BpChangeAnimation({required this.bpChange});

  @override
  State<_BpChangeAnimation> createState() => _BpChangeAnimationState();
}

class _BpChangeAnimationState extends State<_BpChangeAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _scaleAnimation = TweenSequence([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.5,
          end: 1.2,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.2,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(_controller);
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.4, curve: Curves.easeIn),
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPositive = widget.bpChange > 0;
    final color = isPositive ? Colors.blueAccent : Colors.redAccent;
    final text = '${isPositive ? '+' : ''}${widget.bpChange} BP';

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Opacity(
          opacity: _opacityAnimation.value,
          child: Transform.scale(
            scale: _scaleAnimation.value,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: 0.4)),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.2),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPositive
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    color: color,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    text,
                    style: SplodeTextStyles.outfit(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
