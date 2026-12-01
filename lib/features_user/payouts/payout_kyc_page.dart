import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_stepper.dart';
import 'package:arena/features_user/payments/payment_ultra_widgets.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// PHASE 11bis · P7 — KYC document capture for large payouts.
///
/// Triggered when a player's pending payout crosses the regulatory
/// threshold (V1.0 = 100 000 XAF). Three-step capture: ID recto +
/// ID verso + selfie. The submission goes to the admin queue for
/// manual review (24h SLA target). This first wave only ships the
/// recto step — subsequent steps reuse the same layout.
///
/// Maps to screen P7 of `arena_v2.html`.
class PayoutKycPage extends StatefulWidget {
  const PayoutKycPage({
    required this.pendingAmountXaf,
    super.key,
  });

  final int pendingAmountXaf;

  @override
  State<PayoutKycPage> createState() => _PayoutKycPageState();
}

class _PayoutKycPageState extends State<PayoutKycPage> {
  int _step = 0;
  bool _captured = false;

  static const _stepCount = 3;

  List<String> _stepTitles(AppLocalizations l10n) => <String>[
        l10n.payoutKycStepIdRecto,
        l10n.payoutKycStepIdVerso,
        l10n.payoutKycStepSelfie,
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: ArenaAppBar(title: l10n.payoutKycAppBarTitle),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              _PendingAmountCard(amountXaf: widget.pendingAmountXaf)
                  .animate()
                  .fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.lg),
              ArenaStepper(totalSteps: _stepCount, currentStep: _step),
              const SizedBox(height: ArenaSpacing.sm),
              ArenaChromeText(
                'ÉTAPE ${(_step + 1).toString().padLeft(2, '0')}/$_stepCount · ${_stepTitles(l10n)[_step].toUpperCase()}',
                style: ArenaText.section,
                color: kMoneyGold,
              ),
              const SizedBox(height: ArenaSpacing.lg),
              _CaptureCard(
                captured: _captured,
                onCapture: () => setState(() => _captured = true),
                onRetake: () => setState(() => _captured = false),
              ).animate(delay: 200.ms).fadeIn(
                    duration: ArenaDurations.medium,
                  ),
              const SizedBox(height: ArenaSpacing.lg),
              PaymentStepTitle(l10n.payoutKycAcceptedDocsLabel),
              const SizedBox(height: ArenaSpacing.sm),
              const _AcceptedDocs()
                  .animate(delay: 100.ms)
                  .fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.md),
              const _SecurityNote(),
              const SizedBox(height: ArenaSpacing.xl),
              ArenaButton(
                label: _step == _stepCount - 1
                    ? l10n.payoutKycSubmitForReview
                    : l10n.payoutKycNextRectoRequired,
                fullWidth: true,
                size: ArenaButtonSize.large,
                onPressed: _captured
                    ? () {
                        if (_step == _stepCount - 1) {
                          Navigator.maybePop(context, true);
                        } else {
                          setState(() {
                            _step++;
                            _captured = false;
                          });
                        }
                      }
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingAmountCard extends StatelessWidget {
  const _PendingAmountCard({required this.amountXaf});

  final int amountXaf;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final amount = _formatXaf(amountXaf);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: ArenaBigValue(
            amount,
            color: kMoneyGold,
            unit: 'XAF',
            size: 92,
          ),
        ),
        const SizedBox(height: ArenaSpacing.sm),
        ArenaNotice(
          color: ArenaColors.statusWarn,
          title: l10n.payoutKycPendingGain(amount),
          message: l10n.payoutKycPendingExplain,
        ),
      ],
    );
  }
}

class _AcceptedDocs extends StatelessWidget {
  const _AcceptedDocs();

  List<(String, String)> _docs(AppLocalizations l10n) => <(String, String)>[
        ('🪪', l10n.payoutKycDocNationalId),
        ('📘', l10n.payoutKycDocPassport),
        ('🚗', l10n.payoutKycDocDriverLicense),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final docs = _docs(l10n);
    Widget emoji(String e) => Text(e, style: const TextStyle(fontSize: 24));
    // Texte agrandi : trois colonnes couperaient les mots → lignes.
    if (MediaQuery.textScalerOf(context).scale(10) > 12) {
      return ArenaRowGroup(
        children: [
          for (final (e, label) in docs)
            ArenaListRow(leading: emoji(e), title: label),
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (e, label)) in docs.indexed) ...[
            if (i > 0) const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              child: ArenaSurface(
                padding: const EdgeInsets.all(ArenaSpacing.sm),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    children: [
                      emoji(e),
                      const SizedBox(height: ArenaSpacing.sm),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: ArenaText.body,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CaptureCard extends StatelessWidget {
  const _CaptureCard({
    required this.captured,
    required this.onCapture,
    required this.onRetake,
  });

  final bool captured;
  final VoidCallback onCapture;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accent = captured ? ArenaColors.statusOk : kMoneyGold;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ArenaSurface(
          accent: accent,
          padding: const EdgeInsets.all(ArenaSpacing.sm),
          child: CustomPaint(
            painter: _FramePainter(accent),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 180),
              padding: const EdgeInsets.all(ArenaSpacing.xxl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    captured ? Icons.check_circle : Icons.badge,
                    size: 60,
                    color: accent,
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  Text(
                    captured
                        ? l10n.payoutKycPhotoCaptured
                        : l10n.payoutKycPhotographFront,
                    textAlign: TextAlign.center,
                    style: ArenaText.h1.copyWith(fontSize: 26),
                  ),
                  if (!captured) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.payoutKycCaptureHint,
                      textAlign: TextAlign.center,
                      style: ArenaText.body,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: ArenaSpacing.md),
        if (captured)
          ArenaButton(
            label: l10n.payoutKycRetake,
            variant: ArenaButtonVariant.secondary,
            onPressed: onRetake,
          )
        else
          ArenaButton(
            label: l10n.payoutKycTakePhoto,
            size: ArenaButtonSize.large,
            onPressed: onCapture,
          ),
      ],
    );
  }
}

/// Repères de cadrage aux quatre coins de la zone de capture.
class _FramePainter extends CustomPainter {
  const _FramePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const l = 28.0;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = color;
    for (final (x, dx) in [(2.0, l), (size.width - 2, -l)]) {
      for (final (y, dy) in [(2.0, l), (size.height - 2, -l)]) {
        canvas.drawPath(
          Path()
            ..moveTo(x + dx, y)
            ..lineTo(x, y)
            ..lineTo(x, y + dy),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.color != color;
}

class _SecurityNote extends StatelessWidget {
  const _SecurityNote();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaNotice(
      color: ArenaColors.signalBlue,
      icon: Icons.lock,
      child: Text.rich(
        TextSpan(
          style: ArenaText.body.copyWith(fontSize: 13),
          children: [
            TextSpan(
              text: l10n.payoutKycSecurityLabel,
              style: ArenaText.h3,
            ),
            TextSpan(text: l10n.payoutKycSecurityNote),
          ],
        ),
      ),
    );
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
