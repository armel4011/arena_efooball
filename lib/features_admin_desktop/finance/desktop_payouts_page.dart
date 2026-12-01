import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/payout.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_payouts_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_scope_banner.dart';
import 'package:arena/features_admin_desktop/shared/desktop_totp_gate.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/admin/payout_checks.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Finance · Payouts (desktop) — file des payouts en attente de
/// validation, avec un tableau par carte, statuts colorés et actions
/// protégées par le step-up TOTP.
///
/// Réutilise [adminPendingPayoutsProvider], [adminPayoutsRepositoryProvider]
/// et [adminAuditLogRepositoryProvider] (mêmes providers que le mobile).
class DesktopPayoutsPage extends ConsumerWidget {
  const DesktopPayoutsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payoutsAsync = ref.watch(adminPendingPayoutsProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;

    return DeskPage(
      title: 'PAYOUTS',
      orb: ArenaVisuals.winnings,
      actions: [
        DeskRefresh(
          onPressed: () => ref.invalidate(adminPendingPayoutsProvider),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adminHasCountryScope(profile))
            DesktopScopeBanner(profile: profile),
          Expanded(child: _body(context, ref, payoutsAsync)),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Payout>> payoutsAsync,
  ) {
    return payoutsAsync.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: InfoBar(
          title: const Text('Impossible de charger les payouts'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const DeskEmpty(
            color: ArenaColors.statusOk,
            message: 'Aucun payout en attente de validation.',
          );
        }
        return ListView(
          padding: kDeskListPadding,
          children: [
            _SummaryCard(payouts: list),
            const SizedBox(height: ArenaSpacing.xl),
            DeskGrid(
              children: [for (final p in list) _PayoutCard(payout: p)],
            ),
          ],
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.payouts});

  final List<Payout> payouts;

  @override
  Widget build(BuildContext context) {
    final total = payouts.fold<double>(0, (acc, p) => acc + p.amountLocal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('À verser', style: deskMuted),
        DeskAmount(
          '${adminMoney(total)} '
          '${payouts.isEmpty ? 'XAF' : ({for (final p in payouts) p.currency}.toList()..sort()).join(' + ')}',
          color: ArenaColors.tierGoldWarm,
          size: 92,
        ),
        Text(
          '${payouts.length} en attente',
          style: ArenaText.h3.copyWith(fontSize: 15),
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
    final checks = buildPayoutChecks(payout);

    final idStyle = ArenaText.h3.copyWith(fontSize: 16);
    return DeskCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DesktopAvatar(name: payout.userId, color: accent, size: 52),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Joueur ${_shortId(payout.userId)}', style: idStyle),
                    Text(
                      'Compétition ${_shortId(payout.competitionId)}',
                      style: deskMuted,
                    ),
                    Text(payout.payoutMethod ?? '—', style: deskMuted),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          DeskAmount(
            '${adminMoney(payout.amountLocal)} ${payout.currency}',
            color: allOk ? ArenaColors.statusOk : null,
            size: 52,
          ),
          const SizedBox(height: ArenaSpacing.lg),
          Text(
            '${checks.length} CONTRÔLES AUTOMATIQUES',
            style: deskOverline,
          ),
          const SizedBox(height: ArenaSpacing.sm),
          for (final c in checks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    c.ok ? FluentIcons.completed_solid : FluentIcons.warning,
                    size: 18,
                    color: c.ok ? ArenaColors.statusOk : ArenaColors.neonRed,
                  ),
                  const SizedBox(width: ArenaSpacing.md),
                  Expanded(
                    child: Text(
                      c.label,
                      style: c.ok
                          ? deskBody
                          : deskBody.copyWith(
                              color: deskLight(ArenaColors.neonRed),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          const Spacer(),
          const SizedBox(height: ArenaSpacing.lg),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: DeskButton(
                  label: 'Refuser',
                  solid: false,
                  large: true,
                  expand: true,
                  onPressed: () => _refuse(context, ref),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: DeskButton(
                  label: allOk
                      ? 'Valider · ${adminMoney(payout.amountLocal)} '
                          '${payout.currency}'
                      : 'Valider (revue manuelle)',
                  color: accent,
                  large: true,
                  expand: true,
                  onPressed: () => _validate(context, ref),
                ),
              ),
            ],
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
    if (justification == null || !context.mounted) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Valider un payout · ${payout.currency} '
          '${adminMoney(payout.amountLocal)}',
    );
    if (!totpOk || !context.mounted) return;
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
      ref.invalidate(adminPendingPayoutsProvider);
      if (!context.mounted) return;
      await _showResult(context, 'Payout validé.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<void> _refuse(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final justification = await _askJustification(
      context,
      title: 'Refuser ce payout ?',
      hint: 'Justification écrite (obligatoire)',
    );
    if (justification == null || !context.mounted) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Refuser un payout',
    );
    if (!totpOk || !context.mounted) return;
    try {
      await ref.read(adminPayoutsRepositoryProvider).refuse(
            payoutId: payout.id,
            adminId: adminId,
            justification: justification,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'payout_refused',
        targetType: 'payout',
        targetId: payout.id,
        afterState: {'justification': justification},
      );
      ref.invalidate(adminPendingPayoutsProvider);
      if (!context.mounted) return;
      await _showResult(context, 'Payout refusé.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  // _buildChecks / _labelFor / _Check → features_shared/admin/payout_checks.dart
}



// ─────────────────────────────────────────────────────────────────────
// Helpers partagés (dialogs + formatage) — locaux à la feature finance.
// ─────────────────────────────────────────────────────────────────────

Future<String?> _askJustification(
  BuildContext context, {
  required String title,
  required String hint,
}) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
      title: Text(title),
      content: TextBox(
        padding: kDesktopFieldPadding,
        decoration: kDesktopFieldDecoration,
        foregroundDecoration: kDesktopFieldBorder,
        controller: controller,
        placeholder: hint,
        maxLines: 3,
        autofocus: true,
      ),
      actions: [
        Button(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final v = controller.text.trim();
            if (v.isEmpty) return;
            Navigator.of(ctx).pop(v);
          },
          child: const Text('Confirmer'),
        ),
      ],
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  return result;
}

Future<void> _showResult(
  BuildContext context,
  String message, {
  required bool isError,
}) async {
  await displayInfoBar(
    context,
    builder: (ctx, close) => InfoBar(
      title: Text(isError ? 'Échec' : 'Succès'),
      content: Text(message),
      severity: isError ? InfoBarSeverity.error : InfoBarSeverity.success,
      onClose: close,
    ),
  );
}

String _shortId(String id) =>
    id.length <= 8 ? id : id.substring(0, 8).toUpperCase();
