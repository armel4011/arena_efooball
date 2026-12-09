part of 'admin_bracket_management_page.dart';

/// Bottom-sheet d'actions admin pour un match (déclenchée par tap sur
/// une card de l'arbre). Affiche le statut, les deux joueurs/scores, et
/// 2 CTA (Valider score / Annuler) tant que le match n'est pas
/// `completed`. La logique business est portée par `_AdminMatchActions`
/// (Consumer) qui réutilise repo / audit log providers existants.
class _AdminMatchActionsSheet extends StatelessWidget {
  const _AdminMatchActionsSheet({required this.match});

  final ArenaMatch match;

  static Future<void> show(BuildContext context, ArenaMatch match) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (_) => _AdminMatchActionsSheet(match: match),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCompleted = match.status == MatchStatus.completed;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ArenaBadge(
                  label: _statusLabel(match.status),
                  variant: _statusBadgeVariant(match.status),
                ),
                const Spacer(),
                Text(
                  'M-${match.id.substring(0, 6)}',
                  style: ArenaText.monoSmall,
                ),
              ],
            ),
            const SizedBox(height: ArenaSpacing.md),
            _PlayerRow(
              playerId: match.player1Id,
              score: match.score1,
              color: ArenaAvatarColor.blue,
            ),
            const SizedBox(height: ArenaSpacing.sm),
            _PlayerRow(
              playerId: match.player2Id,
              score: match.score2,
              color: ArenaAvatarColor.green,
            ),
            if (!isCompleted) ...[
              const SizedBox(height: ArenaSpacing.lg),
              _AdminMatchActions(match: match),
            ] else ...[
              const SizedBox(height: ArenaSpacing.md),
              Text(
                'Match validé — actions clôturées.',
                style: ArenaTypography.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Boutons d'action admin (Valider score / Annuler) pour le match
/// courant. Extrait en `ConsumerWidget` pour accéder aux repositories
/// sans porter le ref dans tous les ancêtres.
class _AdminMatchActions extends ConsumerWidget {
  const _AdminMatchActions({required this.match});

  final ArenaMatch match;

  /// Le HOME player détient la session de broadcast. Fallback player1 si le
  /// champ dédié n'est pas renseigné (matchs anciens / cascade bracket).
  String? get _homePlayerId => match.homePlayerId ?? match.player1Id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeId = _homePlayerId;
    final isStreamed = match.isStreamed;
    // Verrou serveur (audit 2026-07-07) : re-arbitrer un match à cagnotte déjà
    // décidé est réservé au super-admin. On désactive le CTA pour un admin
    // simple (la 1re saisie d'un match non décidé reste permise).
    final isSuperAdmin =
        ref.watch(currentProfileProvider).valueOrNull?.isSuperAdmin ?? false;
    final competition =
        ref.watch(competitionByIdProvider(match.competitionId)).valueOrNull;
    final verdictLocked = competition != null &&
        matchResultLockedForAdmin(
          isSuperAdmin: isSuperAdmin,
          competition: competition,
          match: match,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (verdictLocked) ...[
          Row(
            children: [
              const Icon(Icons.lock_outline,
                  size: 16, color: ArenaColors.silver),
              const SizedBox(width: ArenaSpacing.xs),
              Expanded(
                child: Text(superAdminOnlyHint, style: ArenaText.small),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
        ],
        Row(
          children: [
            Expanded(
              child: ArenaButton(
                label: '✅ VALIDER SCORE',
                variant: ArenaButtonVariant.success,
                fullWidth: true,
                onPressed:
                    verdictLocked ? null : () => _openVerdictDialog(context, ref),
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              child: ArenaButton(
                label: '🚫 ANNULER',
                fullWidth: true,
                variant: ArenaButtonVariant.danger,
                onPressed: () async {
                  final done = await _cancel(context, ref);
                  if (done && context.mounted) Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
        // Toggle diffusion live : seulement si un joueur HOME est connu
        // (sinon aucune session streams à publier).
        if (homeId != null) ...[
          const SizedBox(height: ArenaSpacing.sm),
          ArenaButton(
            label: isStreamed
                ? '⏹ COUPER LA DIFFUSION'
                : '📡 ACTIVER LA DIFFUSION LIVE',
            fullWidth: true,
            variant: isStreamed
                ? ArenaButtonVariant.danger
                : ArenaButtonVariant.secondary,
            onPressed: () async {
              await _toggleStreaming(context, ref, homeId, enable: !isStreamed);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
        // Édition de l'horaire du match (scheduled_at). Pilote le verrou
        // d'accès « T-5 min » côté app user + les rappels T-60/30/10/5.
        const SizedBox(height: ArenaSpacing.sm),
        ArenaButton(
          label: match.scheduledAt == null
              ? "🕒 DÉFINIR L'HORAIRE"
              : "🕒 MODIFIER L'HORAIRE",
          fullWidth: true,
          variant: ArenaButtonVariant.secondary,
          onPressed: () => _reschedule(context, ref),
        ),
        // Décalage de TOUT le round : ses matchs partagent le même créneau,
        // c'est l'unité de planification. Contrairement au bouton ci-dessus,
        // celui-ci NOTIFIE les inscrits.
        if (match.round != null) ...[
          const SizedBox(height: ArenaSpacing.sm),
          ArenaButton(
            label: '🗓 DÉCALER TOUT LE ROUND ${match.round}',
            fullWidth: true,
            variant: ArenaButtonVariant.secondary,
            onPressed: () => _rescheduleRound(context, ref),
          ),
        ],
      ],
    );
  }

  /// Décale tous les matchs NON DÉMARRÉS du round à un nouveau créneau et
  /// notifie les inscrits confirmés (RPC `reschedule_round`). Marche même si la
  /// compétition a déjà commencé.
  Future<void> _rescheduleRound(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    final round = match.round;
    if (adminId == null || round == null) return;
    final initial = match.scheduledAt?.toLocal() ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(DateTime.now()) ? DateTime.now() : initial,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !context.mounted) return;
    final scheduledAt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);

    try {
      final notified =
          await ref.read(adminMatchesRepositoryProvider).rescheduleRound(
                competitionId: match.competitionId,
                round: round,
                scheduledAt: scheduledAt,
              );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'round_rescheduled',
        targetType: 'competition',
        targetId: match.competitionId,
        afterState: {
          'round': round,
          'scheduled_at': scheduledAt.toUtc().toIso8601String(),
          'notified': notified,
        },
      );
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Round $round replanifié — $notified joueur(s) notifié(s).',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(arenaErrorMessage(e))),
      );
    }
  }

  Future<void> _reschedule(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final initial = match.scheduledAt?.toLocal() ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !context.mounted) return;
    final scheduledAt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    try {
      await ref.read(adminMatchesRepositoryProvider).reschedule(
            matchId: match.id,
            scheduledAt: scheduledAt,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'match_rescheduled',
        targetType: 'match',
        targetId: match.id,
        afterState: {
          'scheduled_at': scheduledAt.toUtc().toIso8601String(),
          'from': 'bracket_sheet',
        },
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Horaire du match mis à jour.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<void> _toggleStreaming(
    BuildContext context,
    WidgetRef ref,
    String homePlayerId, {
    required bool enable,
  }) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    try {
      await ref.read(adminMatchesRepositoryProvider).setManualStreaming(
            matchId: match.id,
            homePlayerId: homePlayerId,
            enabled: enable,
            adminId: adminId,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: enable ? 'stream_enabled' : 'stream_disabled',
        targetType: 'match',
        targetId: match.id,
        afterState: {'home_player_id': homePlayerId, 'from': 'bracket_sheet'},
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enable ? 'Diffusion live activée.' : 'Diffusion coupée.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<void> _openVerdictDialog(BuildContext context, WidgetRef ref) async {
    // Garde serveur (audit 2026-07-07) : re-arbitrer un match à cagnotte déjà
    // décidé est réservé au super-admin — on bloque avant d'ouvrir le dialog.
    final isSuperAdmin =
        ref.read(currentProfileProvider).valueOrNull?.isSuperAdmin ?? false;
    final competition =
        ref.read(competitionByIdProvider(match.competitionId)).valueOrNull;
    if (competition != null &&
        matchResultLockedForAdmin(
          isSuperAdmin: isSuperAdmin,
          competition: competition,
          match: match,
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(superAdminOnlyHint)),
      );
      return;
    }
    final p1Ctrl = TextEditingController(text: '${match.score1 ?? 0}');
    final p2Ctrl = TextEditingController(text: '${match.score2 ?? 0}');
    final result = await showDialog<(int, int)?>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Valider le score'),
        content: Row(
          children: [
            Expanded(
              child: ArenaTextField(
                controller: p1Ctrl,
                hint: 'J1',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: ArenaSpacing.sm),
              child: Text('-'),
            ),
            Expanded(
              child: ArenaTextField(
                controller: p2Ctrl,
                hint: 'J2',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('ANNULER'),
          ),
          TextButton(
            onPressed: () {
              final s1 = int.tryParse(p1Ctrl.text);
              final s2 = int.tryParse(p2Ctrl.text);
              if (s1 == null || s2 == null) return;
              Navigator.of(c).pop((s1, s2));
            },
            child: const Text('VALIDER'),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      p1Ctrl.dispose();
      p2Ctrl.dispose();
    });
    if (result == null) return;
    final (s1, s2) = result;
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final proposed = s1 > s2
        ? match.player1Id
        : s2 > s1
            ? match.player2Id
            : null;
    try {
      // Égalité en élimination directe : l'admin choisit le qualifié.
      final winnerId = await setVerdictWithKnockoutTieChoice(
        repo: ref.read(adminMatchesRepositoryProvider),
        matchId: match.id,
        scoreP1: s1,
        scoreP2: s2,
        winnerId: proposed,
        pickWinner: () => pickKnockoutTieWinner(context, match),
      );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'match_verdict',
        targetType: 'match',
        targetId: match.id,
        afterState: {
          'score1': s1,
          'score2': s2,
          'winner_id': winnerId,
        },
      );
      if (context.mounted) Navigator.of(context).pop();
    } on VerdictCancelled {
      return;
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  /// `false` si l'admin renonce à la confirmation.
  Future<bool> _cancel(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return false;
    // Lus AVANT le dialogue : une mise à jour temps réel peut retirer ce
    // widget pendant que l'admin confirme.
    final matches = ref.read(adminMatchesRepositoryProvider);
    final audit = ref.read(adminAuditLogRepositoryProvider);
    if (!await _confirmCancelMatch(context)) return false;
    try {
      await matches.cancel(match.id);
      await audit.record(
            adminId: adminId,
            action: 'match_cancelled',
            targetType: 'match',
            targetId: match.id,
          );
    } catch (e) {
      if (!context.mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
    return true;
  }
}

class _MatchRow extends ConsumerWidget {
  const _MatchRow({required this.match});
  final ArenaMatch match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLive = match.status == MatchStatus.inProgress;
    final isCompleted = match.status == MatchStatus.completed;
    final isDisputed = match.status == MatchStatus.disputed;

    return ArenaSurface(
      accent: isLive
          ? ArenaColors.neonRed
          : isDisputed
              ? ArenaColors.statusWarn
              : isCompleted
                  ? ArenaColors.statusOk
                  : null,
      glow: isLive,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ArenaBadge(
                label: _statusLabel(match.status),
                variant: _statusBadgeVariant(match.status),
              ),
              const Spacer(),
              Text(
                _refLabel(match),
                style: ArenaText.monoSmall,
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          _PlayerRow(
            playerId: match.player1Id,
            score: match.score1,
            color: ArenaAvatarColor.blue,
          ),
          const SizedBox(height: ArenaSpacing.sm),
          _PlayerRow(
            playerId: match.player2Id,
            score: match.score2,
            color: ArenaAvatarColor.green,
          ),
          if (!isCompleted) ...[
            const SizedBox(height: ArenaSpacing.sm),
            const SizedBox(height: ArenaSpacing.xs),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ArenaButton(
                    label: '✅ VALIDER SCORE',
                    variant: ArenaButtonVariant.success,
                    fullWidth: true,
                    onPressed: () => _openVerdictDialog(context, ref),
                  ),
                ),
                const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  flex: 2,
                  child: ArenaButton(
                    label: '🚫 ANNULER',
                    variant: ArenaButtonVariant.danger,
                    fullWidth: true,
                    onPressed: () => _cancel(context, ref),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openVerdictDialog(BuildContext context, WidgetRef ref) async {
    // Garde serveur (audit 2026-07-07) : re-arbitrer un match à cagnotte déjà
    // décidé est réservé au super-admin — on bloque avant d'ouvrir le dialog.
    final isSuperAdmin =
        ref.read(currentProfileProvider).valueOrNull?.isSuperAdmin ?? false;
    final competition =
        ref.read(competitionByIdProvider(match.competitionId)).valueOrNull;
    if (competition != null &&
        matchResultLockedForAdmin(
          isSuperAdmin: isSuperAdmin,
          competition: competition,
          match: match,
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(superAdminOnlyHint)),
      );
      return;
    }
    final p1Ctrl = TextEditingController(text: '${match.score1 ?? 0}');
    final p2Ctrl = TextEditingController(text: '${match.score2 ?? 0}');
    final result = await showDialog<(int, int)?>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Valider le score'),
        content: Row(
          children: [
            Expanded(
              child: ArenaTextField(
                controller: p1Ctrl,
                hint: 'J1',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: ArenaSpacing.sm),
              child: Text('-'),
            ),
            Expanded(
              child: ArenaTextField(
                controller: p2Ctrl,
                hint: 'J2',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('ANNULER'),
          ),
          TextButton(
            onPressed: () {
              final s1 = int.tryParse(p1Ctrl.text);
              final s2 = int.tryParse(p2Ctrl.text);
              if (s1 == null || s2 == null) return;
              Navigator.of(c).pop((s1, s2));
            },
            child: const Text('VALIDER'),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      p1Ctrl.dispose();
      p2Ctrl.dispose();
    });
    if (result == null) return;
    final (s1, s2) = result;
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final proposed = s1 > s2
        ? match.player1Id
        : s2 > s1
            ? match.player2Id
            : null;
    try {
      // Égalité en élimination directe : l'admin choisit le qualifié.
      final winnerId = await setVerdictWithKnockoutTieChoice(
        repo: ref.read(adminMatchesRepositoryProvider),
        matchId: match.id,
        scoreP1: s1,
        scoreP2: s2,
        winnerId: proposed,
        pickWinner: () => pickKnockoutTieWinner(context, match),
      );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'match_verdict',
        targetType: 'match',
        targetId: match.id,
        afterState: {
          'score1': s1,
          'score2': s2,
          'winner_id': winnerId,
        },
      );
    } on VerdictCancelled {
      return;
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    // Lus AVANT le dialogue : une mise à jour temps réel peut retirer ce
    // widget pendant que l'admin confirme.
    final matches = ref.read(adminMatchesRepositoryProvider);
    final audit = ref.read(adminAuditLogRepositoryProvider);
    if (!await _confirmCancelMatch(context)) return;
    try {
      await matches.cancel(match.id);
      await audit.record(
            adminId: adminId,
            action: 'match_cancelled',
            targetType: 'match',
            targetId: match.id,
          );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  static String _refLabel(ArenaMatch m) {
    final id = 'M-${m.id.substring(0, 6)}';
    final time = m.startedAt;
    if (time == null) return id;
    final elapsed = DateTime.now().difference(time).inMinutes;
    return "$id · $elapsed'";
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.playerId,
    required this.score,
    required this.color,
  });
  final String? playerId;
  final int? score;
  final ArenaAvatarColor color;

  @override
  Widget build(BuildContext context) {
    final label = playerId == null ? 'TBD' : playerId!.substring(0, 8);
    return Row(
      children: [
        ArenaAvatar(
          initials: label[0],
          color: color,
        ),
        const SizedBox(width: ArenaSpacing.md),
        Expanded(child: Text(label, style: ArenaText.h3)),
        Text(
          score?.toString() ?? '—',
          style: ArenaText.bigNumber.copyWith(fontSize: 32),
        ),
      ],
    );
  }
}

Future<bool> _confirmCancelMatch(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Annuler ce match ?'),
      content: const Text(
        'Le match sera marqué annulé pour les deux joueurs.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('RETOUR'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('ANNULER LE MATCH'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Égalité en élimination directe : l'admin désigne le joueur qualifié.
Future<String?> pickKnockoutTieWinner(BuildContext context, ArenaMatch match) {
  if (!context.mounted) return Future.value();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Égalité : qui se qualifie ?'),
      content: const Text(
        'En élimination directe, le match doit avoir un vainqueur. '
        'Choisis le joueur qui passe au tour suivant.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('ANNULER'),
        ),
        TextButton(
          onPressed: () => Navigator.of(c).pop(match.player1Id),
          child: const Text('JOUEUR 1'),
        ),
        TextButton(
          onPressed: () => Navigator.of(c).pop(match.player2Id),
          child: const Text('JOUEUR 2'),
        ),
      ],
    ),
  );
}
