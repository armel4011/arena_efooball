import 'dart:async';

import 'package:arena/core/services/agora_streaming_service.dart';
import 'package:arena/core/services/anticheat/anticheat_config_service.dart';
import 'package:arena/core/services/anticheat/anticheat_provider.dart';
import 'package:arena/core/services/livekit_capture_service.dart';
import 'package:arena/core/services/match_recording_coordinator.dart';
import 'package:arena/core/services/native_lifecycle_events.dart';
import 'package:arena/core/services/permissions_service.dart';
import 'package:arena/core/services/proof_commitment_service.dart';
import 'package:arena/core/services/recording_overlay_controller.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/data/repositories/match_stream_repository.dart';
import 'package:arena/features_user/match_room/score_submit_error.dart';
import 'package:arena/features_user/match_room/widgets/match_recording_actions_sheet.dart';
import 'package:arena/features_user/match_room/widgets/recording_countdown_card.dart';
import 'package:arena/features_user/recording/overlay/overlay_restricted_guide.dart';
import 'package:arena/features_user/recording/overlay/recording_overlay_messages.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True only on a real Android device. False on web (where `dart:io` is
/// unsupported) and on every other platform — recording is Android-only.
bool get _isAndroidNative =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Glue between `MatchRoomPage` and PHASE 8's anti-cheat coordinator.
///
/// Listens to the match's status and:
///   * starts [MatchRecordingCoordinator] when the seated player enters
///     `in_progress` for the first time,
///   * lets it run while the player navigates back to the bracket and
///     re-enters the room (the coordinator state is owned at the
///     provider scope, so a remount doesn't restart anything),
///   * cleanly stops on terminal status transitions (`completed`,
///     `cancelled`, `forfeited`) — `disputed` is left running because
///     the dispute admin still wants the live recording footage.
///
/// Renders a slim "Recording…" banner so the user can see we're
/// actively recording. The banner stays empty for observers and on
/// non-Android platforms (recording is Android-only by design).
class MatchRecordingLifecycle extends ConsumerStatefulWidget {
  const MatchRecordingLifecycle({
    required this.match,
    required this.selfId,
    super.key,
  });

  final ArenaMatch match;

  /// Current Supabase user id, or null if logged out / observer.
  final String? selfId;

  @override
  ConsumerState<MatchRecordingLifecycle> createState() =>
      _MatchRecordingLifecycleState();
}

class _MatchRecordingLifecycleState
    extends ConsumerState<MatchRecordingLifecycle> {
  bool _startAttempted = false;
  String? _startError;

  /// Vrai si la capture native tourne SANS le bouton flottant (overlay refusé /
  /// restreint sur Android 13+). Non bloquant : on affiche une bannière qui
  /// ouvre le guide d'activation. La preuve est capturée quand même.
  bool _overlayMissing = false;

  bool get _isPlayer =>
      widget.selfId != null &&
      (widget.selfId == widget.match.player1Id ||
          widget.selfId == widget.match.player2Id);

  String? get _opponentId {
    if (widget.selfId == widget.match.player1Id) return widget.match.player2Id;
    if (widget.selfId == widget.match.player2Id) return widget.match.player1Id;
    return null;
  }

  /// Nom d'équipe du joueur courant (posé quand il rejoint / démarre). Sert
  /// de signal « ce joueur a rejoint la room » dans le nouveau flux.
  static String? _teamNameFor(ArenaMatch m, String? selfId) {
    if (selfId == m.player1Id) return m.player1TeamName;
    if (selfId == m.player2Id) return m.player2TeamName;
    return null;
  }

  /// Vrai quand le joueur courant a rejoint (team name non vide). Le HOME
  /// le pose à « DÉMARRER L'ENREGISTREMENT », l'AWAY à « J'AI REJOINT LA
  /// ROOM » — on ne démarre donc SON recording qu'à ce moment (l'AWAY ne
  /// filme pas avant d'avoir le code / rejoint la room).
  bool get _selfJoined =>
      _teamNameFor(widget.match, widget.selfId)?.trim().isNotEmpty ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeReact();
      _pushRoomCodeToOverlay();
    });
  }

  @override
  void didUpdateWidget(MatchRecordingLifecycle old) {
    super.didUpdateWidget(old);
    // Réagir au changement de statut ET au passage null→set du team name du
    // joueur courant : dans le nouveau flux, l'AWAY rejoint (pose son team
    // name) alors que le match est DÉJÀ in_progress — c'est ce changement,
    // pas le statut, qui doit déclencher son recording.
    final wasJoined =
        _teamNameFor(old.match, old.selfId)?.trim().isNotEmpty ?? false;
    if (old.match.status != widget.match.status || wasJoined != _selfJoined) {
      _maybeReact();
    }
    // L'hôte a renseigné / modifié le code de salle (realtime) → le rafraîchir
    // sur le bouton overlay de l'adversaire ET dans la notif de contrôle.
    if (old.match.roomCode != widget.match.roomCode) {
      _pushRoomCodeToOverlay();
      _pushRoomCodeToNotification();
    }
  }

  /// Pousse le code de salle vers le bouton flottant overlay CÔTÉ AWAY : le
  /// joueur voit le code (partagé par l'hôte) et sa mise à jour sans rouvrir
  /// l'app. No-op côté hôte (il l'a lui-même saisi) et hors capture native.
  void _pushRoomCodeToOverlay() {
    if (!_isAndroidNative || !_isPlayer) return;
    final isHome = widget.match.homePlayerId == widget.selfId;
    final code = isHome ? null : widget.match.roomCode;
    ref.read(recordingOverlayControllerProvider).setDisplayedRoomCode(code);
  }

  /// Pousse l'échange du code room vers la NOTIF de contrôle native (repli
  /// universel du panneau overlay : marche SANS permission de superposition —
  /// utile là où l'overlay est bloqué, Pixel 9 / Android 15). Le HOME (domicile)
  /// ENVOIE le code, et peut le RENVOYER tant que l'enregistrement tourne (une
  /// room recréée dans eFootball change de code) ; l'AWAY (extérieur) REÇOIT le
  /// code + un bouton « Copier ». No-op si aucune capture native n'est active
  /// (le service natif ignore alors l'update).
  void _pushRoomCodeToNotification() {
    if (!_isAndroidNative || !_isPlayer) return;
    unawaited(
      ref.read(nativeLifecycleEventsProvider).updateRoomCodeNotification(
            code: widget.match.roomCode,
            isHome: widget.match.homePlayerId == widget.selfId,
          ),
    );
  }

  Future<void> _maybeReact() async {
    if (!_isAndroidNative) return;
    if (!_isPlayer) return;

    final status = widget.match.status;
    final isInProgress = status == MatchStatus.inProgress;
    final isLive = isInProgress ||
        status == MatchStatus.scorePending ||
        status == MatchStatus.awaitingValidation;
    final isTerminal = status == MatchStatus.completed ||
        status == MatchStatus.cancelled ||
        status == MatchStatus.forfeited;

    if (isLive && _selfJoined && !_startAttempted) {
      // Posé AVANT tout `await` ci-dessous : sans ça, deux `_maybeReact`
      // concurrents (changement de statut pendant qu'on attend) franchiraient
      // tous les deux la garde et demanderaient DEUX fois le consentement de
      // capture. Toutes les sorties de ce bloc le posaient déjà — on le
      // remonte simplement pour fermer la fenêtre de ré-entrance.
      _startAttempted = true;

      // Ce joueur a-t-il déjà soumis son score ? Si oui, le match est joué
      // (en attente de l'adversaire, en litige ou en validation admin) :
      // filmer n'apporte rien et userait la batterie.
      //
      // ON ATTEND la réponse au lieu de lire `.valueOrNull` : un provider
      // encore en chargement rendait `null`, que le `?? false` traduisait en
      // « n'a rien soumis » — donc « relance la capture ». La garde traitait
      // « je ne sais pas encore » comme « non », précisément au premier build
      // après un remontage du widget, quand elle n'est justement pas chargée.
      // D'où une boîte « ARENA va commencer à capturer » qui resurgissait de
      // façon intermittente sur un match déjà joué.
      bool alreadySubmitted;
      try {
        final submissions = await ref
            .read(matchScoreSubmissionsProvider(widget.match.id).future);
        alreadySubmitted =
            submissions.any((s) => s['created_by'] == widget.selfId);
      } catch (_) {
        // Vraie panne (hors-ligne) : on ne saura pas. On démarre quand même —
        // une capture de trop coûte une boîte de dialogue, une capture
        // manquante coûte la PREUVE du match.
        alreadySubmitted = false;
      }
      if (!mounted) return;
      if (alreadySubmitted) return;

      // Garde anti-re-demande : si une capture tourne DÉJÀ (le coordinator et
      // le service LiveKit vivent à portée provider, ils survivent au remount de
      // ce widget quand on navigue hors/dans la salle), NE PAS redemander la
      // permission MediaProjection. Sans ça, `requestRecordingBundle()` ci-dessous
      // fait re-surgir la boîte de permission d'enregistrement alors que ça filme
      // déjà — le `startForMatch` refuserait le doublon, mais trop tard (la boîte
      // a déjà été montrée).
      //
      // Stopped/Forfeited = l'enregistrement a DÉJÀ eu lieu et s'est arrêté pour
      // ce match : PAS de reprise. Un arrêt en cours de match est DÉFINITIF — on
      // ne relance jamais (ni ici, ni au retour au premier plan).
      final coordState = ref.read(matchRecordingCoordinatorProvider).state;
      final liveKitCapturing =
          ref.read(liveKitCaptureServiceProvider).state is! LiveKitCaptureIdle;
      if (coordState is CoordinatorRecording ||
          coordState is CoordinatorPaused ||
          coordState is CoordinatorStopped ||
          coordState is CoordinatorForfeited ||
          liveKitCapturing) {
        return;
      }

      // Provider anti-triche actif — lecture réelle de app_config (pas le
      // best-effort sync : on est déjà dans un contexte async one-shot).
      AntiCheatProviderKind kind;
      try {
        kind = await ref.read(activeAntiCheatProviderProvider.future);
      } catch (_) {
        kind = AntiCheatProviderKind.fallback;
      }
      if (!mounted) return;

      // Exclusivité MediaProjection (Android 14+) : un seul provider démarre
      // une capture d'écran à la fois.
      if (kind == AntiCheatProviderKind.livekitTrackEgress) {
        // LiveKit Track Egress est facturé à la minute (2 pistes/match) : on
        // ne démarre l'egress que pendant le gameplay actif (in_progress).
        // Entrer en cours de score_pending/awaiting_validation = gameplay
        // déjà terminé → rien à filmer, on ne lance pas de capture facturée.
        if (isInProgress) {
          await _startLiveKit();
        }
      } else {
        await _startNative();
      }
      return;
    }

    // Couper l'egress LiveKit DÈS la fin du gameplay (sortie de in_progress
    // vers score_pending / awaiting_validation / …), sans attendre l'état
    // terminal : chaque minute post-gameplay serait facturée pour rien. Le
    // recorder natif (fichier local, sans coût/minute) garde son comportement
    // historique — il ne s'arrête qu'aux états terminaux (_stopOnTerminal).
    if (!isInProgress) {
      await _stopLiveKitIfRunning();
    }

    if (isTerminal) {
      await _stopOnTerminal();
    }
  }

  /// Coupe la capture LiveKit si elle tourne (idempotent). La room se ferme →
  /// le serveur reçoit `egress_ended` et clôture la facturation des minutes.
  Future<void> _stopLiveKitIfRunning() async {
    final livekit = ref.read(liveKitCaptureServiceProvider);
    if (livekit.state is! LiveKitCaptureIdle) {
      try {
        await livekit.stop();
      } catch (e) {
        debugPrint('[recording] livekit gameplay-end stop failed: $e');
      }
    }
  }

  /// Démarre la capture anti-triche via le recorder natif (filet de
  /// sécurité). Comportement historique INCHANGÉ.
  Future<void> _startNative() async {
    final coord = ref.read(matchRecordingCoordinatorProvider);
    var opp = _opponentId;
    // Debug-only fallback for solo BYE testing on the emulator: without
    // a real opponent the coordinator bails before MediaProjection. A
    // synthetic UUID lets the native recorder + overlay come up; the
    // forfeit auto-flow will FK-fail at markForfeit() if the pause grace
    // ever expires — fine, debug data only.
    if (opp == null && kDebugMode) {
      opp = '00000000-0000-0000-0000-000000000000';
    }
    if (opp == null) return;

    // Request runtime permissions BEFORE handing off to the native
    // recorder. Without RECORD_AUDIO the audio track is silently
    // dropped; without POST_NOTIFICATIONS (Android 13+) the foreground
    // service notification can't show and the OS kills the FGS in ~5s.
    final permissions = ref.read(permissionsServiceProvider);
    final bundle = await permissions.requestRecordingBundle();
    if (!bundle.allGranted) {
      _reportCaptureUnavailable('permission_denied');
      if (mounted) {
        setState(() => _startError = _bundleErrorMessage(bundle));
      }
      return;
    }

    // SYSTEM_ALERT_WINDOW = bouton flottant anti-triche : CONFORT, PAS requis
    // pour la preuve. La capture (MediaProjection natif, FGS dédié) survit sans
    // overlay — comme le chemin LiveKit. On demande donc la permission en
    // BEST-EFFORT et on NE bloque PLUS l'enregistrement si elle est refusée.
    //
    // Important sur Android 13+/15 : le toggle « Afficher au-dessus des autres
    // apps » est GRISÉ « paramètre restreint » pour les apps installées hors
    // Play Store (Pixel 9 & co) → l'utilisateur ne peut pas l'accorder par le
    // chemin normal. Bloquer là-dessus rendait la preuve impossible sur ces
    // téléphones. On enregistre quand même, et on guide vers l'activation du
    // bouton flottant via une bannière non bloquante (showOverlayRestrictedGuide).
    final overlay = await permissions.requestOverlay();
    if (mounted) {
      setState(() => _overlayMissing = !overlay.isGranted);
    }

    try {
      await coord.startForMatch(
        matchId: widget.match.id,
        playerId: widget.selfId!,
        opponentId: opp,
        // Rôle + code connus ici → la notif native affiche le bon bouton dès le
        // départ (HOME → « Envoyer code »), sans dépendre du push asynchrone.
        isHome: widget.match.homePlayerId == widget.selfId,
        roomCode: widget.match.roomCode,
      );
      // Autorise le volet pénaltys du mini-formulaire de score UNIQUEMENT en
      // élimination directe (pas de groupId) : en poule, un score nul reste nul.
      ref
          .read(recordingOverlayControllerProvider)
          .setAllowPenalties(widget.match.groupId == null);
      // Notif de contrôle native : pousse l'échange du code room selon le rôle
      // (HOME → réponse directe pour envoyer ; AWAY → code + Copier). Repli
      // universel du panneau overlay (marche même sans superposition, Pixel 9).
      _pushRoomCodeToNotification();
    } catch (e) {
      _reportCaptureUnavailable('start_failed');
      if (mounted) {
        setState(() => _startError = e.toString());
      }
    }
  }

  /// Signale au serveur (best-effort) que la capture n'a pas pu démarrer, pour
  /// que l'absence de preuve soit TRACÉE côté serveur (P1 #5) au lieu d'être
  /// indiscernable d'un échec réseau. Ne bloque jamais le flux de match.
  void _reportCaptureUnavailable(String reason) {
    final selfId = widget.selfId;
    if (selfId == null) return;
    unawaited(
      ref.read(proofCommitmentServiceProvider).reportUnavailableForMatch(
            matchId: widget.match.id,
            reason: reason,
          ),
    );
  }

  /// Démarre la capture anti-triche via LiveKit (publish-only). Pas
  /// d'overlay ni de micro : capture vidéo seule, enregistrée côté serveur
  /// par Track Egress. Seule POST_NOTIFICATIONS est requise (foreground
  /// service de capture d'écran) ; la consent MediaProjection est gérée par
  /// le plugin flutter_webrtc lui-même.
  Future<void> _startLiveKit() async {
    final permissions = ref.read(permissionsServiceProvider);
    final notif = await permissions.requestNotifications();
    if (!notif.isGranted) {
      _reportCaptureUnavailable('permission_denied');
      if (mounted) {
        setState(() => _startError = _notifErrorMessage(notif));
      }
      return;
    }

    // Bouton flottant overlay (best-effort) : on demande SYSTEM_ALERT_WINDOW
    // en amont pour qu'il s'affiche pendant la capture egress. Si l'utilisateur
    // refuse, la capture continue sans overlay (la notif système reste le
    // moyen d'arrêter) — on ne bloque donc PAS sur ce résultat.
    await permissions.requestOverlay();

    try {
      await ref
          .read(liveKitCaptureServiceProvider)
          .start(matchId: widget.match.id);
    } catch (e) {
      _reportCaptureUnavailable('start_failed');
      if (mounted) {
        setState(() => _startError = e.toString());
      }
    }
  }

  /// Stoppe le provider actif aux états terminaux du match. `disputed` reste
  /// volontairement en cours (l'admin veut la vidéo live). Les deux providers
  /// sont vérifiés : un changement de réglage en cours de match ne doit pas
  /// laisser une capture orpheline.
  Future<void> _stopOnTerminal() async {
    final coord = ref.read(matchRecordingCoordinatorProvider);
    if (coord.state is! CoordinatorIdle) {
      try {
        await coord.stopCleanly();
      } catch (e) {
        debugPrint('[recording] terminal stopCleanly failed: $e');
      }
    }
    // Match terminé → fermeture RÉELLE de l'overlay (idempotent : `stopCleanly`
    // le ferme déjà pour un arrêt en cours de match).
    try {
      await ref.read(recordingOverlayControllerProvider).stop();
    } catch (_) {}
    await _stopLiveKitIfRunning();
  }

  /// Score saisi depuis le mini-formulaire du bouton flottant. Mappe
  /// mon/adverse → score1/score2 (+ pénaltys) selon le rôle du joueur courant,
  /// SOUMET le score (`score_submitted`), puis scelle la preuve : l'arrêt propre
  /// déclenche l'export MP4 + le commit anti-triche via le listener racine
  /// (`_onRecordingStopped` dans `main_user.dart`), et ARENA repasse au premier
  /// plan pour montrer le résultat.
  ///
  /// ⚠️ Ordre volontaire : on soumet AVANT d'arrêter la capture. Si la
  /// soumission échoue (réseau), la capture CONTINUE pour permettre un nouvel
  /// essai — on ne scelle jamais une vidéo sur un score non enregistré.
  Future<void> _onOverlayScore(OverlayScore score) async {
    final selfId = widget.selfId;
    if (selfId == null) return;

    final isPlayer1 = selfId == widget.match.player1Id;
    // Pénaltys valides UNIQUEMENT en élimination directe (pas de groupId) : en
    // poule un score nul reste nul. Garde-fou pour les deux sources (overlay +
    // notif), au cas où le formulaire aurait proposé les tirs au but.
    final viaPen = score.viaPenalties && widget.match.groupId == null;
    final s1 = isPlayer1 ? score.my : score.opp;
    final s2 = isPlayer1 ? score.opp : score.my;
    final pen1 = viaPen ? (isPlayer1 ? score.myPen : score.oppPen) : null;
    final pen2 = viaPen ? (isPlayer1 ? score.oppPen : score.myPen) : null;

    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(matchRepositoryProvider).submitScore(
            matchId: widget.match.id,
            byProfileId: selfId,
            scoreP1: s1,
            scoreP2: s2,
            decidedByPenalties: viaPen,
            penaltyP1: pen1,
            penaltyP2: pen2,
          );
    } catch (e) {
      // Échec réseau : garder la capture pour un nouvel essai.
      messenger?.showSnackBar(
        SnackBar(content: Text(scoreSubmitErrorText(l10n, e))),
      );
      return;
    }

    // Score enregistré → sceller la preuve. `stopCleanly()` fait basculer le
    // coordinator en CoordinatorStopped, ce que le listener racine capte pour
    // exporter le MP4 + engager le hash anti-triche.
    //
    // On NE ramène PLUS ARENA au premier plan ici : eFootball est devant et
    // Android a tué l'activité d'ARENA en arrière-plan → `bringArenaToFront`
    // la RECRÉAIT à froid (« redémarrage » / parfois arrêt brutal). Le score et
    // la vidéo sont déjà sauvegardés (awaités ci-dessus) ; l'utilisateur rouvre
    // ARENA quand il veut et y voit le résultat, sans redémarrage forcé.
    final coord = ref.read(matchRecordingCoordinatorProvider);
    if (coord.state is CoordinatorRecording ||
        coord.state is CoordinatorPaused) {
      try {
        await coord.stopCleanly();
      } catch (e) {
        debugPrint('[recording] score stopCleanly failed: $e');
      }
    }
  }

  /// Démarre Agora en broadcaster après que l'overlay a demandé "Live".
  /// Le recording a déjà été stoppé par le coordinator (voir
  /// `_onOverlayAction.goLive`), donc plus aucune MediaProjection
  /// concurrente. Snackbar success / error pour informer le user.
  Future<void> _goLive(String matchId) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref
          .read(agoraStreamingServiceProvider)
          .joinAsBroadcaster(matchId: matchId);
      if (!mounted || messenger == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.recordingLiveStreamStarted),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[stream] goLive failed: $e\n$st');
      }
      if (!mounted || messenger == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.recordingLiveStreamError(e)),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  String _bundleErrorMessage(RecordingPermissionsBundle bundle) {
    final l10n = AppLocalizations.of(context);
    final missing = <String>[];
    if (!bundle.microphone.isGranted) missing.add(l10n.recordingPermMissingMic);
    if (!bundle.notifications.isGranted) {
      missing.add(l10n.recordingPermMissingNotifications);
    }
    final list = missing.join(' + ');
    if (bundle.microphone.needsSettings || bundle.notifications.needsSettings) {
      return l10n.recordingPermBundleNeedsSettings(list);
    }
    return l10n.recordingPermBundleDenied(list);
  }

  /// Message d'erreur quand POST_NOTIFICATIONS est refusée pour la capture
  /// LiveKit (foreground service). Réutilise les clés du bundle natif.
  String _notifErrorMessage(PermissionOutcome outcome) {
    final l10n = AppLocalizations.of(context);
    final label = l10n.recordingPermMissingNotifications;
    if (outcome.needsSettings) {
      return l10n.recordingPermBundleNeedsSettings(label);
    }
    return l10n.recordingPermBundleDenied(label);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!_isAndroidNative || !_isPlayer) {
      return const SizedBox.shrink();
    }

    // Pas d'auto-start streaming (Android 14+ refuse 2 MediaProjection
    // simultanées — cf. mémoire mediaprojection_constraints). En revanche
    // on PROPAGE l'éligibilité streaming au controller overlay : si
    // l'admin a flagué une row stream is_public + is_active ownée par
    // self, le 5ᵉ mini "Live" devient visible sur le bouton flottant.
    // Le tap sur ce mini déclenche `OverlayAction.goLive` côté
    // coordinator : stopCleanly + push matchId via `goLiveRequests`,
    // qu'on récupère ici pour appeler `joinAsBroadcaster`.
    ref
      ..listen<AsyncValue<List<MatchStream>>>(
        matchStreamsByMatchProvider(widget.match.id),
        (_, next) {
          final streams = next.valueOrNull;
          final eligible = streams != null &&
              streams.any(
                (s) => s.isPublic && s.isActive && s.playerId == widget.selfId,
              );
          ref
              .read(recordingOverlayControllerProvider)
              .setLiveAvailable(eligible);
        },
      )
      ..listen<AsyncValue<String>>(
        coordinatorGoLiveRequestsProvider,
        (_, next) {
          final matchId = next.valueOrNull;
          if (matchId == null || matchId.isEmpty) return;
          unawaited(_goLive(matchId));
        },
      )
      // MediaProjection morte (user a tapé Stop sur la notif système, ou
      // perm révoquée). Le service Kotlin a déjà teardown — on doit juste
      // propager au coord pour qu'il flippe son état + déclencher l'export.
      ..listen<AsyncValue<NativeLifecycleEvent>>(
        nativeLifecycleEventsStreamProvider,
        (_, next) {
          final evt = next.valueOrNull;
          if (evt == NativeLifecycleEvent.mediaProjectionDied ||
              evt == NativeLifecycleEvent.recorderStopRequested) {
            // Mort de la MediaProjection (stop système) OU tap « Arrêter » sur
            // la notif de contrôle → arrêt COORDONNÉ via le coordinator :
            // stopCleanly() coupe le recording ET ferme le bouton flottant
            // (et la notif est retirée par le teardown natif). Symétrique au
            // stop du bouton flottant, qui passe déjà par stopCleanly().
            final coord = ref.read(matchRecordingCoordinatorProvider);
            final s = coord.state;
            if (s is CoordinatorRecording || s is CoordinatorPaused) {
              unawaited(coord.stopCleanly());
            }
          } else if (evt == NativeLifecycleEvent.liveKitStopRequested) {
            // Tap "Arrêter" sur la notif (ou le bouton flottant) pendant une
            // capture LiveKit → on coupe la room (→ egress_ended serveur).
            final livekit = ref.read(liveKitCaptureServiceProvider);
            if (livekit.state is! LiveKitCaptureIdle) {
              unawaited(livekit.stop());
            }
          }
        },
      )
      // Open the actions sheet when the overlay sends a focusMain (tap on
      // the floating button). L'export MP4 vers Téléchargements/ARENA est
      // désormais déclenché par la transition CoordinatorRecording →
      // CoordinatorStopped (`_maybeAutoExportRecording` ci-dessus), donc
      // valable pour TOUS les chemins de stop : saveAndStop overlay, stop
      // via notif système Android, auto-stop 25 min, match terminé.
      // Le HOME a envoyé le code room via la réponse directe de la notif de
      // contrôle → on l'écrit dans matches.room_code (le trigger DB le relaie
      // à l'AWAY, qui le voit dans sa notif + « Copier »).
      ..listen<AsyncValue<String>>(nativeRoomCodeSubmittedProvider, (_, next) {
        final code = next.valueOrNull;
        if (code == null || code.trim().isEmpty) return;
        unawaited(
          ref.read(matchRepositoryProvider).sendRoomCode(
                matchId: widget.match.id,
                code: code,
              ),
        );
      })
      // Score saisi depuis le mini-formulaire du bouton flottant (« Score »
      // remplace « Enregistrer & arrêter ») → soumission + scellement vidéo.
      ..listen<AsyncValue<OverlayScore>>(overlayScoreSubmissionsProvider,
          (_, next) {
        final score = next.valueOrNull;
        if (score == null) return;
        unawaited(_onOverlayScore(score));
      })
      // Étape B — MÊME score, saisi depuis le bouton « Score » de la NOTIF de
      // contrôle (ScoreInputActivity) : repli universel là où l'overlay est
      // bloqué (Pixel 9 / Android 15). Même handler.
      ..listen<AsyncValue<OverlayScore>>(nativeScoreSubmittedProvider,
          (_, next) {
        final score = next.valueOrNull;
        if (score == null) return;
        unawaited(_onOverlayScore(score));
      })
      ..listen(coordinatorFocusRequestsProvider, (_, __) {
        if (!mounted) return;
        // Tap sur le bouton flottant pendant l'enregistrement → feuille
        // d'actions. Hors enregistrement, il n'y a plus de bouton flottant (fermé
        // à l'arrêt) donc plus de focus à traiter : pas de relance.
        final coordState = ref.read(matchRecordingCoordinatorProvider).state;
        final capturing = coordState is CoordinatorRecording ||
            coordState is CoordinatorPaused;
        if (capturing) {
          MatchRecordingActionsSheet.show(context);
        }
      });

    final startError = _startError;
    if (startError != null) {
      return _LifecycleBanner(
        icon: Icons.warning_amber_rounded,
        color: ArenaColors.warning,
        text: l10n.recordingBannerUnavailable(startError),
        onTap: () {
          setState(() {
            _startError = null;
            _startAttempted = false;
          });
          _maybeReact();
        },
      );
    }

    final asyncState = ref.watch(coordinatorStateProvider);
    final coordState = asyncState.value ?? const CoordinatorIdle();

    void openSheet() {
      MatchRecordingActionsSheet.show(context);
    }

    final nativeBanner = switch (coordState) {
      CoordinatorRecording() => _LifecycleBanner(
          icon: Icons.fiber_manual_record,
          color: ArenaColors.danger,
          text: l10n.recordingBannerRecording,
          onTap: openSheet,
        ),
      CoordinatorPaused() => _LifecycleBanner(
          icon: Icons.pause_circle_outline,
          color: ArenaColors.warning,
          text: l10n.recordingBannerPaused,
          onTap: openSheet,
        ),
      CoordinatorForfeited(reason: final r) => _LifecycleBanner(
          icon: Icons.flag_outlined,
          color: ArenaColors.danger,
          text: r == 'pause_grace_expired'
              ? l10n.recordingBannerForfeitPauseExpired
              : l10n.recordingBannerForfeitDeclared,
        ),
      _ => null,
    };
    if (nativeBanner != null) {
      final extras = <Widget>[
        nativeBanner,
        // Compte à rebours de la durée MAX d'enregistrement (25 min),
        // synchronisé avec le bouton flottant. Uniquement pendant
        // l'enregistrement ACTIF (le bandeau « pause » n'affiche pas de
        // décompte, il serait faux tant que c'est en pause).
        if (coordState is CoordinatorRecording) ...[
          const SizedBox(height: ArenaSpacing.sm),
          const RecordingCountdownCard(),
        ],
        // Capture active mais bouton flottant manquant (overlay refusé/
        // restreint sur Android 13+) → rappel NON bloquant vers le guide
        // d'activation. La preuve est capturée quand même.
        if (_overlayMissing &&
            (coordState is CoordinatorRecording ||
                coordState is CoordinatorPaused)) ...[
          const SizedBox(height: ArenaSpacing.sm),
          _LifecycleBanner(
            icon: Icons.open_in_new,
            color: ArenaColors.signalBlue,
            text: "Bouton flottant désactivé — appuie pour l'activer",
            onTap: () => showOverlayRestrictedGuide(context, ref),
          ),
        ],
      ];
      if (extras.length == 1) return nativeBanner;
      return Column(mainAxisSize: MainAxisSize.min, children: extras);
    }

    // Provider LiveKit actif : bannière simple « enregistrement en cours »
    // (pas d'overlay/pause/forfait — capture publish-only enregistrée serveur).
    final livekitState = ref.watch(liveKitCaptureStateProvider).value ??
        const LiveKitCaptureIdle();
    if (livekitState is LiveKitCapturePublishing) {
      return _LifecycleBanner(
        icon: Icons.fiber_manual_record,
        color: ArenaColors.danger,
        text: l10n.recordingBannerRecording,
      );
    }

    return const SizedBox.shrink();
  }
}

class _LifecycleBanner extends StatelessWidget {
  const _LifecycleBanner({
    required this.icon,
    required this.color,
    required this.text,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final inner = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.md,
        vertical: ArenaSpacing.sm,
      ),
      color: color.withValues(alpha: 0.16),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: ArenaText.small.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return inner;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: inner),
    );
  }
}
