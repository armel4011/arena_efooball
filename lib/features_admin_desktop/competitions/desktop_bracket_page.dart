import 'dart:math' as math;

import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_bracket_repository.dart';
import 'package:arena/data/repositories/admin/admin_matches_repository.dart';
import 'package:arena/data/repositories/competition_repository.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_admin_desktop/competitions/desktop_competition_visuals.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_shared/admin/bracket_orchestration.dart';
import 'package:arena/features_shared/admin/match_verdict.dart';
import 'package:arena/features_shared/admin_result_gate.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
// ArenaBracketTree est un widget Flutter pur (importe flutter/material)
// mais se compose dans un arbre Fluent sans problème : on l'enrobe ici.
import 'package:arena/features_shared/widgets/arena_bracket_tree.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'desktop_bracket_page_widgets.dart';

/// Gestion desktop du bracket d'une compétition.
///
/// Sans matchs → bouton « Générer le bracket » (single-elim / round-robin
/// / poules+KO). Avec matchs : single-elim → [ArenaBracketTree] (pur
/// Flutter, compatible Fluent) ; autres formats → liste groupée par
/// round. Tap sur un match → dialog Fluent (valider score / annuler).
///
/// Réutilise [competitionByIdProvider], [competitionMatchesProvider],
/// [adminBracketRepositoryProvider], [adminMatchesRepositoryProvider].
class DesktopBracketPage extends ConsumerWidget {
  const DesktopBracketPage({required this.competitionId, super.key});

  final String competitionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compAsync = ref.watch(competitionByIdProvider(competitionId));
    final matchesAsync = ref.watch(competitionMatchesProvider(competitionId));

    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: const DesktopPageTitle(
        'GESTION DU BRACKET',
        padding: kDesktopPageInsets,
      ),
      content: compAsync.when(
        loading: () => const Center(child: ProgressRing()),
        error: (e, _) => _errorBar('$e'),
        data: (comp) {
          if (comp == null) {
            return const Center(child: Text('Compétition introuvable.'));
          }
          return matchesAsync.when(
            loading: () => const Center(child: ProgressRing()),
            error: (e, _) => _errorBar('$e'),
            data: (matches) => matches.isEmpty
                ? _EmptyBracketState(competition: comp)
                : _BracketView(competition: comp, matches: matches),
          );
        },
      ),
    );
  }

  Widget _errorBar(String message) => Padding(
        padding: const EdgeInsets.all(ArenaDesktop.pagePadding),
        child: InfoBar(
          title: const Text('Erreur'),
          content: Text(message),
          severity: InfoBarSeverity.error,
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────
// État vide — génération
// ─────────────────────────────────────────────────────────────────────

class _EmptyBracketState extends ConsumerStatefulWidget {
  const _EmptyBracketState({required this.competition});

  final Competition competition;

  @override
  ConsumerState<_EmptyBracketState> createState() => _EmptyBracketStateState();
}

class _EmptyBracketStateState extends ConsumerState<_EmptyBracketState> {
  bool _generating = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final comp = widget.competition;
    return Padding(
      padding: const EdgeInsets.all(ArenaDesktop.pagePadding),
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ArenaOrb(asset: ArenaVisuals.trophy, size: 180),
                ArenaChromeText(
                  'Aucun bracket pour cette compétition.',
                  style: ArenaText.bigNumber,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Format : ${competitionFormatLabel(comp.format)} · '
                  'Inscrits ${comp.currentPlayers}/${comp.maxPlayers}',
                  style: ArenaText.bodyMuted.copyWith(fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (_error != null) ...[
                  InfoBar(
                    title: const Text('Échec'),
                    content: Text(_error!),
                    severity: InfoBarSeverity.error,
                    onClose: () => setState(() => _error = null),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_generating)
                  const ProgressRing()
                else
                  DesktopCta(
                    label: 'Générer le bracket',
                    icon: FluentIcons.org,
                    large: true,
                    onPressed: _confirmGenerate,
                  ),
                const SizedBox(height: 16),
                const InfoBar(
                  title: Text('Action irréversible'),
                  content: Text(
                    'Les matchs seront créés et chaque joueur inscrit reçoit '
                    'son premier adversaire.',
                  ),
                  severity: InfoBarSeverity.warning,
                  isLong: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmGenerate() async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final comp = widget.competition;
    final repo = ref.read(adminBracketRepositoryProvider);

    List<String> players;
    try {
      players = await repo.listConfirmedRegistrations(comp.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = arenaErrorMessage(e));
      return;
    }
    if (!mounted) return;
    if (players.length < 2) {
      setState(
        () => _error = '${players.length} joueur(s) inscrit(s) — minimum 2.',
      );
      return;
    }

    GroupsConfig? groupsConfig = GroupsConfig.empty;
    if (comp.format == TournamentFormat.groupsThenKnockout) {
      groupsConfig = await _askGroupsConfig();
      if (!mounted || groupsConfig == null) return;
    }

    final ok = await _confirmDialog(players.length);
    if (ok != true || !mounted) return;
    setState(() {
      _generating = true;
      _error = null;
    });

    try {
      await generateBracketFor(
        repo: repo,
        competition: comp,
        playerIds: players,
        groups: groupsConfig,
      );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'bracket_generated',
        targetType: 'competition',
        targetId: comp.id,
        afterState: {
          'format': comp.format.value,
          'players': players.length,
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = arenaErrorMessage(e));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<bool?> _confirmDialog(int playerCount) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
        title: const Text('Générer le bracket ?'),
        content: Text(
          'Crée le bracket avec $playerCount joueurs. Action irréversible.',
        ),
        actions: [
          DesktopGhostButton(
            label: 'Annuler',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          DesktopCta(
            label: 'Générer',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
  }

  Future<GroupsConfig?> _askGroupsConfig() async {
    final groupsCtrl = TextEditingController(text: '4');
    final qualCtrl = TextEditingController(text: '2');
    final out = await showDialog<GroupsConfig>(
      context: context,
      builder: (ctx) => ContentDialog(
        title: const Text('Configuration des poules'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InfoLabel(
              label: 'Nombre de poules',
              child: TextBox(
                padding: kDesktopFieldPadding,
                decoration: kDesktopFieldDecoration,
                foregroundDecoration: kDesktopFieldBorder,
                controller: groupsCtrl,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ),
            const SizedBox(height: 12),
            InfoLabel(
              label: 'Qualifiés par poule',
              child: TextBox(
                padding: kDesktopFieldPadding,
                decoration: kDesktopFieldDecoration,
                foregroundDecoration: kDesktopFieldBorder,
                controller: qualCtrl,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ),
          ],
        ),
        actions: [
          DesktopGhostButton(
            label: 'Annuler',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          DesktopCta(
            label: 'OK',
            onPressed: () {
              final g = int.tryParse(groupsCtrl.text) ?? 0;
              final q = int.tryParse(qualCtrl.text) ?? 0;
              if (g < 2 || q < 1) return;
              Navigator.of(ctx).pop(GroupsConfig(g, q));
            },
          ),
        ],
      ),
    );
    groupsCtrl.dispose();
    qualCtrl.dispose();
    return out;
  }
}

// ─────────────────────────────────────────────────────────────────────
// Vue du bracket
// ─────────────────────────────────────────────────────────────────────

class _BracketView extends ConsumerWidget {
  const _BracketView({required this.competition, required this.matches});

  final Competition competition;
  final List<ArenaMatch> matches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showTree = competition.format == TournamentFormat.singleElimination;

    final players = <String>{
      for (final m in matches) ...[
        if (m.player1Id != null) m.player1Id!,
        if (m.player2Id != null) m.player2Id!,
      ],
    };
    final joinedIds = (players.toList()..sort()).join(',');
    final usernames = ref.watch(profilesByIdsProvider(joinedIds)).maybeWhen(
          data: (m) => {
            for (final e in m.entries)
              if (e.value.username.isNotEmpty) e.key: e.value.username,
          },
          orElse: () => const <String, String>{},
        );

    return ListView(
      padding: kDesktopPageInsets.copyWith(top: 0),
      children: [
        Wrap(
          spacing: ArenaSpacing.lg,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ArenaChromeText(
              competition.name,
              style: ArenaText.bigNumber,
              color: ArenaColors.tierGoldWarm,
            ),
            Text(
              '${matches.length} match${matches.length > 1 ? 's' : ''}',
              style: ArenaText.bodyMuted.copyWith(fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (showTree)
          SizedBox(
            // Desktop : au moins 560 px (l'écran est large, autant en profiter),
            // mais on suit le calcul partagé si le bracket demande davantage.
            height: math.max(
              560,
              ArenaBracketTree.viewportHeightFor(matches.length),
            ),
            child: DesktopUltraCard(
              padding: const EdgeInsets.all(12),
              child: ArenaBracketTree(
                matches: matches,
                usernamesByPlayerId: usernames,
                onTapMatch: (m) =>
                    _showMatchActions(context, ref, m, usernames),
              ),
            ),
          )
        else
          _RoundsList(
            matches: matches,
            usernames: usernames,
            onTapMatch: (m) => _showMatchActions(context, ref, m, usernames),
          ),
        const SizedBox(height: 16),
        const ArenaNotice(
          color: ArenaColors.signalBlue,
          icon: FluentIcons.info,
          title: 'Audit',
          message: 'Toutes les actions sont enregistrées (admin_audit_log).',
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _showMatchActions(
    BuildContext context,
    WidgetRef ref,
    ArenaMatch match,
    Map<String, String> usernames,
  ) async {
    if (match.status == MatchStatus.completed) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => ContentDialog(
          title: Text('Match M-${match.id.substring(0, 6)}'),
          content: const Text('Match validé — actions clôturées.'),
          actions: [
            DesktopCta(
              label: 'Fermer',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      );
      return;
    }
    // Verrou serveur (audit 2026-07-07) : re-arbitrer un match à cagnotte déjà
    // décidé (vainqueur posé / terminal) est réservé au super-admin. On bloque
    // pour un admin simple avant d'ouvrir le dialog (parité app mobile).
    final isSuperAdmin =
        ref.read(currentProfileProvider).valueOrNull?.isSuperAdmin ?? false;
    if (matchResultLockedForAdmin(
      isSuperAdmin: isSuperAdmin,
      competition: competition,
      match: match,
    )) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => ContentDialog(
          title: const Text('Réservé au super-admin'),
          content: const Text(superAdminOnlyHint),
          actions: [
            DesktopCta(
              label: 'Fermer',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      );
      return;
    }
    await _MatchVerdictDialog.show(context, ref, match, usernames);
  }
}
