import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/online/widgets/online_arena_deck.dart';
import 'package:client/presentation/online/widgets/online_arena_player_column.dart';
import 'package:client/presentation/online/widgets/online_arena_slots.dart';

/// Single persistent frosted-glass card that morphs smoothly in-place from
/// **Searching** (orbital radar + elapsed timer + Cancel) into **Match Found**
/// (dual-color spotlights, layered orbs, opponent reveal, and 5s countdown).
class OnlineMatchArenaCard extends StatefulWidget {
  final bool isMatched;
  final String username;
  final String? avatarUrl;
  final int blastPoints;
  final OnlineMode mode;
  final OnlineGridOption grid;
  final OnlineTimeControl timeControl;
  final int elapsedSeconds;
  final VoidCallback onCancel;
  final OnlineMatchSnapshot? snapshot;
  final String? myUserId;
  final Duration revealDuration;

  const OnlineMatchArenaCard({
    super.key,
    required this.isMatched,
    required this.username,
    this.avatarUrl,
    required this.blastPoints,
    required this.mode,
    required this.grid,
    required this.timeControl,
    required this.elapsedSeconds,
    required this.onCancel,
    this.snapshot,
    this.myUserId,
    this.revealDuration = const Duration(seconds: 5),
  });

  @override
  State<OnlineMatchArenaCard> createState() => _OnlineMatchArenaCardState();
}

class _OnlineMatchArenaCardState extends State<OnlineMatchArenaCard>
    with TickerProviderStateMixin {
  late final AnimationController _pulse;
  late final AnimationController _orbit;
  late final AnimationController _reveal;
  late final AnimationController _countdown;

  late final Animation<double> _shockwave;
  late final Animation<double> _nameWipe;
  late final Animation<double> _bpRoll;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _orbit = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
    _reveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _countdown = AnimationController(
      vsync: this,
      duration: widget.revealDuration,
    );

    _shockwave = CurvedAnimation(
      parent: _reveal,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOutQuart),
    );
    _nameWipe = CurvedAnimation(
      parent: _reveal,
      curve: const Interval(0.22, 0.78, curve: Curves.easeOutCubic),
    );
    _bpRoll = CurvedAnimation(
      parent: _reveal,
      curve: const Interval(0.32, 1.0, curve: Curves.easeOutCubic),
    );

    if (widget.isMatched) {
      _reveal.forward();
      _countdown.forward();
    }
  }

  @override
  void didUpdateWidget(OnlineMatchArenaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isMatched && !oldWidget.isMatched) {
      _reveal.forward(from: 0);
      _countdown
        ..duration = widget.revealDuration
        ..forward(from: 0);
    } else if (!widget.isMatched && oldWidget.isMatched) {
      _reveal.reset();
      _countdown.reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _orbit.dispose();
    _reveal.dispose();
    _countdown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.snapshot;
    final matched = widget.isMatched && snap != null;
    final accent =
        (matched ? snap.mode == 'ranked' : widget.mode == OnlineMode.ranked)
        ? SplodeColors.gold
        : SplodeColors.teal;

    final myPlayer = matched
        ? snap.players.firstWhere(
            (p) => p.userId == widget.myUserId,
            orElse: () => snap.players.first,
          )
        : null;
    final opponent = matched
        ? snap.players.firstWhere(
            (p) => p.userId != myPlayer!.userId,
            orElse: () => snap.players.last,
          )
        : null;

    final poolLabel = matched
        ? '${snap.mode.toUpperCase()} · ${snap.state.rows}×${snap.state.cols} · ${snap.turnSeconds}s'
        : '${widget.mode.label} · ${widget.grid.label} · ${widget.timeControl.label}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.44),
                blurRadius: 34,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: accent.withValues(alpha: matched ? 0.16 : 0.09),
                blurRadius: matched ? 30 : 24,
                spreadRadius: matched ? 1.5 : 0.5,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 420),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF211F1A).withValues(alpha: 0.64),
                      const Color(0xFF141312).withValues(alpha: 0.54),
                      const Color(0xFF0E0E0D).withValues(alpha: 0.62),
                    ],
                    stops: const [0.0, 0.48, 1.0],
                  ),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: accent.withValues(alpha: matched ? 0.42 : 0.28),
                    width: matched ? 1.2 : 1.0,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: -12,
                      top: 18,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 520),
                          opacity: matched ? 1.0 : 0.0,
                          child: ArenaSpotlightGlow(
                            color: myPlayer?.color ?? accent,
                            opacity: 0.13,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: -12,
                      top: 18,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 520),
                          opacity: matched ? 1.0 : 0.0,
                          child: ArenaSpotlightGlow(
                            color: opponent?.color ?? accent,
                            opacity: 0.13,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 24,
                      right: 24,
                      child: IgnorePointer(
                        child: Container(
                          height: 1,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                accent.withValues(alpha: matched ? 0.68 : 0.40),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 68,
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _shockwave,
                          builder: (context, _) {
                            final p = _shockwave.value;
                            if (!matched || p <= 0 || p >= 1) {
                              return const SizedBox.shrink();
                            }
                            final size = 44.0 + (p * 230.0);
                            return Container(
                              width: size,
                              height: size,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: accent.withValues(
                                    alpha: (1.0 - p) * 0.50,
                                  ),
                                  width: 2.0 * (1.0 - p) + 0.4,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 24,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OnlineArenaHeader(matched: matched, accent: accent),
                          const SizedBox(height: 22),
                          AnimatedBuilder(
                            animation: Listenable.merge([_pulse, _reveal]),
                            builder: (context, _) {
                              final wave =
                                  0.5 +
                                  0.5 * math.sin(_pulse.value * math.pi * 2);
                              final myColor = myPlayer?.color ?? accent;

                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: OnlineArenaPlayerColumn(
                                      avatar: AnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 380,
                                        ),
                                        transitionBuilder: (child, anim) =>
                                            FadeTransition(
                                              opacity: anim,
                                              child: ScaleTransition(
                                                scale: Tween<double>(
                                                  begin: 0.86,
                                                  end: 1.0,
                                                ).animate(anim),
                                                child: child,
                                              ),
                                            ),
                                        child: ArenaOrbAvatar(
                                          key: ValueKey(
                                            matched ? 'my_orb' : 'my_icon',
                                          ),
                                          color: myColor,
                                          pulse: wave,
                                          showPersonIcon: !matched,
                                          avatarUrl: widget.avatarUrl,
                                        ),
                                      ),
                                      role: matched ? 'YOU' : null,
                                      name:
                                          myPlayer?.username ?? widget.username,
                                      bpText:
                                          '${myPlayer?.rating ?? widget.blastPoints} BP',
                                      accent: myColor,
                                      isFirst:
                                          matched && myPlayer?.seatIndex == 0,
                                      matched: matched,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 20),
                                    child: ArenaVsCrest(
                                      accent: accent,
                                      pulse: wave,
                                      isMatched: matched,
                                    ),
                                  ),
                                  Expanded(
                                    child: OnlineArenaOpponentSlot(
                                      matched: matched,
                                      opponent: opponent,
                                      accent: accent,
                                      wave: wave,
                                      elapsedSeconds: widget.elapsedSeconds,
                                      nameProgress: _nameWipe.value,
                                      bpRollProgress: _bpRoll.value,
                                      pulseController: _pulse,
                                      orbitController: _orbit,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 18),
                          Container(
                            height: 1,
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  accent.withValues(
                                    alpha: matched ? 0.30 : 0.14,
                                  ),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.045),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.08),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              poolLabel,
                              style: SplodeTextStyles.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white60,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          OnlineArenaDeck(
                            matched: matched,
                            accent: accent,
                            elapsedSeconds: widget.elapsedSeconds,
                            revealDuration: widget.revealDuration,
                            pulseController: _pulse,
                            countdownController: _countdown,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: matched
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: AuthButton(
                    text: 'Cancel',
                    icon: const Icon(Icons.close_rounded),
                    style: AuthButtonStyle.outline,
                    onPressed: widget.onCancel,
                  ),
                ),
        ),
      ],
    );
  }
}
