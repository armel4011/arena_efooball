import 'dart:async';

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/youtube_url.dart';
import 'package:arena/data/models/tutorial_video.dart';
import 'package:arena/data/repositories/game_rules_repository.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/data/repositories/tutorial_video_repository.dart';
import 'package:arena/features_shared/widgets/arena_youtube_player.dart';
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Écran de verrouillage de la salle de match : l'accès n'ouvre qu'à T-5 min
/// avant le coup d'envoi planifié (`scheduledAt`). Affiche un compte-à-rebours
/// vers l'ouverture et déverrouille automatiquement (invalide
/// [matchByIdProvider]) une fois l'heure atteinte, sans que le joueur ait à
/// quitter puis revenir.
///
/// Deux cas :
///  * [opensAt] non-null → match planifié : compte-à-rebours + heure du match.
///  * [opensAt] null → match pas encore programmé : message d'attente, sans
///    rebours (l'horaire sera fixé quand le round précédent se termine).
class MatchLockedView extends ConsumerStatefulWidget {
  const MatchLockedView({
    required this.matchId,
    required this.scheduledAt,
    required this.opensAt,
    super.key,
  });

  final String matchId;
  final DateTime? scheduledAt;
  final DateTime? opensAt;

  @override
  ConsumerState<MatchLockedView> createState() => _MatchLockedViewState();
}

class _MatchLockedViewState extends ConsumerState<MatchLockedView> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(MatchLockedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Le parent reconstruit ce widget à chaque tick du stream realtime du
    // match : l'horaire peut apparaître (round précédent terminé → l'horaire
    // du round suivant est posé) ou changer (reprogrammation admin) SANS que
    // l'écran soit démonté. Sans re-synchronisation, un rebours créé en
    // `initState` sur l'ancien horaire resterait seul juge — et un écran monté
    // sans horaire n'aurait jamais de rebours du tout.
    if (widget.opensAt != oldWidget.opensAt ||
        widget.matchId != oldWidget.matchId) {
      _syncTicker();
    }
  }

  /// (Re)pose le rebours sur l'horaire courant. Sans horaire, pas de ticker :
  /// l'écran affiche un message d'attente fixe.
  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (widget.opensAt == null) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!DateTime.now().isBefore(widget.opensAt!)) {
        // L'accès vient d'ouvrir : on invalide le match → la page parente
        // re-évalue le verrou et laisse entrer dans la room.
        _ticker?.cancel();
        ref.invalidate(matchByIdProvider(widget.matchId));
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final scheduledAt = widget.scheduledAt;
    final opensAt = widget.opensAt;

    // Scrollable : le compte-à-rebours reste centré quand l'écran est court,
    // mais les règles + la vidéo (qui peuvent être longues) peuvent défiler
    // sans déborder — l'ancien `Center > Column` figé le rendait impossible.
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Stack(
              children: [
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 260,
                  child: ArenaVisual(
                    asset: ArenaVisuals.duel,
                    veil: ArenaVeil.bottom,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ArenaSpacing.lg,
                    96,
                    ArenaSpacing.lg,
                    ArenaSpacing.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (opensAt == null)
                        const MatchRingIcon(
                          icon: Icons.schedule_outlined,
                          color: ArenaColors.signalBlue,
                          size: 220,
                        )
                      else
                        Center(
                          child: _CountdownDial(
                            remaining: opensAt.difference(DateTime.now()),
                            label: _formatCountdown(
                              opensAt.difference(DateTime.now()),
                            ),
                          ),
                        ),
                      const SizedBox(height: ArenaSpacing.xl),
                      ArenaChromeText(
                        opensAt == null
                            ? l10n.matchLockedNoScheduleTitle
                            : l10n.matchLockedTitle,
                        style: ArenaText.display.copyWith(fontSize: 46),
                        textAlign: TextAlign.center,
                        fit: true,
                      ),
                      const SizedBox(height: ArenaSpacing.sm),
                      Text(
                        opensAt == null
                            ? l10n.matchLockedNoScheduleBody
                            : l10n.matchLockedBody,
                        style: ArenaText.bodyMuted.copyWith(fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                      if (opensAt != null && scheduledAt != null) ...[
                        const SizedBox(height: ArenaSpacing.lg),
                        ArenaSurface(
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(
                              l10n.matchLockedScheduled(
                                DateFormat('EEE d MMM · HH:mm', locale)
                                    .format(scheduledAt.toLocal()),
                              ),
                              style: ArenaText.mono.copyWith(fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                      _gameBriefing(
                        l10n,
                        Localizations.localeOf(context).languageCode,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Bloc « à réviser avant de jouer » : règles du jeu + vidéo explicative,
  /// discriminés par le jeu de la compétition. Rendu vide tant que le jeu n'est
  /// pas résolu ou qu'aucun contenu n'a été saisi par l'admin — l'écran de
  /// verrouillage reste alors identique à avant.
  Widget _gameBriefing(AppLocalizations l10n, String lang) {
    final game = ref.watch(matchGameTypeProvider(widget.matchId)).valueOrNull;
    if (game == null) return const SizedBox.shrink();

    final rules = ref.watch(gameRulesProvider(game)).valueOrNull;
    // Plusieurs vidéos possibles (règles, prolongations, tirs au but…) — on
    // n'affiche que celles dont le lien est exploitable ET adaptées à la LANGUE
    // de l'utilisateur (`locale == lang`) ou universelles (`locale == null`).
    // Lecture IN-APP plein écran au tap (léger : pas N lecteurs embarqués).
    final videos = ref.watch(matchLockedVideosProvider(game)).valueOrNull ??
        const <TutorialVideo>[];
    final playable = [
      for (final v in videos)
        if (isPlayableYoutubeUrl(v.videoUrl) &&
            (v.locale == null || v.locale == lang))
          v,
    ];
    final hasRules = rules != null && rules.trim().isNotEmpty;
    if (!hasRules && playable.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: ArenaSpacing.xl),
        if (playable.isNotEmpty) ...[
          ArenaSectionTitle(l10n.matchRulesVideoTitle),
          const SizedBox(height: ArenaSpacing.sm),
          for (final v in playable) ...[
            _LockedVideoCard(video: v),
            const SizedBox(height: ArenaSpacing.sm),
          ],
          const SizedBox(height: ArenaSpacing.md),
        ],
        if (hasRules) ...[
          ArenaSectionTitle(l10n.matchRulesSectionTitle),
          const SizedBox(height: ArenaSpacing.sm),
          _RulesBlock(rules: rules.trim()),
        ],
      ],
    );
  }

  // (déplacé) — la carte vidéo est un widget dédié plus bas.

  /// hh:mm:ss si ≥ 1h, sinon mm:ss. Borné à 0.
  String _formatCountdown(Duration raw) {
    final d = raw.isNegative ? Duration.zero : raw;
    final h = d.inHours;
    final mm = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final ss = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (h > 0) return '${h.toString().padLeft(2, '0')}:$mm:$ss';
    return '$mm:$ss';
  }
}

/// Carte d'une vidéo de l'écran de verrouillage : titre + tap → lecture IN-APP
/// plein écran (`openFullscreenYoutube`). Évite d'embarquer N lecteurs YouTube
/// simultanés (lourd / WebView capricieuse) quand il y a plusieurs vidéos.
class _LockedVideoCard extends StatelessWidget {
  const _LockedVideoCard({required this.video});

  final TutorialVideo video;

  @override
  Widget build(BuildContext context) {
    final title =
        video.title.trim().isEmpty ? 'Vidéo explicative' : video.title.trim();
    return ArenaSurface(
      padding: const EdgeInsets.all(ArenaSpacing.md),
      onTap: () => openFullscreenYoutube(context, video.videoUrl),
      child: Row(
        children: [
          const ArenaIconTile(icon: Icons.play_arrow_rounded, size: 40),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Text(
              title,
              style: ArenaText.h3.copyWith(fontSize: 14),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(Icons.chevron_right, color: ArenaColors.silver),
        ],
      ),
    );
  }
}

/// Cadran : graduations = secondes restantes dans la minute en cours.
class _CountdownDial extends StatelessWidget {
  const _CountdownDial({required this.remaining, required this.label});

  final Duration remaining;
  final String label;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return CustomPaint(
      painter: MatchDialPainter(
        color: accent,
        lit: remaining.isNegative ? 0 : remaining.inSeconds.remainder(60),
      ),
      child: SizedBox.square(
        dimension: 252,
        child: Padding(
          padding: const EdgeInsets.all(46),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_clock, size: 44, color: accent),
              const SizedBox(height: ArenaSpacing.sm),
              Flexible(
                child: ArenaChromeText(
                  label,
                  style: ArenaText.display.copyWith(fontSize: 60),
                  textAlign: TextAlign.center,
                  fit: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rend une liste de règles (texte libre saisi par l'admin) de façon lisible :
/// on saute la ligne de titre « RÈGLES … » (l'en-tête de section suffit), et
/// chaque « N. Mot-clé : texte » devient une ligne aérée avec une pastille de
/// numéro et le mot-clé en gras.
class _RulesBlock extends StatelessWidget {
  const _RulesBlock({required this.rules});

  final String rules;

  static final _numbered = RegExp(r'^(\d+)\.\s*(.*)$');

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (final raw in rules.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final upper = line.toUpperCase();
      if (upper.startsWith('RÈGLES') || upper.startsWith('REGLES')) continue;
      if (items.isNotEmpty) {
        items.add(const SizedBox(height: ArenaSpacing.sm));
      }
      final m = _numbered.firstMatch(line);
      if (m != null) {
        items.add(_RuleRow(number: m.group(1)!, text: m.group(2)!));
      } else {
        items.add(
          Text(line, style: ArenaText.body.copyWith(color: ArenaColors.silver)),
        );
      }
    }
    return ArenaSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    // Met en gras le mot-clé avant le premier « : ».
    final idx = text.indexOf(' : ');
    final hasLabel = idx > 0;
    final label = hasLabel ? text.substring(0, idx) : '';
    final rest = hasLabel ? text.substring(idx + 3) : text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 26),
          child: Text(
            number,
            style: ArenaText.h1.copyWith(
              fontSize: 24,
              height: 1,
              color: ArenaColors.signalBlue,
            ),
          ),
        ),
        const SizedBox(width: ArenaSpacing.sm),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: ArenaText.body
                  .copyWith(color: ArenaColors.silver, height: 1.35),
              children: [
                if (hasLabel)
                  TextSpan(
                    text: '$label : ',
                    style: const TextStyle(
                      color: ArenaColors.bone,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                TextSpan(text: rest),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
