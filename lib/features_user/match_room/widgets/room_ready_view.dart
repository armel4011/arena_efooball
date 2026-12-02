import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/data/repositories/tutorial_video_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:arena/features_user/match_room/match_room_page.dart'
    show MatchRole;
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:arena/features_user/match_room/widgets/cyan_dashed_container.dart';
import 'package:arena/features_user/match_room/widgets/match_rules_dialog.dart';
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/features_user/match_room/widgets/open_chat_link.dart';
import 'package:arena/features_user/match_room/widgets/opponent_team_banner.dart';
import 'package:arena/features_user/match_room/widgets/start_game_first_card.dart';
import 'package:arena/features_user/match_room/widgets/team_name_guard.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Step 2 — Code shared, opponent joining. Affiche le code à copier +
/// CTA "JE SUIS DANS LA ROOM" pour les joueurs, ou un hint d'attente
/// pour les observers.
class RoomReadyView extends ConsumerStatefulWidget {
  const RoomReadyView({required this.match, required this.role, super.key});

  final ArenaMatch match;
  final MatchRole role;

  @override
  ConsumerState<RoomReadyView> createState() => _RoomReadyViewState();
}

class _RoomReadyViewState extends ConsumerState<RoomReadyView> {
  bool _submitting = false;
  late final TextEditingController _teamCtrl;

  /// Sous-étape LOCALE (comme le flux HOME) : 0 = saisie du nom d'équipe,
  /// 1 = « Activer l'enregistrement ». On NE persiste le nom d'équipe qu'à
  /// l'étape 1 : chez l'AWAY, le match est déjà `in_progress`, donc poser le
  /// team name déclencherait AUSSITÔT l'enregistrement (via selfJoined). En
  /// gardant le nom en local jusqu'à l'étape « Activer », aucune permission
  /// n'est demandée sur la page du nom d'équipe (étape 1 du modèle).
  int _localStep = 0;

  bool get _isPlayer1 => widget.role == MatchRole.player1;

  bool get _isHome =>
      widget.match.homePlayerId != null &&
      switch (widget.role) {
        MatchRole.player1 =>
          widget.match.player1Id == widget.match.homePlayerId,
        MatchRole.player2 =>
          widget.match.player2Id == widget.match.homePlayerId,
        MatchRole.observer => false,
      };

  @override
  void initState() {
    super.initState();
    final existing = _isPlayer1
        ? widget.match.player1TeamName
        : widget.match.player2TeamName;
    _teamCtrl = TextEditingController(text: existing ?? '');
  }

  @override
  void dispose() {
    _teamCtrl.dispose();
    super.dispose();
  }

  Future<void> _markStarted() async {
    final teamName = _teamCtrl.text.trim();
    // Garde-fou : le bouton est déjà désactivé tant que le nom est vide.
    if (teamName.isEmpty) return;
    // Les deux joueurs ne peuvent pas utiliser la même équipe.
    if (sameTeamAsOpponent(widget.match, teamName, isPlayer1: _isPlayer1)) {
      _showSameTeamError();
      return;
    }
    setState(() => _submitting = true);
    try {
      final repo = ref.read(matchRepositoryProvider);
      // Le nom d'équipe est obligatoire — on le persiste d'abord (aide à
      // l'arbitrage anti-triche + sert de signal « ce joueur a rejoint »
      // pour démarrer SON recording).
      await repo.setTeamName(
        matchId: widget.match.id,
        isPlayer1: _isPlayer1,
        teamName: teamName,
      );
      // Nouveau flux : quand l'AWAY rejoint, le match est DÉJÀ `in_progress`
      // (le HOME l'a démarré) — ne pas rappeler markInProgress (régresserait
      // rien mais inutile). Flux legacy `ready` : on flippe in_progress.
      if (widget.match.status != MatchStatus.inProgress) {
        await repo.markInProgress(widget.match.id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      if (isSameTeamError(e)) {
        _showSameTeamError();
        return;
      }
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.roomReadyMarkStartedError}$e')),
      );
    }
  }

  void _showSameTeamError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          "Cette équipe est déjà prise par l'adversaire — choisis-en une autre.",
        ),
      ),
    );
  }

  /// « Continuer » après le nom d'équipe : rappelle les réglages (prolongations
  /// + tirs au but à activer/désactiver selon KO/classement) via un dialogue
  /// bloquant, puis passe à l'étape d'activation de l'enregistrement.
  Future<void> _onContinue() async {
    final game = ref.read(matchGameTypeProvider(widget.match.id)).valueOrNull;
    final videoUrl = game == null
        ? null
        : ref.read(matchRulesVideoProvider(game)).valueOrNull?.videoUrl;
    final ok = await showMatchRulesDialog(
      context,
      isKo: widget.match.groupId == null,
      gameLabel: game?.label ?? 'ton jeu',
      videoUrl: videoUrl,
    );
    if (ok && mounted) setState(() => _localStep = 1);
  }

  Future<void> _copyCode(String code) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.roomReadyCodeCopied),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final code = widget.match.roomCode;
    final isPlayer = widget.role != MatchRole.observer;
    final hint = switch (widget.role) {
      MatchRole.observer => l10n.roomReadyHintObserver,
      _ when _isHome => l10n.roomReadyHintHome,
      _ => l10n.roomReadyHintAway,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CyanDashedContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.roomReadyCodeLabel,
                textAlign: TextAlign.center,
                style: ArenaText.section,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              MatchCodeTiles(code: code ?? '—', color: ArenaColors.gameEfoot),
              if (code != null) ...[
                const SizedBox(height: ArenaSpacing.md),
                ArenaButton(
                  label: l10n.roomReadyCopyTooltip,
                  icon: Icons.copy_outlined,
                  variant: ArenaButtonVariant.secondary,
                  fullWidth: true,
                  onPressed: () => _copyCode(code),
                ),
              ],
              const SizedBox(height: ArenaSpacing.md),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: ArenaText.bodyMuted,
              ),
            ],
          ),
        ),
        if (isPlayer) ...[
          const SizedBox(height: ArenaSpacing.lg),
          if (_localStep == 0) ...[
            // Étape 1 — nom d'équipe (aucun enregistrement déclenché : le nom
            // n'est PAS encore persisté, donc selfJoined reste faux).
            StartGameFirstCard(matchId: widget.match.id),
            const SizedBox(height: ArenaSpacing.md),
            OpponentTeamBanner(match: widget.match, isPlayer1: _isPlayer1),
            ArenaSectionTitle(l10n.roomReadyTeamNameLabel),
            const SizedBox(height: ArenaSpacing.sm),
            ArenaTextField(
              controller: _teamCtrl,
              prefixIcon: Icons.shield,
              hint: l10n.roomReadyTeamNameHint,
              maxLength: 40,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: ArenaSpacing.xs),
            Text(l10n.roomReadyTeamNameHelper, style: ArenaText.bodyMuted),
            const SizedBox(height: ArenaSpacing.md),
            ArenaButton(
              label: l10n.commonContinue,
              icon: Icons.arrow_forward_rounded,
              size: ArenaButtonSize.large,
              fullWidth: true,
              onPressed: _teamCtrl.text.trim().isEmpty ? null : _onContinue,
            ),
          ] else ...[
            // Étape 2 — activation de l'enregistrement. Le bouton persiste le
            // nom d'équipe (→ selfJoined) : c'est ICI que la permission de
            // capture est demandée.
            const MatchRingIcon(
              icon: Icons.videocam,
              color: ArenaColors.neonRed,
            ),
            MatchStepTitle(
              title: l10n.startRecordingActivateTitle,
              description: l10n.startRecordingActivateDesc,
            ),
            const SizedBox(height: ArenaSpacing.md),
            StartGameFirstCard(matchId: widget.match.id),
            const SizedBox(height: ArenaSpacing.md),
            ArenaButton(
              label: l10n.roomReadyJoinedButton,
              icon: Icons.fiber_manual_record,
              variant: ArenaButtonVariant.danger,
              size: ArenaButtonSize.large,
              fullWidth: true,
              isLoading: _submitting,
              onPressed: _markStarted,
            ),
          ],
          const SizedBox(height: ArenaSpacing.sm),
          OpenChatLink(matchId: widget.match.id),
        ],
      ],
    );
  }
}
