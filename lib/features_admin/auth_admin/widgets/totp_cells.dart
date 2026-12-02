import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Saisie du code à 6 chiffres : six cases, un champ invisible par-dessus.
class TotpCells extends StatelessWidget {
  const TotpCells({
    required this.controller,
    required this.enabled,
    this.focusNode,
    this.autofocus = false,
    this.textInputAction,
    this.label,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool enabled;
  final bool autofocus;
  final TextInputAction? textInputAction;

  /// Nom du champ pour les lecteurs d'écran.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final height = 34 + MediaQuery.textScalerOf(context).scale(38);
    return Stack(
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < 6; i++) ...[
                  if (i > 0) const SizedBox(width: ArenaSpacing.sm),
                  Expanded(
                    child: _Cell(
                      digit: i < value.text.length ? value.text[i] : '',
                      isCurrent: i == value.text.length && enabled,
                      height: height,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            alwaysIncludeSemantics: true,
            child: Semantics(
              label: label,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                autofocus: autofocus,
                keyboardType: TextInputType.number,
                textInputAction: textInputAction,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  contentPadding: EdgeInsets.symmetric(vertical: height / 2),
                ),
                showCursor: false,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.digit,
    required this.isCurrent,
    required this.height,
  });

  final String digit;
  final bool isCurrent;
  final double height;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final filled = digit.isNotEmpty;
    return Container(
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: filled ? ArenaUltra.tint(accent) : ArenaUltra.glass,
        borderRadius: BorderRadius.circular(ArenaRadius.lg),
        border: Border.all(
          color: isCurrent
              ? accent
              : accent.withValues(alpha: filled ? 0.6 : 0.25),
          width: isCurrent ? 2 : 1,
        ),
      ),
      child: Text(
        digit,
        style: ArenaText.display.copyWith(fontSize: 38, height: 1.1),
      ),
    );
  }
}
