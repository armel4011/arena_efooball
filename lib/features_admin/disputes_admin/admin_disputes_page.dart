import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/anticheat_plan.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/dispute.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/models/proof_status.dart';
import 'package:arena/data/repositories/admin/admin_disputes_repository.dart';
import 'package:arena/data/repositories/competition_repository.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_admin/auth_admin/widgets/totp_gate.dart';
import 'package:arena/features_admin/matches_admin/admin_status_pill.dart';
import 'package:arena/features_shared/admin/dispute_resolution.dart';
import 'package:arena/features_shared/admin_result_gate.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_image_viewer.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

part 'admin_disputes_proof_widgets.dart';
part 'admin_disputes_commitment_widgets.dart';

/// PHASE 11 · A14 — dispute resolution screen.
///
/// Reads the dispute + match via providers; the admin picks a verdict
/// for player 1, player 2, or cancels the match outright. Each path
/// stamps the verdict on `matches`, marks the dispute `resolved` with
/// the admin's written justification, and appends an audit log row.
///
/// Maps to screen A14 of `arena_v2.html`.
class AdminDisputesPage extends ConsumerStatefulWidget {
  const AdminDisputesPage({required this.matchId, super.key});

  final String matchId;

  @override
  ConsumerState<AdminDisputesPage> createState() => _AdminDisputesPageState();
}

class _AdminDisputesPageState extends ConsumerState<AdminDisputesPage> {
  final _justificationCtrl = TextEditingController();

  @override
  void dispose() {
    _justificationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dispute = ref.watch(adminDisputeByMatchProvider(widget.matchId));
    final match = ref.watch(matchByIdProvider(widget.matchId));
    // Scores DÉCLARÉS par chaque joueur (matches.score1/2 sont NULL en litige).
    final submissions =
        ref.watch(matchSubmittedScoresProvider(widget.matchId));

    return Scaffold(
      appBar: ArenaAppBar(
        title: 'LITIGE · M-${widget.matchId.substring(0, 6).toUpperCase()}',
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        image: ArenaVisuals.duel,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              Text(
                'SCORES SAISIS',
                style: ArenaText.h3,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: ArenaSpacing.lg),
              match.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Text('Erreur : $e', style: ArenaText.bodyMuted),
                data: (m) => m == null
                    ? Text('Match introuvable.', style: ArenaText.bodyMuted)
                    : _ScoresCard(
                        match: m,
                        submissions: submissions.valueOrNull ?? const {},
                      ),
              ),
              const SizedBox(height: ArenaSpacing.lg),
              dispute.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Text('Erreur : $e', style: ArenaText.bodyMuted),
                data: (d) => d == null
                    ? Text(
                        'Aucune dispute ouverte pour ce match.',
                        style: ArenaText.bodyMuted,
                      )
                    : _DisputeHeader(dispute: d),
              ),
              const SizedBox(height: ArenaSpacing.lg),
              const ArenaSectionTitle(
                'PREUVES',
                color: ArenaColors.statusOk,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              _ProofsSection(matchId: widget.matchId),
              const SizedBox(height: ArenaSpacing.lg),
              const ArenaSectionTitle('PLAN ANTI-TRICHE'),
              const SizedBox(height: ArenaSpacing.sm),
              _AnticheatPlanSection(matchId: widget.matchId),
              const SizedBox(height: ArenaSpacing.lg),
              const ArenaSectionTitle(
                'ENREGISTREMENTS AUTO',
                color: ArenaColors.statusOk,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              _RecordingsSection(matchId: widget.matchId),
              const SizedBox(height: ArenaSpacing.lg),
              const ArenaSectionTitle(
                'PREUVES ENGAGÉES',
                color: ArenaColors.statusWarn,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              _ProofCommitmentsSection(matchId: widget.matchId),
              const SizedBox(height: ArenaSpacing.lg),
              const ArenaSectionTitle(
                '⚖ TRANCHER',
                color: ArenaColors.neonRed,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              match.maybeWhen(
                data: (m) => m == null
                    ? const SizedBox.shrink()
                    : _VerdictButtons(
                        match: m,
                        dispute: dispute.valueOrNull,
                        justificationController: _justificationCtrl,
                      ),
                orElse: () => const SizedBox.shrink(),
              ),
              const SizedBox(height: ArenaSpacing.lg),
              Text('Justification (obligatoire)', style: ArenaText.h3),
              const SizedBox(height: ArenaSpacing.xs),
              ArenaTextField(
                controller: _justificationCtrl,
                hint: 'Explique ta décision pour audit…',
                minLines: 3,
                maxLines: 5,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DisputeHeader extends StatelessWidget {
  const _DisputeHeader({required this.dispute});
  final Dispute dispute;

  @override
  Widget build(BuildContext context) {
    final since = dispute.createdAt;
    final ageLabel = since == null
        ? ''
        : 'Ouverte depuis ${_humanDuration(DateTime.now().difference(since))}';

    return ArenaSurface(
      accent: ArenaColors.statusWarn,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: ArenaSpacing.xs,
            children: [
              AdminStatusPill(
                label: 'ESCALADE NIVEAU ${dispute.escalationLevel}',
                color: ArenaColors.statusWarn,
              ),
              Text(ageLabel, style: ArenaText.body),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            dispute.reason ?? 'Désaccord sur score',
            style: ArenaText.h1.copyWith(fontSize: 26),
          ),
          if (dispute.evidence['note'] is String) ...[
            const SizedBox(height: 2),
            Text(dispute.evidence['note'] as String, style: ArenaText.body),
          ],
        ],
      ),
    );
  }

  static String _humanDuration(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    final h = d.inHours;
    final m = d.inMinutes - h * 60;
    if (m == 0) return '${h}h';
    return '${h}h ${m}min';
  }
}

/// Rôle d'un joueur pour l'affichage des preuves : « Domicile » (player1/HOME),
/// « Extérieur » (player2/AWAY), sinon un fallback court sur l'id. Permet à
/// l'admin de savoir à QUI appartient chaque preuve / enregistrement.
String _disputePlayerRole(String? playerId, {String? homeId, String? awayId}) {
  if (playerId == null || playerId.isEmpty) return 'Joueur ?';
  if (homeId != null && homeId.isNotEmpty && playerId == homeId) {
    return 'Domicile (HOME)';
  }
  if (awayId != null && awayId.isNotEmpty && playerId == awayId) {
    return 'Extérieur (AWAY)';
  }
  final n = playerId.length < 6 ? playerId.length : 6;
  return 'Joueur ${playerId.substring(0, n).toUpperCase()}';
}

/// Variante compacte (« Domicile » / « Extérieur ») pour les légendes de
/// vignettes étroites.
String _disputePlayerRoleShort(
  String? playerId, {
  String? homeId,
  String? awayId,
}) {
  if (playerId != null && playerId.isNotEmpty) {
    if (playerId == homeId) return 'Domicile';
    if (playerId == awayId) return 'Extérieur';
  }
  return _disputePlayerRole(playerId, homeId: homeId, awayId: awayId);
}

class _ScoresCard extends StatelessWidget {
  const _ScoresCard({required this.match, this.submissions = const {}});
  final ArenaMatch match;

  /// Scoreline déclaré par chaque joueur (`player_id → SubmittedScore`).
  final Map<String, SubmittedScore> submissions;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _DeclaredScore(
            initial: _initialFor(match.player1Id),
            avatar: ArenaAvatarColor.blue,
            color: ArenaColors.signalBlue,
            label: 'Joueur 1 (HOME) · a déclaré',
            teamName: match.player1TeamName,
            score: _declaredFor(match.player1Id, fallback: match.score1),
          ),
        ),
        const SizedBox(width: ArenaSpacing.lg),
        Expanded(
          child: _DeclaredScore(
            initial: _initialFor(match.player2Id),
            avatar: ArenaAvatarColor.red,
            color: ArenaColors.neonRed,
            label: 'Joueur 2 (AWAY) · a déclaré',
            teamName: match.player2TeamName,
            score: _declaredFor(match.player2Id, fallback: match.score2),
          ),
        ),
      ],
    );
  }

  /// Scoreline complet « s1-s2 » déclaré par [playerId] (source de vérité en
  /// litige) ; repli sur le score final agréé [fallback] ; « — » si aucun.
  String _declaredFor(String? playerId, {int? fallback}) {
    final sub = playerId == null ? null : submissions[playerId];
    if (sub != null) return sub.label;
    if (fallback != null) return '$fallback';
    return '—';
  }

  static String _initialFor(String? id) =>
      (id == null || id.isEmpty) ? '?' : id[0].toUpperCase();
}

/// Score géant déclaré par un joueur.
class _DeclaredScore extends StatelessWidget {
  const _DeclaredScore({
    required this.initial,
    required this.avatar,
    required this.color,
    required this.label,
    required this.teamName,
    required this.score,
  });

  final String initial;
  final ArenaAvatarColor avatar;
  final Color color;
  final String label;
  final String? teamName;
  final String score;

  @override
  Widget build(BuildContext context) {
    final team = teamName?.trim();
    return Column(
      children: [
        ArenaAvatar(initials: initial, color: avatar),
        const SizedBox(height: ArenaSpacing.sm),
        ArenaChromeText(
          score,
          style: ArenaText.display.copyWith(fontSize: 76),
          color: color,
          textAlign: TextAlign.center,
          fit: true,
        ),
        const SizedBox(height: ArenaSpacing.xs),
        Text(label, style: ArenaText.h3, textAlign: TextAlign.center),
        const SizedBox(height: 2),
        Text(
          (team == null || team.isEmpty)
              ? '⚽ Équipe non renseignée'
              : '⚽ $team',
          style: ArenaText.body,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
