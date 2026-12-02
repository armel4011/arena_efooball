import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:flutter/material.dart';

/// Or des écrans d'argent (montants, gains).
const Color kMoneyGold = ArenaColors.tierGoldWarm;

/// Tête des écrans d'argent : libellé, montant géant, légende, visuel.
/// Le visuel est À CÔTÉ du montant (jamais dessous) pour qu'il reste lisible.
class PaymentAmountHero extends StatelessWidget {
  const PaymentAmountHero({
    required this.label,
    required this.amount,
    required this.caption,
    this.unit,
    super.key,
  });

  final String label;
  final String amount;
  final String caption;
  final String? unit;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: ArenaText.bodyMuted),
                ArenaBigValue(amount, color: kMoneyGold, size: 92, unit: unit),
                const SizedBox(height: ArenaSpacing.xs),
                Text(
                  caption,
                  style: ArenaText.mono.copyWith(
                    color: kMoneyGold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const ArenaOrb(asset: ArenaVisuals.winnings, size: 124),
        ],
      );
}

/// Cercles concentriques autour d'un statut de paiement.
class PaymentRings extends StatelessWidget {
  const PaymentRings({
    required this.color,
    required this.child,
    this.size = 240,
    super.key,
  });

  final Color color;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: CustomPaint(
          painter: _RingsPainter(color),
          child: SizedBox.square(dimension: size, child: Center(child: child)),
        ),
      );
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    for (final (k, a) in const [(1.0, 0.16), (0.84, 0.28), (0.68, 0.45)]) {
      canvas.drawCircle(
        c,
        r * k - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color;
}

/// Médaillon plein en relief (réussi / refusé).
class PaymentStatusOrb extends StatelessWidget {
  const PaymentStatusOrb({required this.icon, required this.color, super.key});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 124,
        height: 124,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: ArenaUltra.button(color),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 40),
          ],
        ),
        child: Icon(
          icon,
          size: 66,
          color: color.computeLuminance() > 0.25
              ? ArenaColors.void_
              : ArenaColors.bone,
        ),
      );
}

/// Titre d'étape : pastille numérotée, ou chevrons si [step] est `null`.
class PaymentStepTitle extends StatelessWidget {
  const PaymentStepTitle(this.label, {this.step, super.key});

  final String label;
  final int? step;

  @override
  Widget build(BuildContext context) => ArenaSectionTitle(
        label,
        color: kMoneyGold,
        leading: step == null
            ? null
            : Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: ArenaUltra.button(kMoneyGold),
                ),
                child: FittedBox(
                  child: Text(
                    '$step',
                    style: ArenaText.section.copyWith(color: ArenaColors.void_),
                  ),
                ),
              ),
      );
}
