import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/utils/splode_haptics.dart';

/// Debounced obsidian search field for filtering Battle Archive entries.
class ArchiveSearchField extends StatefulWidget {
  final String initialQuery;
  final String hintText;
  final ValueChanged<String> onChanged;
  final Duration debounceDuration;

  const ArchiveSearchField({
    super.key,
    required this.initialQuery,
    required this.hintText,
    required this.onChanged,
    this.debounceDuration = const Duration(milliseconds: 300),
  });

  @override
  State<ArchiveSearchField> createState() => _ArchiveSearchFieldState();
}

class _ArchiveSearchFieldState extends State<ArchiveSearchField> {
  late final TextEditingController _controller;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
  }

  @override
  void didUpdateWidget(ArchiveSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery.isEmpty &&
        oldWidget.initialQuery.isNotEmpty &&
        _controller.text.isNotEmpty) {
      _debounce?.cancel();
      _controller.clear();
    }
  }

  void _onTextChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(widget.debounceDuration, () {
      if (mounted) widget.onChanged(value);
    });
  }

  void _clear() {
    _debounce?.cancel();
    _controller.clear();
    setState(() {});
    widget.onChanged('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      onChanged: _onTextChanged,
      onSubmitted: (value) {
        _debounce?.cancel();
        widget.onChanged(value);
      },
      textInputAction: TextInputAction.search,
      style: SplodeTextStyles.inter(fontSize: 13.5, color: Colors.white),
      cursorColor: SplodeColors.goldHighlight,
      decoration: InputDecoration(
        isDense: true,
        hintText: widget.hintText,
        hintStyle: SplodeTextStyles.inter(
          fontSize: 13,
          color: Colors.white38,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 19,
          color: Colors.white38,
        ),
        suffixIcon: _controller.text.isNotEmpty
            ? IconButton(
                tooltip: 'Clear search',
                icon: const Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: Colors.white54,
                ),
                onPressed: _clear,
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.04),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 11,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: 0.10),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: SplodeColors.gold.withValues(alpha: 0.55),
            width: 1,
          ),
        ),
      ),
    );
  }
}

/// Compact pill chip used inside horizontal Battle Archive filter bars.
class ArchiveFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color accentColor;

  const ArchiveFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor = SplodeColors.gold,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        SplodeHaptics.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.035),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? accentColor.withValues(alpha: 0.60)
                : Colors.white.withValues(alpha: 0.10),
            width: 0.9,
          ),
        ),
        child: Text(
          label,
          style: SplodeTextStyles.outfit(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? SplodeColors.goldHighlight : Colors.white60,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

/// Subtle vertical separator between pill groups in an archive filter row.
class ArchiveFilterDivider extends StatelessWidget {
  const ArchiveFilterDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 16,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: Colors.white.withValues(alpha: 0.12),
    );
  }
}
