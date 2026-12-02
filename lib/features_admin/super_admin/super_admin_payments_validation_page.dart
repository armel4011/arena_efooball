import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/core/utils/sentry_trace.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_payments_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_ultra.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/admin/payment_labels.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_card.dart';
import 'package:arena/features_shared/widgets/arena_image_viewer.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// PHASE 11bis · SA — Validation manuelle des paiements P2P.
///
/// Le super-admin voit la file des paiements `awaiting_admin` (triés du
/// plus ancien au plus récent), avec pour chaque ligne : joueur,
/// compétition, montant, méthode + numéro payeur, temps écoulé depuis
/// réception.
///
/// Deux actions par carte : **VALIDER** (status → succeeded → trigger
/// DB insère la registration en confirmed) et **REFUSER** (status →
/// rejected + raison saisie). L'onglet *Historique* liste les rows
/// fermés (validés / rejetés).
class SuperAdminPaymentsValidationPage extends ConsumerStatefulWidget {
  const SuperAdminPaymentsValidationPage({super.key});

  @override
  ConsumerState<SuperAdminPaymentsValidationPage> createState() =>
      _SuperAdminPaymentsValidationPageState();
}

class _SuperAdminPaymentsValidationPageState
    extends ConsumerState<SuperAdminPaymentsValidationPage> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: const ArenaAppBar(title: 'Validation paiements'),
        body: ArenaScreenBackground(
          accent: ArenaColors.neonRed,
          child: SafeArea(
            child: Column(
              children: [
                const SuperTabBar(
                  scrollable: true,
                  labels: ['EN ATTENTE', 'REMBOURSEMENTS', 'HISTORIQUE'],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _PendingList(onValidate: _validate, onReject: _reject),
                      _RefundList(onRefund: _markRefunded),
                      const _HistoryList(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _validate(AdminPaymentRow row) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Valider le paiement ?'),
        content: Text(
          'Vérifie sur ton compte ${paymentMethodLabel(row.payment.payerMethod)} '
          'que tu as bien reçu ${adminMoney(row.payment.amountLocal)} '
          '${row.payment.currency} depuis '
          'le numéro ${row.payment.payerPhone ?? "—"}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ArenaColors.statusOk),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('VALIDER'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final applied = await traceAsync(
        'admin.payment.validate',
        'p2p manual ${row.payment.amountLocal} ${row.payment.currency}',
        () => ref.read(adminPaymentsRepositoryProvider).validate(
              paymentId: row.payment.id,
              adminId: adminId,
            ),
      );
      if (!applied) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Ce paiement n'est plus en attente (déjà traité). "
              'Actualisez la liste.',
            ),
          ),
        );
        return;
      }
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'payment_validated',
        targetType: 'payment',
        targetId: row.payment.id,
        afterState: {
          'user_id': row.payment.userId,
          'competition_id': row.payment.competitionId,
          'amount_local': row.payment.amountLocal,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Paiement validé · ${row.username} inscrit.'),
          backgroundColor: ArenaColors.statusOk,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<void> _reject(AdminPaymentRow row) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Refuser le paiement ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Justification (affichée au joueur sur P5) :',
              style: ArenaText.bodyMuted,
            ),
            const SizedBox(height: ArenaSpacing.sm),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Ex. montant incorrect, transaction introuvable…',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ArenaColors.neonRed),
            onPressed: () {
              final r = reasonCtrl.text.trim();
              if (r.isEmpty) return;
              Navigator.pop(ctx, r);
            },
            child: const Text('REFUSER'),
          ),
        ],
      ),
    );
    // Différer la dispose pour laisser le framework finir le tear-down
    // du dialog avant de libérer le controller.
    WidgetsBinding.instance.addPostFrameCallback((_) => reasonCtrl.dispose());
    if (reason == null || !mounted) return;
    try {
      final applied = await ref.read(adminPaymentsRepositoryProvider).reject(
            paymentId: row.payment.id,
            adminId: adminId,
            reason: reason,
          );
      if (!applied) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Ce paiement n'est plus en attente (déjà traité). "
              'Actualisez la liste.',
            ),
          ),
        );
        return;
      }
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'payment_rejected',
        targetType: 'payment',
        targetId: row.payment.id,
        afterState: {'rejection_reason': reason},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Paiement refusé · ${row.username} notifié.'),
          backgroundColor: ArenaColors.neonRed,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<void> _markRefunded(AdminPaymentRow row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmer le remboursement ?'),
        content: Text(
          'Confirme avoir rembourse ${adminMoney(row.payment.amountLocal)} '
          '${row.payment.currency} a ${row.username} sur le '
          '${paymentMethodLabel(row.payment.payerMethod)} '
          '${row.payment.payerPhone ?? "—"}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ArenaColors.statusOk),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('MARQUER REMBOURSÉ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(adminPaymentsRepositoryProvider)
          .markRefunded(row.payment.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Remboursement marqué · ${row.username} notifié.'),
          backgroundColor: ArenaColors.statusOk,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur : ${arenaErrorMessage(e)}')),
      );
    }
  }
}

/// Onglet REMBOURSEMENTS — paiements `refund_pending` (compétition annulée)
/// à rembourser manuellement via Mobile Money.
class _RefundList extends ConsumerWidget {
  const _RefundList({required this.onRefund});

  final Future<void> Function(AdminPaymentRow) onRefund;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminRefundPendingProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          child: Text('Erreur : $e', style: ArenaText.bodyMuted),
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const SuperEmpty(
            emoji: '💸',
            label: 'Aucun remboursement en attente.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: ArenaSpacing.md),
          itemBuilder: (_, i) => _RefundCard(
            row: list[i],
            onRefund: () => onRefund(list[i]),
          ),
        );
      },
    );
  }
}

class _RefundCard extends StatelessWidget {
  const _RefundCard({required this.row, required this.onRefund});

  final AdminPaymentRow row;
  final VoidCallback onRefund;

  @override
  Widget build(BuildContext context) {
    final p = row.payment;
    return ArenaCard(
      borderColor: ArenaColors.statusWarn,
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PayerHead(row: row, color: ArenaAvatarColor.orange),
          const SizedBox(height: ArenaSpacing.sm),
          _Amount(
            label: 'A rembourser',
            row: row,
            color: ArenaColors.statusWarn,
          ),
          _Facts(
            facts: [
              ('Méthode', paymentMethodLabel(p.payerMethod)),
              ('Numéro', p.payerPhone ?? '—'),
              ('Référence', 'ARENA-${p.id.substring(0, 8).toUpperCase()}'),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          ArenaButton(
            label: '✓ MARQUER REMBOURSÉ',
            variant: ArenaButtonVariant.success,
            fullWidth: true,
            onPressed: onRefund,
          ),
        ],
      ),
    );
  }
}

/// En-tête d'une carte : avatar, joueur, compétition, étiquette éventuelle.
class _PayerHead extends StatelessWidget {
  const _PayerHead({required this.row, required this.color, this.tag});

  final AdminPaymentRow row;
  final ArenaAvatarColor color;
  final Widget? tag;

  @override
  Widget build(BuildContext context) => SuperHead(
        avatar: ArenaAvatar(
          initials: row.username.isEmpty ? '?' : row.username[0],
          color: color,
          size: ArenaAvatarSize.lg,
        ),
        tag: tag,
        children: [
          SuperName(row.username, maxLines: null),
          Text(row.competitionName, style: ArenaText.bodyMuted),
        ],
      );
}

/// Montant géant avec sa devise.
class _Amount extends StatelessWidget {
  const _Amount({required this.label, required this.row, required this.color});

  final String label;
  final AdminPaymentRow row;
  final Color color;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: ArenaText.bodyMuted),
            ArenaBigValue(
              adminMoney(row.payment.amountLocal),
              unit: row.payment.currency,
              color: color,
              size: 76,
            ),
            const SizedBox(height: ArenaSpacing.sm),
          ],
        ),
      );
}

/// Récapitulatif « libellé … valeur ».
class _Facts extends StatelessWidget {
  const _Facts({required this.facts});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => ArenaRowGroup(
        children: [
          for (final f in facts) ArenaFactRow(label: f.$1, value: f.$2),
        ],
      );
}

class _PendingList extends ConsumerWidget {
  const _PendingList({required this.onValidate, required this.onReject});

  final Future<void> Function(AdminPaymentRow) onValidate;
  final Future<void> Function(AdminPaymentRow) onReject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPendingPaymentsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          child: Text('Erreur : $e', style: ArenaText.bodyMuted),
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const SuperEmpty(
            emoji: '🌴',
            label: 'Rien à valider pour le moment.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: ArenaSpacing.md),
          itemBuilder: (_, i) => _PendingCard(
            row: list[i],
            onValidate: () => onValidate(list[i]),
            onReject: () => onReject(list[i]),
          ),
        );
      },
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({
    required this.row,
    required this.onValidate,
    required this.onReject,
  });

  final AdminPaymentRow row;
  final VoidCallback onValidate;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final p = row.payment;
    final age = DateTime.now().difference(p.createdAt);
    final ageLabel = _ageLabel(age);
    final urgent = age.inHours >= 1;
    final color = urgent ? ArenaColors.statusWarn : ArenaColors.signalBlue;
    return ArenaCard(
      borderColor: color,
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PayerHead(
            row: row,
            color: urgent ? ArenaAvatarColor.orange : ArenaAvatarColor.blue,
            tag: SuperTag('⏱ $ageLabel', color: color),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          _Amount(label: 'Montant', row: row, color: ArenaColors.signalBlue),
          _Facts(
            facts: [
              ('Méthode', paymentMethodLabel(p.payerMethod)),
              ('Numéro payeur', p.payerPhone ?? '—'),
              (
                'Reçu le',
                DateFormat('dd/MM HH:mm').format(p.createdAt.toLocal()),
              ),
              ('Référence', 'ARENA-${p.id.substring(0, 8).toUpperCase()}'),
            ],
          ),
          if (p.hasProof) ...[
            const SizedBox(height: ArenaSpacing.sm),
            _PaymentProofPreview(proofPath: p.proofPath!),
          ],
          const SizedBox(height: ArenaSpacing.md),
          Row(
            children: [
              Expanded(
                child: ArenaButton(
                  label: '✗ REFUSER',
                  variant: ArenaButtonVariant.secondary,
                  onPressed: onReject,
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Expanded(
                child: ArenaButton(
                  label: '✓ VALIDER',
                  variant: ArenaButtonVariant.success,
                  onPressed: onValidate,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _ageLabel(Duration d) {
    if (d.inMinutes < 1) return "à l'instant";
    if (d.inHours < 1) return 'il y a ${d.inMinutes} min';
    if (d.inDays < 1) return 'il y a ${d.inHours}h';
    return 'il y a ${d.inDays}j';
  }
}

class _HistoryList extends ConsumerWidget {
  const _HistoryList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPaymentsHistoryProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('Erreur : $e', style: ArenaText.bodyMuted),
      ),
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: Text(
                "Pas encore d'historique.",
                style: ArenaText.bodyMuted,
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: ArenaSpacing.xs),
          itemBuilder: (_, i) => _HistoryCard(row: list[i]),
        );
      },
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.row});

  final AdminPaymentRow row;

  @override
  Widget build(BuildContext context) {
    final p = row.payment;
    final (label, color) = switch (p.status) {
      'succeeded' => ('VALIDÉ', ArenaColors.statusOk),
      'rejected' => ('REFUSÉ', ArenaColors.neonRed),
      _ => ('—', ArenaColors.silver),
    };
    return ArenaCard(
      borderColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SuperName(row.username, size: 24, maxLines: null),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              SuperTag(label, color: color),
            ],
          ),
          Text(
            '${row.competitionName} · ${adminMoney(p.amountLocal)} ${p.currency} · '
            '${paymentMethodLabel(p.payerMethod)}',
            style: ArenaText.body,
          ),
          if (p.rejectionReason != null) ...[
            const SizedBox(height: 4),
            Text('Refus : ${p.rejectionReason}', style: ArenaText.body),
          ],
          const SizedBox(height: 4),
          Text(
            DateFormat('dd/MM/yyyy HH:mm').format(
              (p.validatedAt ?? p.createdAt).toLocal(),
            ),
            style: ArenaText.monoSmall,
          ),
        ],
      ),
    );
  }
}

// _methodLabel → paymentMethodLabel (features_shared/admin/payment_labels.dart)

// _xaf → adminMoney (features_shared/admin/admin_formatters.dart)

/// Vignette cliquable de la capture d'inscription jointe par le joueur (URL
/// signée à la demande — bucket `payment-proofs` privé). Tap → plein écran.
class _PaymentProofPreview extends ConsumerWidget {
  const _PaymentProofPreview({required this.proofPath});

  final String proofPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final urlFuture =
        ref.watch(adminPaymentsRepositoryProvider).signedProofUrl(proofPath);
    return FutureBuilder<String?>(
      future: urlFuture,
      builder: (context, snap) {
        final url = snap.data;
        if (url == null) {
          return const SizedBox(
            height: 60,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return GestureDetector(
          onTap: () => ArenaImageViewer.show(
            context,
            imageUrl: url,
            caption: "Capture d'inscription",
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "📎 Capture d'inscription (appuyez pour agrandir)",
                style: ArenaText.bodyMuted,
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(ArenaRadius.lg),
                child: Image.network(
                  url,
                  height: 120,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 120,
                    color: ArenaColors.void_,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.broken_image,
                      color: ArenaColors.silver,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
