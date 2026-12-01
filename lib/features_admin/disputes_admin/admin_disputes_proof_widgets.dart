part of 'admin_disputes_page.dart';

/// Section « Preuves » : miniatures des captures (tap → visionneuse plein
/// écran) et tuiles vidéo (bouton → lecteur externe via url_launcher).
class _ProofsSection extends ConsumerWidget {
  const _ProofsSection({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proofs = ref.watch(adminDisputeProofsProvider(matchId));
    return proofs.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(ArenaSpacing.md),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'Erreur de chargement des preuves : ${arenaErrorMessage(e)}',
        style: ArenaText.bodyMuted,
      ),
      data: (list) {
        if (list.isEmpty) {
          return Text('Aucune preuve soumise', style: ArenaText.bodyMuted);
        }
        final match = ref.watch(matchByIdProvider(matchId)).valueOrNull;
        return _TileGrid(
          builder: (size) => [
            for (final p in list)
              _ProofTile(
                size: size,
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
  const _ProofTile({
    required this.proof,
    required this.size,
    this.homeId,
    this.awayId,
  });

  final SignedDisputeProof proof;
  final String? homeId;
  final String? awayId;

  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _thumb(context),
        const SizedBox(height: 3),
        SizedBox(
          width: size,
          child: Text(
            _disputePlayerRoleShort(
              proof.playerId,
              homeId: homeId,
              awayId: awayId,
            ),
            style: ArenaText.h3,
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
      return _VideoThumb(
        size: size,
        label: 'Vidéo',
        onTap: () => _openVideo(context),
      );
    }
    return InkWell(
      onTap: () => ArenaImageViewer.show(context, imageUrl: proof.url),
      borderRadius: BorderRadius.circular(ArenaRadius.xl),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ArenaRadius.xl),
        child: CachedNetworkImage(
          imageUrl: proof.url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            width: size,
            height: size,
            color: ArenaColors.carbon,
            child: const Center(child: CircularProgressIndicator()),
          ),
          errorWidget: (_, __, ___) => Container(
            width: size,
            height: size,
            color: ArenaColors.carbon,
            child: const Icon(
              Icons.broken_image_outlined,
              color: ArenaColors.silverDim,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openVideo(BuildContext context) async {
    final uri = Uri.tryParse(proof.url);
    var ok = false;
    if (uri != null) {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’ouvrir la vidéo.')),
      );
    }
  }
}

/// Bandeau « Plan anti-triche » (tiering P4) : pour le match, indique s'il a été
/// couvert par un egress LiveKit serveur (et POURQUOI : cagnotte / surveillance
/// / litige / aléa) ou par le seul commitment hash. Null = aucun plan assigné
/// (provider natif). Aide l'admin à savoir si une preuve serveur doit exister.
class _AnticheatPlanSection extends ConsumerWidget {
  const _AnticheatPlanSection({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(adminMatchAnticheatPlanProvider(matchId));
    return plan.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(ArenaSpacing.sm),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'Erreur de chargement du plan : ${arenaErrorMessage(e)}',
        style: ArenaText.bodyMuted,
      ),
      data: (p) {
        if (p == null) {
          return Text(
            'Aucun plan serveur assigné (provider natif ou match hors tiering).',
            style: ArenaText.bodyMuted,
          );
        }
        final livekit = p.isLivekit;
        final color = livekit ? ArenaColors.signalBlue : ArenaColors.silver;
        final who = p.recordedPlayerId;
        return ArenaSurface(
          accent: color,
          child: Row(
            children: [
              ArenaIconTile(
                icon: livekit ? Icons.cloud_done_outlined : Icons.fingerprint,
                color: color,
                size: 42,
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.tier.label, style: ArenaText.section),
                    const SizedBox(height: 2),
                    Text(
                      'Raison : ${anticheatReasonLabel(p.reason)}',
                      style: ArenaText.body,
                    ),
                    if (livekit && who != null && who.isNotEmpty)
                      Text(
                        'Joueur egressé : '
                        '${who.substring(0, who.length < 6 ? who.length : 6).toUpperCase()}',
                        style: ArenaText.body,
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

/// Section « Enregistrements auto » : preuves anti-triche captées
/// automatiquement (recorder natif ou LiveKit Track Egress). Chaque tuile
/// ouvre la vidéo dans le lecteur externe via une URL signée 1h.
class _RecordingsSection extends ConsumerWidget {
  const _RecordingsSection({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordings = ref.watch(adminMatchRecordingsProvider(matchId));
    return recordings.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(ArenaSpacing.md),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'Erreur de chargement des enregistrements : ${arenaErrorMessage(e)}',
        style: ArenaText.bodyMuted,
      ),
      data: (list) {
        if (list.isEmpty) {
          return Text(
            'Aucun enregistrement automatique',
            style: ArenaText.bodyMuted,
          );
        }
        final match = ref.watch(matchByIdProvider(matchId)).valueOrNull;
        return _TileGrid(
          builder: (size) => [
            for (final r in list)
              _RecordingTile(
                size: size,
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
  const _RecordingTile({
    required this.recording,
    required this.size,
    this.homeId,
    this.awayId,
  });

  final SignedMatchRecording recording;
  final String? homeId;
  final String? awayId;

  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _VideoThumb(
          size: size,
          label: recording.isLiveKit ? 'LiveKit' : 'Natif',
          onTap: () => _openVideo(context),
        ),
        const SizedBox(height: 3),
        SizedBox(
          width: size,
          child: Text(
            _disputePlayerRoleShort(
              recording.playerId,
              homeId: homeId,
              awayId: awayId,
            ),
            style: ArenaText.h3,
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
    var ok = false;
    if (uri != null) {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’ouvrir la vidéo.')),
      );
    }
  }
}

/// Deux vignettes par ligne.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.builder});

  final List<Widget> Function(double size) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final size = (box.maxWidth - ArenaSpacing.sm) / 2;
          return Wrap(
            spacing: ArenaSpacing.sm,
            runSpacing: ArenaSpacing.md,
            children: builder(size > 200 ? 200 : size.floorToDouble()),
          );
        },
      );
}

/// Vignette vidéo : visuel, bouton lecture et étiquette.
class _VideoThumb extends StatelessWidget {
  const _VideoThumb({
    required this.size,
    required this.label,
    required this.onTap,
  });

  final double size;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      child: SizedBox.square(
        dimension: size,
        child: ArenaSurface(
          image: ArenaVisuals.duel,
          padding: EdgeInsets.zero,
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: ArenaUltra.button(accent),
                    boxShadow: ArenaUltra.glow(accent),
                  ),
                  child: const Icon(Icons.play_arrow, size: 32),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                Text(
                  label,
                  style: ArenaText.section,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
