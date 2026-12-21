import 'dart:ui';

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/online/models/online_match_models.dart';

/// Animated VS reveal card shown briefly after matchmaking pairs two players,
/// highlighting both opponents, their BP ratings, assigned colors, and turn order.
class OnlineMatchFoundView extends StatefulWidget {
  final OnlineMatchSnapshot snapshot;
  final String? myUserId;
  final Duration revealDuration;

  const OnlineMatchFoundView({
    super.key,
    required this.snapshot,
    required this.myUserId,
    this.revealDuration = const Duration(seconds: 5),
  });

  @override
  State<OnlineMatchFoundView> createState() => _OnlineMatchFoundViewState();
}

class _OnlineMatchFoundViewState extends State<OnlineMatchFoundView>
    with TickerProviderStateMixin {
  late final AnimationController _introController;
  late final AnimationController _countdownController;
  late final Animation<double> _leftSlide;
  late final Animation<double> _rightSlide;
  late final Animation<double> _vsScale;
  late final Animation<double> _headerFade;

  @override
  void initState() {
    super.initState();
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();

    _countdownController = AnimationController(
      vsync: this,
      duration: widget.revealDuration,
    )..forward();

    _headerFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
    );
    _leftSlide = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.08, 0.75, curve: Curves.easeOutBack),
    );
    _rightSlide = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.18, 0.85, curve: Curves.easeOutBack),
    );
    _vsScale = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.32, 1.0, curve: Curves.elasticOut),
    );
  }

  @override
  void dispose() {
    _introController.dispose();
    _countdownController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.snapshot;
    final players = snap.players;
    final myPlayer = players.firstWhere(
      (p) => p.userId == widget.myUserId,
      orElse: () => players.first,
    );
    final opponent = players.firstWhere(
      (p) => p.userId != myPlayer.userId,
      orElse: () => players.last,
    );
    final accent = snap.mode == 'ranked'
        ? const Color(0xFFD4A44C)
        : const Color(0xFF14B8A6);

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF1B1A17).withValues(alpha: 0.62),
                const Color(0xFF131312).withValues(alpha: 0.50),
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: accent.withValues(alpha: 0.45),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.14),
                blurRadius: 28,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FadeTransition(
                opacity: _headerFade,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    'MATCH FOUND',
                    style: GoogleFonts.outfit(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.2,
                      color: accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              AnimatedBuilder(
                animation: _introController,
                builder: (context, _) {
                  final leftOffset = (1.0 - _leftSlide.value) * -48;
                  final rightOffset = (1.0 - _rightSlide.value) * 48;
                  final leftAlpha = _leftSlide.value.clamp(0.0, 1.0);
                  final rightAlpha = _rightSlide.value.clamp(0.0, 1.0);

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Opacity(
                          opacity: leftAlpha,
                          child: Transform.translate(
                            offset: Offset(leftOffset, 0),
                            child: _MatchPlayerTile(
                              player: myPlayer,
                              roleLabel: 'YOU',
                              isFirst: myPlayer.seatIndex == 0,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 6,
                          right: 6,
                          top: 18,
                        ),
                        child: ScaleTransition(
                          scale: _vsScale,
                          child: Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: accent.withValues(alpha: 0.16),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.55),
                              ),
                            ),
                            child: Text(
                              'VS',
                              style: GoogleFonts.outfit(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Opacity(
                          opacity: rightAlpha,
                          child: Transform.translate(
                            offset: Offset(rightOffset, 0),
                            child: _MatchPlayerTile(
                              player: opponent,
                              roleLabel: 'OPPONENT',
                              isFirst: opponent.seatIndex == 0,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 22),
              Text(
                '${snap.mode.toUpperCase()} · ${snap.state.rows}×${snap.state.cols} · ${snap.turnSeconds}s',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white54,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 12),
              AnimatedBuilder(
                animation: _countdownController,
                builder: (context, _) {
                  final totalMs = widget.revealDuration.inMilliseconds;
                  final remainingMs =
                      ((1.0 - _countdownController.value) * totalMs).clamp(
                        0.0,
                        totalMs.toDouble(),
                      );
                  final remainingSec = (remainingMs / 1000).ceil();

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: _countdownController.value,
                          minHeight: 3,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        remainingSec > 0
                            ? 'Starting in ${remainingSec}s…'
                            : 'Starting match…',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MatchPlayerTile extends StatelessWidget {
  final OnlinePlayer player;
  final String roleLabel;
  final bool isFirst;

  const _MatchPlayerTile({
    required this.player,
    required this.roleLabel,
    required this.isFirst,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                player.color.withValues(alpha: 0.35),
                player.color.withValues(alpha: 0.12),
              ],
            ),
            border: Border.all(
              color: player.color.withValues(alpha: 0.85),
              width: 2.2,
            ),
            boxShadow: [
              BoxShadow(
                color: player.color.withValues(alpha: 0.32),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: player.color,
                boxShadow: [
                  BoxShadow(
                    color: player.color.withValues(alpha: 0.7),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          roleLabel,
          style: GoogleFonts.outfit(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.6,
            color: Colors.white38,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          player.username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${player.rating} BP',
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: player.color,
          ),
        ),
        const SizedBox(height: 6),
        if (isFirst)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: player.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: player.color.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              'MOVES FIRST',
              style: GoogleFonts.outfit(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          )
        else
          const SizedBox(height: 18),
      ],
    );
  }
}
