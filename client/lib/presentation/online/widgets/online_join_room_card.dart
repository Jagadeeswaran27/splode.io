import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';

/// Card for joining an existing custom room using its 5-digit numeric code.
class OnlineJoinRoomCard extends StatefulWidget {
  final bool isLoading;
  final bool isOnline;
  final ValueChanged<String> onJoin;

  const OnlineJoinRoomCard({
    super.key,
    required this.isLoading,
    required this.isOnline,
    required this.onJoin,
  });

  @override
  State<OnlineJoinRoomCard> createState() => _OnlineJoinRoomCardState();
}

class _OnlineJoinRoomCardState extends State<OnlineJoinRoomCard> {
  final _codeController = TextEditingController();

  bool get _isValidCode => _codeController.text.trim().length == 5;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!widget.isOnline || widget.isLoading || !_isValidCode) return;
    FocusScope.of(context).unfocus();
    widget.onJoin(_codeController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: SplodeColors.surfaceElevated.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'JOIN BY CODE',
            style: SplodeTextStyles.outfit(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 2.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Enter the 5-digit room code shared by the host.',
            style: SplodeTextStyles.inter(fontSize: 12, color: Colors.white54),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _codeController,
            enabled: widget.isOnline && !widget.isLoading,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 5,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            style: SplodeTextStyles.outfit(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: SplodeColors.goldHighlight,
              letterSpacing: 10,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '•••••',
              hintStyle: SplodeTextStyles.outfit(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: Colors.white24,
                letterSpacing: 10,
              ),
              filled: true,
              fillColor: Colors.black.withValues(alpha: 0.30),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: SplodeColors.gold,
                  width: 1.4,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Opacity(
            opacity: (widget.isOnline && !widget.isLoading && _isValidCode)
                ? 1.0
                : 0.48,
            child: IgnorePointer(
              ignoring: !widget.isOnline || widget.isLoading || !_isValidCode,
              child: AuthButton(
                text: widget.isLoading ? 'Joining...' : 'Join Room',
                icon: const Icon(Icons.login_rounded),
                style: AuthButtonStyle.secondary,
                isLoading: widget.isLoading,
                onPressed: _submit,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
