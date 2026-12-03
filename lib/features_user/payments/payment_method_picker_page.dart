import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/competition_payment_option.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_user/payments/payment_method.dart';
import 'package:arena/features_user/payments/payment_ultra_widgets.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// PHASE 11bis · P1 — picker d'opérateur Mobile Money.
///
/// Reçoit les [options] de paiement DÉJÀ filtrées sur le pays choisi par le
/// joueur (Orange Money, MTN MoMo, Wave, Moov… définis librement par l'admin
/// créateur). Sélection → retourne l'option choisie à la page appelante, qui
/// enchaîne sur P2.
class PaymentMethodPickerPage extends StatefulWidget {
  const PaymentMethodPickerPage({
    required this.amountXaf,
    required this.contextLabel,
    required this.options,
    this.onConfirm,
    super.key,
    this.currency = 'XAF',
  });

  final int amountXaf;
  /// Devise affichée (celle de la compétition).
  final String currency;
  final String contextLabel;
  final List<CompetitionPaymentOption> options;
  final ValueChanged<CompetitionPaymentOption>? onConfirm;

  @override
  State<PaymentMethodPickerPage> createState() =>
      _PaymentMethodPickerPageState();
}

class _PaymentMethodPickerPageState extends State<PaymentMethodPickerPage> {
  late CompetitionPaymentOption? _selected =
      widget.options.isEmpty ? null : widget.options.first;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: ArenaAppBar(title: l10n.paymentPickerAppBarTitle),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              PaymentAmountHero(
                label: l10n.paymentPickerAmountLabel,
                amount: _formatXaf(widget.amountXaf),
                caption: '${widget.currency} · ${widget.contextLabel}',
              ).animate().fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.lg),
              PaymentStepTitle(l10n.paymentPickerMobileMoneySection),
              const SizedBox(height: ArenaSpacing.sm),
              for (final o in widget.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                  child: _OperatorTile(
                    option: o,
                    selected: _selected?.id == o.id,
                    onTap: () => setState(() => _selected = o),
                  ),
                ),
              const SizedBox(height: ArenaSpacing.xl),
              ArenaButton(
                label: l10n.paymentPickerContinueButton,
                fullWidth: true,
                size: ArenaButtonSize.large,
                onPressed: _selected == null
                    ? null
                    : () {
                        final choice = _selected!;
                        final cb = widget.onConfirm;
                        if (cb != null) {
                          cb(choice);
                        } else {
                          Navigator.maybePop(context, choice);
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OperatorTile extends StatelessWidget {
  const _OperatorTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final CompetitionPaymentOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final operator = PaymentOperator.fromOption(option);
    // Aperçu discret du code de transfert (tronqué si long) — le code
    // complet reste visible en P2.
    final preview = _previewCode(option.transferCode);
    return ArenaSurface(
      onTap: onTap,
      accent: selected ? kMoneyGold : null,
      edgeWidth: selected ? 2 : 1,
      padding: const EdgeInsets.all(ArenaSpacing.lg),
      child: Row(
        children: [
          PaymentOperatorLogo(operator: operator, size: 76),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  operator.label,
                  style: ArenaText.h2.copyWith(height: 1.1),
                ),
                if (preview != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    preview,
                    style: ArenaText.mono.copyWith(fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
          AnimatedContainer(
            duration: ArenaDurations.short,
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: selected ? ArenaUltra.button(kMoneyGold) : null,
              border: selected
                  ? null
                  : Border.all(color: ArenaColors.silverDim),
            ),
            alignment: Alignment.center,
            child: selected
                ? const Icon(Icons.check, size: 17, color: ArenaColors.void_)
                : null,
          ),
        ],
      ),
    );
  }

  static String? _previewCode(String code) {
    final c = code.trim();
    if (c.isEmpty) return null;
    if (c.length <= 14) return c;
    return '${c.substring(0, 12)}…';
  }
}

String _formatXaf(int amount) {
  final s = amount.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  return buf.toString();
}
