import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/match_room/score_submit_error.dart';
import 'package:arena/features_user/match_room/widgets/manual_upload_button.dart';
import 'package:arena/features_user/match_room/widgets/match_room_internals.dart';
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/features_user/match_room/widgets/score_edit_dialog.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Vues terminales du Match Room : score validé, litige, annulé, forfait.
/// Extraites de `match_room_page.dart` pour alléger le fichier hôte —
/// elles ne consomment que des APIs publiques (helpers shared dans
/// `match_room_internals.dart`).

/// Vue Score validé — affichée quand `MatchStatus == completed`.
class CompletedView extends StatelessWidget {
  const CompletedView({
    required this.match,
    required this.selfId,
    this.isDraughts = false,
    super.key,
  });

  final ArenaMatch match;
  final String? selfId;

  /// Jeu de dames : partie jouée in-app (historique serveur), donc pas de
  /// vidéo de preuve à envoyer → on masque le bouton d'upload manuel.
  final bool isDraughts;

  bool get _isPlayer =>
      selfId != null &&
      (selfId == match.player1Id || selfId == match.player2Id);

  /// `true` = joueur gagnant ; `false` = perdant ; `null` = nul OU observateur.
  bool? get _didWin {
    if (!_isPlayer || match.winnerId == null) return null;
    return match.winnerId == selfId;
  }

  /// Couleur du résultat du point de vue du joueur : VERT gagné / ROUGE perdu /
  /// doré pour un observateur ou un nul (neutre festif). Sert au texte, à
  /// l'icône ET au fond de la carte pour rester cohérent.
  Color get _outcomeColor => switch (_didWin) {
        true => ArenaColors.statusOk,
        false => ArenaColors.neonRed,
        null => _isPlayer ? ArenaColors.silver : ArenaColors.statusWarn,
      };

  IconData get _outcomeIcon => switch (_didWin) {
        true => Icons.emoji_events,
        false => Icons.sentiment_very_dissatisfied,
        null => _isPlayer && match.winnerId == null
            ? Icons.handshake
            : Icons.emoji_events,
      };

  /// Ligne de résultat : « TU AS GAGNÉ » / « TU AS PERDU » / « Match nul » pour
  /// le joueur ; libellé générique du gagnant pour un observateur.
  Widget _resultLine(AppLocalizations l10n) {
    if (!_isPlayer) {
      return Text(
        match.winnerId == null
            ? l10n.outcomeDraw
            : l10n.outcomeWinner(match.winnerId!.substring(0, 6)),
        textAlign: TextAlign.center,
        style: ArenaText.h1,
      );
    }
    final label = switch (_didWin) {
      true => l10n.outcomeYouWon,
      false => l10n.outcomeYouLost,
      null => l10n.outcomeDraw,
    };
    return ArenaChromeText(
      label,
      textAlign: TextAlign.center,
      style: ArenaText.display.copyWith(fontSize: 76),
      color: _outcomeColor,
      fit: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s1 = match.score1 ?? 0;
    final s2 = match.score2 ?? 0;
    final color = _outcomeColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Trophée pour le vainqueur ; sinon l'icône du résultat, teintée
        // (rouge perdu / neutre) comme le texte et l'historique.
        if (_didWin ?? false)
          const SizedBox(
            height: 244,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ArenaOrb(asset: ArenaVisuals.trophy, size: 230),
                Positioned.fill(child: ArenaConfetti()),
              ],
            ),
          )
        else
          MatchRingIcon(icon: _outcomeIcon, color: color),
        const SizedBox(height: ArenaSpacing.sm),
        _resultLine(l10n),
        ArenaChromeText(
          '$s1 — $s2',
          style: ArenaText.display.copyWith(fontSize: 84, height: 1.1),
          textAlign: TextAlign.center,
          fit: true,
        ),
        Text(
          l10n.outcomeFinalScore,
          textAlign: TextAlign.center,
          style: ArenaText.inputLabel,
        ),
        if (_isPlayer && !isDraughts) ...[
          const SizedBox(height: ArenaSpacing.xl),
          ManualUploadButton(matchId: match.id, playerId: selfId!),
        ],
      ],
    );
  }
}

/// Vue Litige — affichée quand `MatchStatus == disputed`. Pour les
/// joueurs : permet de re-soumettre un score corrigé ; pour les
/// observateurs : juste un bandeau d'info.
class DisputedView extends ConsumerStatefulWidget {
  const DisputedView({
    required this.match,
    required this.selfId,
    this.isDraughts = false,
    super.key,
  });

  final ArenaMatch match;
  final String? selfId;

  /// Jeu de dames : pas de vidéo de preuve (partie jouée in-app) → bouton
  /// d'upload manuel masqué.
  final bool isDraughts;

  @override
  ConsumerState<DisputedView> createState() => _DisputedViewState();
}

class _DisputedViewState extends ConsumerState<DisputedView> {
  bool _resolving = false;

  bool get _isPlayer =>
      widget.selfId != null &&
      (widget.selfId == widget.match.player1Id ||
          widget.selfId == widget.match.player2Id);

  bool get _isPlayer1 => widget.selfId == widget.match.player1Id;
  bool get _isKnockout => widget.match.groupId == null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!_isPlayer) {
      return _buildBanner();
    }

    final submissionsAsync =
        ref.watch(matchScoreSubmissionsProvider(widget.match.id));
    return submissionsAsync.when(
      loading: _buildBanner,
      error: (_, __) => _buildBanner(),
      data: (submissions) {
        final byPlayer = latestSubmissionPerPlayer(submissions);
        final p1Sub = widget.match.player1Id == null
            ? null
            : byPlayer[widget.match.player1Id];
        final p2Sub = widget.match.player2Id == null
            ? null
            : byPlayer[widget.match.player2Id];

        // If both players already concord on their LATEST submission
        // (e.g. the opponent corrected first and we just landed back on
        // this view), commit silently — resolveSubmissions promotes the
        // match to completed which collapses this view.
        if (p1Sub != null && p2Sub != null && !_resolving) {
          _resolving = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _autoResolve(p1Sub, p2Sub);
          });
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTitle(),
            const SizedBox(height: ArenaSpacing.md),
            _SubmittedScoresGrid(
              match: widget.match,
              p1Sub: p1Sub,
              p2Sub: p2Sub,
              selfIsPlayer1: _isPlayer1,
            ),
            const SizedBox(height: ArenaSpacing.md),
            _buildNotice(),
            const SizedBox(height: ArenaSpacing.lg),
            ArenaButton(
              label: l10n.outcomeEditMyScore,
              icon: Icons.edit_outlined,
              size: ArenaButtonSize.large,
              fullWidth: true,
              onPressed: () => _openEditDialog(
                _isPlayer1 ? p1Sub : p2Sub,
              ),
            ),
            if (!widget.isDraughts) ...[
              const SizedBox(height: ArenaSpacing.sm),
              ManualUploadButton(
                matchId: widget.match.id,
                playerId: widget.selfId!,
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _autoResolve(
    Map<String, dynamic> p1Sub,
    Map<String, dynamic> p2Sub,
  ) async {
    await resolveSubmissions(
      match: widget.match,
      p1Submission: p1Sub,
      p2Submission: p2Sub,
      repo: ref.read(matchRepositoryProvider),
      onError: (_) {/* silent — dispute view can retry on next build */},
    );
    if (mounted) _resolving = false;
  }

  Future<void> _openEditDialog(Map<String, dynamic>? mine) async {
    final pl = (mine?['payload'] as Map?)?.cast<String, dynamic>() ?? {};
    final s1 = pl['score1'] as int?;
    final s2 = pl['score2'] as int?;
    final viaPen = pl['via_penalties'] == true;
    final pen1 = pl['penalty1'] as int?;
    final pen2 = pl['penalty2'] as int?;
    final myInitial = (_isPlayer1 ? s1 : s2)?.toString() ?? '';
    final oppInitial = (_isPlayer1 ? s2 : s1)?.toString() ?? '';
    final myPenInitial = viaPen
        ? ((_isPlayer1 ? pen1 : pen2)?.toString() ?? '')
        : '';
    final oppPenInitial = viaPen
        ? ((_isPlayer1 ? pen2 : pen1)?.toString() ?? '')
        : '';

    final updated = await showDialog<EditedScore>(
      context: context,
      builder: (_) => EditScoreDialog(
        myInitial: myInitial,
        oppInitial: oppInitial,
        viaPenaltiesInitial: viaPen,
        myPenInitial: myPenInitial,
        oppPenInitial: oppPenInitial,
        knockout: _isKnockout,
      ),
    );
    if (updated == null || !mounted) return;

    final selfId = widget.selfId;
    if (selfId == null) return;

    final myGoals = updated.my;
    final oppGoals = updated.opp;
    final s1New = _isPlayer1 ? myGoals : oppGoals;
    final s2New = _isPlayer1 ? oppGoals : myGoals;
    final pen1New = updated.viaPenalties
        ? (_isPlayer1 ? updated.myPen : updated.oppPen)
        : null;
    final pen2New = updated.viaPenalties
        ? (_isPlayer1 ? updated.oppPen : updated.myPen)
        : null;

    try {
      await ref.read(matchRepositoryProvider).submitScore(
            matchId: widget.match.id,
            byProfileId: selfId,
            scoreP1: s1New,
            scoreP2: s2New,
            decidedByPenalties: updated.viaPenalties,
            penaltyP1: pen1New,
            penaltyP2: pen2New,
          );
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isKnockoutDrawRefusal(e)
                ? l10n.scoreKnockoutDrawError
                : l10n.outcomeResubmitError(e),
          ),
        ),
      );
      return;
    }
    // The realtime stream will pick up the new event and trigger
    // _autoResolve on the next build.
    setState(() => _resolving = false);
  }

  Widget _buildTitle() => ArenaChromeText(
        AppLocalizations.of(context).outcomeDisputeInProgress,
        style: ArenaText.display.copyWith(fontSize: 54),
        color: ArenaColors.neonRed,
        textAlign: TextAlign.center,
        fit: true,
      );

  Widget _buildNotice() => ArenaNotice(
        color: ArenaColors.neonRed,
        icon: Icons.gavel,
        message: AppLocalizations.of(context).outcomeDisputeExplanation,
      );

  Widget _buildBanner() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTitle(),
          const SizedBox(height: ArenaSpacing.md),
          _buildNotice(),
        ],
      );
}

class _SubmittedScoresGrid extends StatelessWidget {
  const _SubmittedScoresGrid({
    required this.match,
    required this.p1Sub,
    required this.p2Sub,
    required this.selfIsPlayer1,
  });

  final ArenaMatch match;
  final Map<String, dynamic>? p1Sub;
  final Map<String, dynamic>? p2Sub;
  final bool selfIsPlayer1;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            Expanded(
              child: _ScoreSubmissionCard(
                label: selfIsPlayer1
                    ? l10n.outcomeScoreCardYou
                    : l10n.outcomeScoreCardPlayer1,
                accent: ArenaColors.signalBlue,
                payload: (p1Sub?['payload'] as Map?)?.cast<String, dynamic>(),
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              child: _ScoreSubmissionCard(
                label: selfIsPlayer1
                    ? l10n.outcomeScoreCardPlayer2
                    : l10n.outcomeScoreCardYou,
                accent: ArenaColors.neonRed,
                payload: (p2Sub?['payload'] as Map?)?.cast<String, dynamic>(),
              ),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ArenaColors.void_,
              border: Border.all(color: ArenaColors.neonRed),
            ),
            child: Text(
              '≠',
              textScaler: TextScaler.noScaling,
              style: ArenaText.h3.copyWith(fontSize: 16),
            ),
          ),
        ),
      ],
    );
  }
}

class _ScoreSubmissionCard extends StatelessWidget {
  const _ScoreSubmissionCard({
    required this.label,
    required this.accent,
    required this.payload,
  });

  final String label;
  final Color accent;
  final Map<String, dynamic>? payload;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s1 = payload?['score1'] as int?;
    final s2 = payload?['score2'] as int?;
    final viaPen = payload?['via_penalties'] == true;
    final pen1 = payload?['penalty1'] as int?;
    final pen2 = payload?['penalty2'] as int?;

    return ArenaSurface(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: ArenaText.inputLabel.copyWith(color: ArenaColors.bone),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaChromeText(
            (s1 == null || s2 == null) ? '— : —' : '$s1 — $s2',
            style: ArenaText.display.copyWith(fontSize: 60),
            textAlign: TextAlign.center,
            fit: true,
          ),
          if (viaPen && pen1 != null && pen2 != null)
            Text(
              l10n.outcomeScoreShootout(pen1, pen2),
              textAlign: TextAlign.center,
              style: ArenaText.bodyMuted,
            ),
        ],
      ),
    );
  }
}

/// Carte terminale générique (annulé, forfait, etc.). Réutilisable hors
/// match-room — par exemple pour un EmptyState quand un match a été
/// supprimé.
class TerminalCard extends StatelessWidget {
  const TerminalCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
    super.key,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MatchRingIcon(icon: icon, color: color),
        MatchStepTitle(title: title, description: description),
      ],
    );
  }
}
