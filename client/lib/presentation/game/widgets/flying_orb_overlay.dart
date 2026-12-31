import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/core/utils/player_config_color.dart';
import 'package:client/presentation/game/widgets/orb_renderer.dart';

/// Overlay that renders realistic flying-orb and explosion-burst
/// animations when cells explode. Diffs consecutive [GameState]s to
/// detect which cells lost orbs, then spawns:
///
/// 1. A radial **burst ring** at each source cell.
/// 2. **3D flying orbs** that follow a quadratic-bezier arc path to
///    each neighbor, scaling up mid-flight for a "pop" feel.
class FlyingOrbOverlay extends StatefulWidget {
  final GameState gameState;
  final MatchConfig matchConfig;
  final double cellSize;
  final double boardWidth;
  final double boardHeight;
  final double speedMultiplier;

  const FlyingOrbOverlay({
    super.key,
    required this.gameState,
    required this.matchConfig,
    required this.cellSize,
    required this.boardWidth,
    required this.boardHeight,
    this.speedMultiplier = 1.0,
  });

  @override
  State<FlyingOrbOverlay> createState() => _FlyingOrbOverlayState();
}

class _FlyingOrbOverlayState extends State<FlyingOrbOverlay>
    with TickerProviderStateMixin {
  static const int _waveDurationMs = 330;
  static const double _burstEndFraction = 0.9;
  static const double _orbFlightFraction = 0.91;
  static const double _dirStaggerFraction = 0.03;

  final List<_WaveAnimation> _waves = [];

  // ───────────────────── state diffing ─────────────────────────

  @override
  void didUpdateWidget(FlyingOrbOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gameState != widget.gameState) {
      _detectExplosions(oldWidget.gameState, widget.gameState);
    }
  }

  void _detectExplosions(GameState prev, GameState next) {
    // Ignore resets, backward steps, and multi-turn jumps (resume/reconnect).
    if (prev.turnCount > next.turnCount ||
        next.turnCount == 0 ||
        next.turnCount - prev.turnCount > 1) {
      return;
    }

    final newlyEliminated = <String>{
      for (final id in next.eliminatedPlayers)
        if (!prev.isEliminated(id)) id,
    };

    final bursts = <_ExplosionBurst>[];
    final flights = <_OrbFlight>[];

    for (int r = 0; r < prev.rows; r++) {
      for (int c = 0; c < prev.cols; c++) {
        final oldCell = prev.board[r][c];
        final newCell = next.board[r][c];
        final ownerId = oldCell.ownerId;
        if (ownerId == null || newlyEliminated.contains(ownerId)) continue;
        // Every real explosion subtracts criticalMass (>= 2).
        if (oldCell.orbCount - newCell.orbCount < 2) continue;

        final playerConfig = widget.matchConfig.players.firstWhere(
          (p) => p.id == ownerId,
          orElse: () => widget.matchConfig.players.first,
        );
        final color = playerConfig.color;

        bursts.add(_ExplosionBurst(row: r, col: c, color: color));

        final neighbors = [
          if (r > 0) [r - 1, c],
          if (r < prev.rows - 1) [r + 1, c],
          if (c > 0) [r, c - 1],
          if (c < prev.cols - 1) [r, c + 1],
        ];
        for (int i = 0; i < neighbors.length; i++) {
          final n = neighbors[i];
          flights.add(
            _OrbFlight(
              sr: r,
              sc: c,
              er: n[0],
              ec: n[1],
              color: color,
              startFraction: i * _dirStaggerFraction,
            ),
          );
        }
      }
    }

    if (bursts.isEmpty && flights.isEmpty) return;

    // One controller per wave keeps every orb inside the 350ms Phase 1 window
    // and avoids piling up staggered timers or dozens of tickers on big waves.
    final ctrl = AnimationController(
      vsync: this,
      duration: _scaledMs(_waveDurationMs),
    );
    final wave = _WaveAnimation(
      bursts: bursts,
      flights: flights,
      controller: ctrl,
    );
    setState(() => _waves.add(wave));
    ctrl.forward().then((_) {
      if (!mounted) return;
      setState(() => _waves.remove(wave));
      ctrl.dispose();
    });
  }

  Duration _scaledMs(int baseMs) {
    final ms = (baseMs * widget.speedMultiplier).round();
    return Duration(milliseconds: ms < 1 ? 1 : ms);
  }

  // ──────────────────────── build ──────────────────────────────

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.boardWidth,
      height: widget.boardHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final wave in _waves) ...[
            for (final burst in wave.bursts) _buildBurst(wave.controller, burst),
            for (final flight in wave.flights)
              _buildFlyingOrb(wave.controller, flight),
          ],
        ],
      ),
    );
  }

  Widget _buildBurst(AnimationController controller, _ExplosionBurst burst) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final raw = controller.value / _burstEndFraction;
        if (raw >= 1.0) return const SizedBox.shrink();
        final p = raw.clamp(0.0, 1.0);
        final cx = burst.col * widget.cellSize + widget.cellSize / 2;
        final cy = burst.row * widget.cellSize + widget.cellSize / 2;
        final radius = widget.cellSize * 0.6 * p;
        final opacity = (1.0 - p) * 0.55;

        return Positioned(
          left: cx - radius,
          top: cy - radius,
          width: radius * 2,
          height: radius * 2,
          child: RepaintBoundary(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _BurstPainter(color: burst.color, opacity: opacity),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFlyingOrb(AnimationController controller, _OrbFlight flight) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final progress =
            (controller.value - flight.startFraction) / _orbFlightFraction;
        if (progress <= 0.0 || progress >= 1.0) return const SizedBox.shrink();
        final t = Curves.easeInOutCubic.transform(progress.clamp(0.0, 1.0));
        final cs = widget.cellSize;
        final half = cs / 2;

        final sx = flight.sc * cs + half;
        final sy = flight.sr * cs + half;
        final ex = flight.ec * cs + half;
        final ey = flight.er * cs + half;

        // Quadratic bezier control point: arc upward from midpoint.
        final mx = (sx + ex) / 2;
        final my = (sy + ey) / 2 - cs * 0.3;

        final x = _qBez(sx, mx, ex, t);
        final y = _qBez(sy, my, ey, t);

        // Scale: swell mid-flight, shrink on arrival.
        final scale = 1.0 + math.sin(math.pi * t) * 0.35;
        final orbR = cs * 0.16 * scale;

        // Slight opacity trail at the tail end.
        final alpha = t < 0.85 ? 1.0 : (1.0 - t) / 0.15;

        return Positioned(
          left: x - orbR * 1.5,
          top: y - orbR * 1.5,
          width: orbR * 3,
          height: orbR * 3,
          child: RepaintBoundary(
            child: IgnorePointer(
              child: Opacity(
                opacity: alpha.clamp(0.0, 1.0),
                child: CustomPaint(
                  painter: _FlyingOrbPainter(color: flight.color, radius: orbR),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Quadratic bezier: (1-t)²·a + 2(1-t)t·b + t²·c
  static double _qBez(double a, double b, double c, double t) {
    final u = 1.0 - t;
    return u * u * a + 2 * u * t * b + t * t * c;
  }

  @override
  void dispose() {
    for (final wave in _waves) {
      wave.controller.dispose();
    }
    super.dispose();
  }
}

// ═══════════════════════ painters ═══════════════════════════════

/// Paints a single 3D orb using [OrbRenderer] (matches board orbs).
class _FlyingOrbPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _FlyingOrbPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    OrbRenderer.paint(canvas, center, radius, color);
  }

  @override
  bool shouldRepaint(_FlyingOrbPainter old) =>
      old.color != color || old.radius != radius;
}

/// Paints a fading, expanding ring for the explosion flash.
class _BurstPainter extends CustomPainter {
  final Color color;
  final double opacity;

  const _BurstPainter({required this.color, required this.opacity});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: opacity * 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_BurstPainter old) =>
      old.color != color || old.opacity != opacity;
}

// ═══════════════════════ data classes ═══════════════════════════

class _WaveAnimation {
  final List<_ExplosionBurst> bursts;
  final List<_OrbFlight> flights;
  final AnimationController controller;

  _WaveAnimation({
    required this.bursts,
    required this.flights,
    required this.controller,
  });
}

class _OrbFlight {
  final int sr, sc, er, ec;
  final Color color;
  final double startFraction;

  _OrbFlight({
    required this.sr,
    required this.sc,
    required this.er,
    required this.ec,
    required this.color,
    required this.startFraction,
  });
}

class _ExplosionBurst {
  final int row, col;
  final Color color;

  _ExplosionBurst({
    required this.row,
    required this.col,
    required this.color,
  });
}
