part of 'desktop_disputes_page.dart';

/// Section « Preuves » (desktop, Fluent UI) : miniatures images + tuiles
/// vidéo ouvrant le clip dans le lecteur système (url_launcher).
class _ProofsSection extends ConsumerWidget {
  const _ProofsSection({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proofs = ref.watch(adminDisputeProofsProvider(matchId));
    return proofs.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: ProgressRing()),
      ),
      error: (e, _) => InfoBar(
        title: const Text('Preuves indisponibles'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (list) {
        if (list.isEmpty) {
          return Text(
            'Aucune preuve soumise',
            style: deskMuted,
          );
        }
        final match = ref.watch(matchByIdProvider(matchId)).valueOrNull;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final p in list)
              _ProofTile(
                proof: p,
                homeId: match?.player1Id,
                awayId: match?.player2Id,
              ),
          ],
        );
      },
    );
  }
}

class _ProofTile extends StatelessWidget {
  const _ProofTile({required this.proof, this.homeId, this.awayId});

  final SignedDisputeProof proof;
  final String? homeId;
  final String? awayId;

  static const double _width = 200;
  static const double _height = 130;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _thumb(context),
        const SizedBox(height: 4),
        SizedBox(
          width: _width,
          child: Text(
            _disputePlayerRoleShort(
              proof.playerId,
              homeId: homeId,
              awayId: awayId,
            ),
            style: ArenaText.h3.copyWith(fontSize: 14),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _thumb(BuildContext context) {
    if (proof.isVideo) {
      return SizedBox(
        width: _width,
        height: _height,
        child: DeskVideoTile(
          label: 'Vidéo',
          onPressed: () => _openVideo(context),
        ),
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => ArenaImageViewer.show(context, imageUrl: proof.url),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ArenaRadius.xl),
          child: CachedNetworkImage(
            imageUrl: proof.url,
            width: _width,
            height: _height,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(
              width: _width,
              height: _height,
              color: ArenaColors.carbon,
              child: const Center(child: ProgressRing()),
            ),
            errorWidget: (_, __, ___) => Container(
              width: _width,
              height: _height,
              color: ArenaColors.carbon,
              child: const Icon(FluentIcons.photo_error),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openVideo(BuildContext context) async {
    final uri = Uri.tryParse(proof.url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// Bandeau « Plan anti-triche » (tiering P4, desktop) : tier (natif seul /
/// egress LiveKit) + raison de la décision serveur + joueur egressé. Null =
/// aucun plan assigné (provider natif).
class _AnticheatPlanSection extends ConsumerWidget {
  const _AnticheatPlanSection({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(adminMatchAnticheatPlanProvider(matchId));
    return plan.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => Text(
        'Erreur de chargement du plan : ${arenaErrorMessage(e)}',
        style: deskMuted,
      ),
      data: (p) {
        if (p == null) {
          return Text(
            'Aucun plan serveur assigné (provider natif ou match hors tiering).',
            style: deskMuted,
          );
        }
        final livekit = p.isLivekit;
        final color = livekit ? ArenaColors.signalBlue : ArenaColors.silver;
        final who = p.recordedPlayerId;
        return DesktopUltraCard(
          accent: livekit ? color : null,
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          child: Row(
            children: [
              ArenaIconTile(
                icon: livekit ? FluentIcons.cloud : FluentIcons.fingerprint,
                color: color,
                size: 44,
              ),
              const SizedBox(width: ArenaSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.tier.label,
                      style: ArenaText.h3.copyWith(fontSize: 15),
                    ),
                    Text(
                      'Raison : ${anticheatReasonLabel(p.reason)}',
                      style: deskMuted,
                    ),
                    if (livekit && who != null && who.isNotEmpty)
                      Text(
                        'Joueur egressé : '
                        '${who.substring(0, who.length < 6 ? who.length : 6).toUpperCase()}',
                        style: deskMuted,
                      ),
                  ],
                ),
              ),
            ],
          ),
        );

      },
    );
  }
}

/// Section « Enregistrements auto » (desktop) : preuves anti-triche captées
/// automatiquement (recorder natif ou LiveKit Track Egress), ouvertes dans le
/// lecteur système via URL signée.
class _RecordingsSection extends ConsumerWidget {
  const _RecordingsSection({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordings = ref.watch(adminMatchRecordingsProvider(matchId));
    return recordings.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: ProgressRing()),
      ),
      error: (e, _) => InfoBar(
        title: const Text('Enregistrements indisponibles'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (list) {
        if (list.isEmpty) {
          return Text(
            'Aucun enregistrement automatique',
            style: deskMuted,
          );
        }
        final match = ref.watch(matchByIdProvider(matchId)).valueOrNull;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final r in list)
              _RecordingTile(
                recording: r,
                homeId: match?.player1Id,
                awayId: match?.player2Id,
              ),
          ],
        );
      },
    );
  }
}

class _RecordingTile extends StatelessWidget {
  const _RecordingTile({required this.recording, this.homeId, this.awayId});

  final SignedMatchRecording recording;
  final String? homeId;
  final String? awayId;

  static const double _width = 200;
  static const double _height = 130;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: _width,
          height: _height,
          child: DeskVideoTile(
            label: recording.isLiveKit ? 'LiveKit' : 'Natif',
            onPressed: () => _openVideo(context),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: _width,
          child: Text(
            _disputePlayerRoleShort(
              recording.playerId,
              homeId: homeId,
              awayId: awayId,
            ),
            style: ArenaText.h3.copyWith(fontSize: 14),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Future<void> _openVideo(BuildContext context) async {
    final uri = Uri.tryParse(recording.url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
