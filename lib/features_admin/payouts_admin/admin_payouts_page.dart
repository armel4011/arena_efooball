import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/payout.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_payouts_repository.dart';
import 'package:arena/features_admin/auth_admin/widgets/totp_gate.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/admin/payout_checks.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/admin_scope_banner.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// PHASE 11 · A13 — payout validation page (CRITIQUE).
///
/// Reads pending payouts via [adminPendingPayoutsProvider] and lets
/// the admin validate them — flipping `payouts.status` to `validated`
/// + recording an `admin_audit_log` row. The provider dispatch step
/// (`validate_payout` Edge Function) lands in PHASE 11bis / 12.5.
///
/// Maps to screen A13 of `arena_v2.html`.
class AdminPayoutsPage extends ConsumerStatefulWidget {
  const AdminPayoutsPage({super.key});

  @override
  ConsumerState<AdminPayoutsPage> createState() => _AdminPayoutsPageState();
}

class _AdminPayoutsPageState extends ConsumerState<AdminPayoutsPage> {
  _PayoutMode _mode = _PayoutMode.oneByOne;
  final _batchCtrl = TextEditingController();

  @override
  void dispose() {
    _batchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final payouts = ref.watch(adminPendingPayoutsProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;

    return Scaffold(
      appBar: const ArenaAppBar(title: 'PAYOUTS ⚠'),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        image: ArenaVisuals.winnings,
        child: SafeArea(
          child: payouts.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: Text(
                'Erreur de chargement : $e',
                style: ArenaText.bodyMuted,
              ),
            ),
            data: (list) => ListView(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              children: [
                if (adminHasCountryScope(profile)) ...[
                  AdminScopeBanner(profile: profile),
                  const SizedBox(height: ArenaSpacing.md),
                ],
                _Summary(
                  mode: _mode,
                  onModeChanged: (m) => setState(() => _mode = m),
                  payouts: list,
                ),
                const SizedBox(height: ArenaSpacing.lg),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(ArenaSpacing.lg),
                    child: Text(
                      '✅ Aucun payout en attente.',
                      style: ArenaText.bodyMuted,
                      textAlign: TextAlign.center,
                    ),
                  )
                else ...[
                  for (var i = 0; i < list.length; i++) ...[
                    ArenaSectionTitle(
                      'PAYOUT ${i + 1}/${list.length}',
                      color: list[i].allAutoChecksPassed
                          ? ArenaColors.statusOk
                          : ArenaColors.statusWarn,
                    ),
                    const SizedBox(height: ArenaSpacing.sm),
                    _PayoutCard(payout: list[i]),
                    const SizedBox(height: ArenaSpacing.lg),
                  ],
                  if (_mode == _PayoutMode.batch) ...[
                    const ArenaSectionTitle(
                      'MODE BATCH',
                      color: ArenaColors.statusWarn,
                    ),
                    const SizedBox(height: ArenaSpacing.sm),
                    _BatchCard(
                      controller: _batchCtrl,
                      payouts: list,
                      onValidated: () {
                        ref.invalidate(adminPendingPayoutsProvider);
                      },
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _PayoutMode { batch, oneByOne }

class _Summary extends StatelessWidget {
  const _Summary({
    required this.mode,
    required this.onModeChanged,
    required this.payouts,
  });

  final _PayoutMode mode;
  final ValueChanged<_PayoutMode> onModeChanged;
  final List<Payout> payouts;

  @override
  Widget build(BuildContext context) {
    final total = payouts.fold<double>(0, (a, p) => a + p.amountLocal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('À verser', style: ArenaText.h3),
        ArenaBigValue(
          adminMoney(total),
          unit: payouts.isEmpty
              ? 'XAF'
              : ({for (final p in payouts) p.currency}.toList()..sort()).join(' + '),
          color: ArenaColors.tierGoldWarm,
          size: 92,
        ),
        Text(
          '${payouts.length} payouts pending',
          style: ArenaText.mono.copyWith(color: ArenaColors.tierGoldWarm),
        ),
        const SizedBox(height: ArenaSpacing.lg),
        Row(
          children: [
            Expanded(
              child: ArenaButton(
                label: '📦 BATCH',
                fullWidth: true,
                variant: mode == _PayoutMode.batch
                    ? ArenaButtonVariant.primary
                    : ArenaButtonVariant.secondary,
                onPressed: () => onModeChanged(_PayoutMode.batch),
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              child: ArenaButton(
                label: '1×1',
                fullWidth: true,
                variant: mode == _PayoutMode.oneByOne
                    ? ArenaButtonVariant.primary
                    : ArenaButtonVariant.secondary,
                onPressed: () => onModeChanged(_PayoutMode.oneByOne),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PayoutCard extends ConsumerWidget {
  const _PayoutCard({required this.payout});
  final Payout payout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allOk = payout.allAutoChecksPassed;
    final accent = allOk ? ArenaColors.statusOk : ArenaColors.statusWarn;
    final checks = buildPayoutChecks(payout, emptyLabel: 'Aucun contrôle auto');

    return ArenaSurface(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ArenaAvatar(
                initials: payout.userId.substring(0, 1).toUpperCase(),
                color:
                    allOk ? ArenaAvatarColor.green : ArenaAvatarColor.orange,
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'User ${payout.userId.substring(0, 8)}',
                      style: ArenaText.h3,
                    ),
                    Text(
                      'Compétition ${payout.competitionId.substring(0, 8)}',
                      style: ArenaText.body,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaBigValue(
            adminMoney(payout.amountLocal),
            unit: payout.currency,
            color: allOk ? accent : null,
            size: 56,
          ),
          Text(payout.payoutMethod ?? '—', style: ArenaText.mono),
          const SizedBox(height: ArenaSpacing.sm),
          Text('${checks.length} CONTRÔLES AUTO', style: ArenaText.inputLabel),
          for (final c in checks)
            Padding(
              padding: const EdgeInsets.only(top: ArenaSpacing.sm),
              child: Row(
                children: [
                  Icon(
                    c.ok ? Icons.check_circle : Icons.cancel,
                    size: 20,
                    semanticLabel: c.ok ? '✓' : '✗',
                    color: c.ok ? ArenaColors.statusOk : ArenaColors.neonRed,
                  ),
                  const SizedBox(width: ArenaSpacing.sm),
                  Expanded(
                    child: Text(
                      c.label,
                      style: c.ok ? ArenaText.body : ArenaText.h3,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: ArenaSpacing.lg),
          if (allOk)
            ArenaButton(
              label: '✅ VALIDER · ${adminMoney(payout.amountLocal)} ${payout.currency}',
              variant: ArenaButtonVariant.success,
              size: ArenaButtonSize.large,
              fullWidth: true,
              onPressed: () => _validate(context, ref),
            )
          else
            ArenaButton(
              label: '⚠ REVUE MANUELLE',
              variant: ArenaButtonVariant.secondary,
              size: ArenaButtonSize.large,
              fullWidth: true,
              onPressed: () => _manualReview(context, ref),
            ),
        ],
      ),
    );
  }

  Future<void> _validate(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final justification = await _askJustification(
      context,
      title: 'Valider ce payout ?',
      hint: 'Justification (vérifications effectuées)',
    );
    if (justification == null) return;
    if (!context.mounted) return;
    final totpOk = await TotpGate.confirm(
      context,
      ref,
      reason: 'Valider un payout · ${payout.currency} '
          '${payout.amountLocal.round()}',
    );
    if (!totpOk) return;
    try {
      await ref.read(adminPayoutsRepositoryProvider).validate(
            payoutId: payout.id,
            adminId: adminId,
            justification: justification,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'payout_validated',
        targetType: 'payout',
        targetId: payout.id,
        afterState: {
          'amount_local': payout.amountLocal,
          'currency': payout.currency,
          'justification': justification,
        },
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<void> _manualReview(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final action = await showDialog<_PayoutAction>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Revue manuelle'),
        content: const Text(
          'Au moins une vérification automatique a échoué. Tu peux quand '
          'même valider après revue, ou refuser le payout.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(_PayoutAction.cancel),
            child: const Text('FERMER'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(_PayoutAction.refuse),
            style: TextButton.styleFrom(foregroundColor: ArenaColors.neonRed),
            child: const Text('REFUSER'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(_PayoutAction.validate),
            child: const Text('VALIDER QUAND MÊME'),
          ),
        ],
      ),
    );
    if (action == null || action == _PayoutAction.cancel) return;

    if (!context.mounted) return;
    final justification = await _askJustification(
      context,
      title: action == _PayoutAction.refuse
          ? 'Refuser ce payout ?'
          : 'Valider ce payout ?',
      hint: 'Justification écrite (obligatoire)',
    );
    if (justification == null) return;
    if (!context.mounted) return;
    final totpOk = await TotpGate.confirm(
      context,
      ref,
      reason: action == _PayoutAction.refuse
          ? 'Refuser un payout'
          : 'Override validation payout (revue manuelle)',
    );
    if (!totpOk) return;

    final repo = ref.read(adminPayoutsRepositoryProvider);
    final audit = ref.read(adminAuditLogRepositoryProvider);
    try {
      if (action == _PayoutAction.validate) {
        await repo.validate(
          payoutId: payout.id,
          adminId: adminId,
          justification: justification,
        );
        await audit.record(
          adminId: adminId,
          action: 'payout_validated',
          targetType: 'payout',
          targetId: payout.id,
          afterState: {
            'justification': justification,
            'override': true,
          },
        );
      } else {
        await repo.refuse(
          payoutId: payout.id,
          adminId: adminId,
          justification: justification,
        );
        await audit.record(
          adminId: adminId,
          action: 'payout_refused',
          targetType: 'payout',
          targetId: payout.id,
          afterState: {'justification': justification},
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<String?> _askJustification(
    BuildContext context, {
    required String title,
    required String hint,
  }) async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: ArenaTextField(controller: ctrl, hint: hint, maxLines: 3),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('ANNULER'),
          ),
          TextButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (v.isEmpty) return;
              Navigator.of(c).pop(v);
            },
            child: const Text('CONFIRMER'),
          ),
        ],
      ),
    );
    // Différer la dispose pour laisser le framework finir le tear-down
    // du dialog (sinon "_dependents.isEmpty: is not true" + "controller
    // used after dispose").
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    return result;
  }

  // _buildChecks / _labelFor / _Check → features_shared/admin/payout_checks.dart
}

enum _PayoutAction { validate, refuse, cancel }


class _BatchCard extends ConsumerWidget {
  const _BatchCard({
    required this.controller,
    required this.payouts,
    required this.onValidated,
  });

  final TextEditingController controller;
  final List<Payout> payouts;
  final VoidCallback onValidated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eligible = payouts.where((p) => p.allAutoChecksPassed).toList();
    final expectedTotal = eligible.fold<double>(
      0,
      (acc, p) => acc + p.amountLocal,
    );
    final typed = int.tryParse(controller.text.replaceAll(' ', '')) ?? 0;
    final enabled = eligible.isNotEmpty && typed == expectedTotal.round();

    return ArenaSurface(
      accent: ArenaColors.statusWarn,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              style: ArenaText.body,
              children: [
                const TextSpan(text: '⚠ '),
                TextSpan(
                  text: 'Anti-erreur : ',
                  style: ArenaText.body.copyWith(fontWeight: FontWeight.w700),
                ),
                TextSpan(
                  text: 'tape le total à verser pour valider '
                      '${eligible.length} payouts éligibles.',
                ),
              ],
            ),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            'Total attendu : ${adminMoney(expectedTotal)} '
            '${({for (final p in eligible) p.currency}.toList()..sort()).join(" + ")}',
            style: ArenaText.section,
          ),
          const SizedBox(height: ArenaSpacing.xs),
          ArenaTextField(
            controller: controller,
            hint: 'Tape le montant…',
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9 ]')),
              LengthLimitingTextInputFormatter(10),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaButton(
            label: '🔒 VALIDER ${eligible.length} PAYOUTS',
            variant: ArenaButtonVariant.danger,
            size: ArenaButtonSize.large,
            fullWidth: true,
            onPressed: enabled ? () => _runBatch(context, ref, eligible) : null,
          ),
        ],
      ),
    );
  }

  Future<void> _runBatch(
    BuildContext context,
    WidgetRef ref,
    List<Payout> eligible,
  ) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final totpOk = await TotpGate.confirm(
      context,
      ref,
      reason: 'Valider ${eligible.length} payouts en batch',
    );
    if (!totpOk) return;
    final repo = ref.read(adminPayoutsRepositoryProvider);
    final audit = ref.read(adminAuditLogRepositoryProvider);
    final justification =
        'Validation batch (${eligible.length} payouts) — anti-erreur OK.';
    try {
      for (final p in eligible) {
        await repo.validate(
          payoutId: p.id,
          adminId: adminId,
          justification: justification,
        );
        await audit.record(
          adminId: adminId,
          action: 'payout_validated',
          targetType: 'payout',
          targetId: p.id,
          afterState: {
            'amount_local': p.amountLocal,
            'batch': true,
          },
        );
      }
      controller.clear();
      onValidated();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${eligible.length} payouts validés.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }
}
