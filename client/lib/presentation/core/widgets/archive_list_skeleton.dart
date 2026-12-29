import 'package:material_ui/material_ui.dart';

/// Shimmering skeleton rows matching the exact layout of Online and Bot
/// battle archive cards during initial loading.
class ArchiveListSkeleton extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  final int? itemCount;

  const ArchiveListSkeleton({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(24, 4, 24, 24),
    this.itemCount,
  });

  @override
  State<ArchiveListSkeleton> createState() => _ArchiveListSkeletonState();
}

class _ArchiveListSkeletonState extends State<ArchiveListSkeleton>
    with SingleTickerProviderStateMixin {
  static const double _estimatedRowHeight = 64.0;
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final computedCount = widget.itemCount ??
            (constraints.maxHeight.isFinite
                ? (constraints.maxHeight / _estimatedRowHeight).ceil().clamp(
                    6,
                    30,
                  )
                : 12);

        return AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final alpha = 0.045 + (_controller.value * 0.065);
            final barColor = Colors.white.withValues(alpha: alpha);
            final subtleBarColor = Colors.white.withValues(alpha: alpha * 0.72);

            return ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              padding: widget.padding,
              itemCount: computedCount,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                thickness: 0.6,
                indent: 19,
                color: Colors.white.withValues(alpha: 0.06),
              ),
              itemBuilder: (_, index) => _SkeletonArchiveRow(
                barColor: barColor,
                subtleBarColor: subtleBarColor,
                titleFraction: index.isEven ? 0.56 : 0.44,
                metaFraction: index % 3 == 0 ? 0.62 : 0.48,
              ),
            );
          },
        );
      },
    );
  }
}

class _SkeletonArchiveRow extends StatelessWidget {
  final Color barColor;
  final Color subtleBarColor;
  final double titleFraction;
  final double metaFraction;

  const _SkeletonArchiveRow({
    required this.barColor,
    required this.subtleBarColor,
    required this.titleFraction,
    required this.metaFraction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              margin: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: barColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: titleFraction,
                          child: _Bar(height: 14, color: barColor),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _Bar(width: 48, height: 13, color: barColor),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: metaFraction,
                          child: _Bar(height: 10, color: subtleBarColor),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _Bar(width: 64, height: 10, color: subtleBarColor),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final double? width;
  final double height;
  final Color color;

  const _Bar({this.width, required this.height, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
