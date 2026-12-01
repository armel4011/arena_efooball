part of 'desktop_payments_validation_page.dart';

class _PendingList extends ConsumerWidget {
  const _PendingList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPendingPaymentsProvider);
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: InfoBar(
          title: const Text('Erreur de chargement'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const DeskEmpty(
            message: 'Aucun paiement à valider pour le moment.',
          );
        }
        return DeskGridList(
          itemCount: list.length,
          itemBuilder: (_, i) => _PendingCard(row: list[i]),
        );
      },
    );
  }
}

class _PendingCard extends ConsumerWidget {
  const _PendingCard({required this.row});

  final AdminPaymentRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payment = row.payment;
    final age = DateTime.now().difference(payment.createdAt);
    final urgent = age.inHours >= 1;
    final accent = urgent ? ArenaColors.statusWarn : ArenaColors.signalBlue;

    final facts = DeskFacts([
      ('Méthode', paymentMethodLabel(payment.payerMethod)),
      ('Numéro payeur', payment.payerPhone ?? '—'),
      (
        'Reçu le',
        DateFormat('dd/MM HH:mm').format(payment.createdAt.toLocal()),
      ),
      ('Référence', 'ARENA-${_shortId(payment.id)}'),
    ]);

    return DeskCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DesktopAvatar(name: row.username, color: accent, size: 52),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DeskName(row.username, size: 30),
                    Text(row.competitionName, style: deskMuted),
                  ],
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              DeskBadge(_ageLabel(age), color: accent),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text('Montant', style: deskMuted),
          DeskAmount(
            '${adminMoney(payment.amountLocal)} ${payment.currency}',
            size: 64,
          ),
          const SizedBox(height: ArenaSpacing.md),
          facts,
          if (payment.hasProof) ...[
            const SizedBox(height: ArenaSpacing.md),
            _DesktopProofPreview(proofPath: payment.proofPath!),
          ],
          const Spacer(),
          const SizedBox(height: ArenaSpacing.xl),
          Row(
            children: [
              Expanded(
                child: DeskButton(
                  label: 'Refuser',
                  solid: false,
                  large: true,
                  expand: true,
                  onPressed: () => _reject(context, ref),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DeskButton(
                  label: 'Valider',
                  icon: FluentIcons.check_mark,
                  color: ArenaColors.statusOk,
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        title: const Text('Valider le paiement ?'),
        content: Text(
          'Vérifiez sur votre compte ${paymentMethodLabel(row.payment.payerMethod)} '
          'avoir bien reçu ${adminMoney(row.payment.amountLocal)} '
          '${row.payment.currency} depuis le numéro '
          '${row.payment.payerPhone ?? "—"}.',
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Valider un paiement P2P · '
          '${adminMoney(row.payment.amountLocal)} ${row.payment.currency}',
    );
    if (!totpOk || !context.mounted) return;
    try {
      final applied = await ref.read(adminPaymentsRepositoryProvider).validate(
            paymentId: row.payment.id,
            adminId: adminId,
          );
      if (!applied) {
        ref.invalidate(adminPendingPaymentsProvider);
        if (!context.mounted) return;
        await _showResult(
          context,
          "Ce paiement n'est plus en attente (déjà traité). "
          'Liste actualisée.',
          isError: true,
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
      ref.invalidate(adminPendingPaymentsProvider);
      if (!context.mounted) return;
      await _showResult(
        context,
        'Paiement validé · ${row.username} inscrit.',
        isError: false,
      );
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final reason = await _askReason(context);
    if (reason == null || !context.mounted) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Refuser un paiement P2P',
    );
    if (!totpOk || !context.mounted) return;
    try {
      final applied = await ref.read(adminPaymentsRepositoryProvider).reject(
            paymentId: row.payment.id,
            adminId: adminId,
            reason: reason,
          );
      if (!applied) {
        ref.invalidate(adminPendingPaymentsProvider);
        if (!context.mounted) return;
        await _showResult(
          context,
          "Ce paiement n'est plus en attente (déjà traité). "
          'Liste actualisée.',
          isError: true,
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
      ref.invalidate(adminPendingPaymentsProvider);
      if (!context.mounted) return;
      await _showResult(
        context,
        'Paiement refusé · ${row.username} notifié.',
        isError: false,
      );
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<String?> _askReason(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        title: const Text('Refuser le paiement ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Justification (affichée au joueur) :',
              style: deskMuted,
            ),
            const SizedBox(height: 8),
            TextBox(
              padding: kDesktopFieldPadding,
              decoration: kDesktopFieldDecoration,
              foregroundDecoration: kDesktopFieldBorder,
              controller: controller,
              maxLines: 3,
              autofocus: true,
              placeholder: 'Ex. montant incorrect, transaction introuvable…',
            ),
          ],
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
            child: const Text('Refuser'),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    return result;
  }



  static String _ageLabel(Duration d) {
    if (d.inMinutes < 1) return "à l'instant";
    if (d.inHours < 1) return 'il y a ${d.inMinutes} min';
    if (d.inDays < 1) return 'il y a ${d.inHours}h';
    return 'il y a ${d.inDays}j';
  }
}

class _RefundList extends ConsumerWidget {
  const _RefundList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminRefundPendingProvider);
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: InfoBar(
          title: const Text('Erreur de chargement'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const DeskEmpty(
            message: 'Aucun remboursement à effectuer.',
          );
        }
        return DeskGridList(
          itemCount: list.length,
          itemBuilder: (_, i) => _RefundCard(row: list[i]),
        );
      },
    );
  }
}

class _RefundCard extends ConsumerWidget {
  const _RefundCard({required this.row});

  final AdminPaymentRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payment = row.payment;
    return DeskCard(
      accent: ArenaColors.statusWarn,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DesktopAvatar(
                name: row.username,
                color: ArenaColors.statusWarn,
                size: 52,
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DeskName(row.username, size: 30),
                    Text(
                      '${row.competitionName} · compétition annulée',
                      style: deskMuted,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text('À rembourser', style: deskMuted),
          DeskAmount(
            '${adminMoney(payment.amountLocal)} ${payment.currency}',
            color: ArenaColors.statusWarn,
            size: 64,
          ),
          const SizedBox(height: ArenaSpacing.md),
          DeskFacts([
            ('Méthode', paymentMethodLabel(payment.payerMethod)),
            ('Numéro payeur', payment.payerPhone ?? '—'),
          ]),
          const Spacer(),
          const SizedBox(height: ArenaSpacing.xl),
          DeskButton(
            label: 'Marquer remboursé',
            color: ArenaColors.statusWarn,
            large: true,
            expand: true,
            onPressed: () => _refund(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _refund(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        title: const Text('Marquer remboursé ?'),
        content: Text(
          'Confirme avoir reversé ${adminMoney(row.payment.amountLocal)} '
          '${row.payment.currency} à ${row.username} sur le '
          '${paymentMethodLabel(row.payment.payerMethod)} '
          '${row.payment.payerPhone ?? "—"} (compétition annulée).',
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Marquer remboursé'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Marquer un remboursement · '
          '${adminMoney(row.payment.amountLocal)} ${row.payment.currency}',
    );
    if (!totpOk || !context.mounted) return;
    try {
      await ref
          .read(adminPaymentsRepositoryProvider)
          .markRefunded(row.payment.id);
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'payment_refunded',
        targetType: 'payment',
        targetId: row.payment.id,
        afterState: {
          'amount_local': row.payment.amountLocal,
          'currency': row.payment.currency,
        },
      );
      ref.invalidate(adminRefundPendingProvider);
      if (!context.mounted) return;
      await _showResult(
        context,
        'Remboursement marqué · ${row.username} notifié.',
        isError: false,
      );
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }
}

class _HistoryList extends ConsumerWidget {
  const _HistoryList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPaymentsHistoryProvider);
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: InfoBar(
          title: const Text('Erreur de chargement'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const DeskEmpty(
            message: "Pas encore d'historique.",
          );
        }
        return ListView.separated(
          padding: kDeskListPadding,
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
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
    final payment = row.payment;
    final (label, color) = switch (payment.status) {
      'succeeded' => ('VALIDÉ', ArenaColors.statusOk),
      'rejected' => ('REFUSÉ', ArenaColors.neonRed),
      _ => ('—', ArenaColors.silver),
    };
    return DeskCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          DesktopAvatar(name: row.username, color: color, size: 44),
          const SizedBox(width: ArenaSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.username,
                  style: ArenaText.h3.copyWith(fontSize: 15),
                ),
                Text(
                  '${row.competitionName} · '
                  '${paymentMethodLabel(payment.payerMethod)}',
                  style: deskMuted,
                ),
                if (payment.rejectionReason != null)
                  Text(
                    'Refus : ${payment.rejectionReason}',
                    style: deskMuted.copyWith(color: deskLight(color)),
                  ),
                Text(
                  DateFormat('dd/MM/yyyy HH:mm').format(
                    (payment.validatedAt ?? payment.createdAt).toLocal(),
                  ),
                  style: ArenaText.monoSmall.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: ArenaSpacing.md),
          DeskName(
            '${adminMoney(payment.amountLocal)} ${payment.currency}',
            size: 30,
          ),
          const SizedBox(width: ArenaSpacing.lg),
          DeskBadge(label, color: color),
        ],
      ),
    );
  }
}

// _methodLabel → paymentMethodLabel (features_shared/admin/payment_labels.dart)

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
    id.length <= 8 ? id.toUpperCase() : id.substring(0, 8).toUpperCase();

/// Vignette de la capture d'inscription (bucket privé `payment-proofs`, URL
/// signée à la demande). Tap → aperçu plein cadre dans un ContentDialog.
class _DesktopProofPreview extends ConsumerWidget {
  const _DesktopProofPreview({required this.proofPath});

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
          return const SizedBox(height: 40, child: Center(child: ProgressRing()));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Capture d'inscription (cliquer pour agrandir)",
              style: deskMuted,
            ),
            const SizedBox(height: ArenaSpacing.sm),
            GestureDetector(
              onTap: () => _showFull(context, url),
              child: ClipRRect(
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
                    child: const Icon(FluentIcons.photo_error, size: 24),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showFull(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        constraints: const BoxConstraints(maxWidth: 720),
        title: const Text("Capture d'inscription"),
        content: Image.network(url, fit: BoxFit.contain),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }
}
