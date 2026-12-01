part of 'super_admin_broadcast.dart';

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onChanged});

  final _BroadcastMode mode;
  final ValueChanged<_BroadcastMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SuperPill(
            label: '📨 NOTIF PUSH',
            big: true,
            selected: mode == _BroadcastMode.push,
            onTap: () => onChanged(_BroadcastMode.push),
          ),
        ),
        const SizedBox(width: ArenaSpacing.sm),
        Expanded(
          child: SuperPill(
            label: '💬 MESSAGE CHAT',
            big: true,
            selected: mode == _BroadcastMode.chat,
            onTap: () => onChanged(_BroadcastMode.chat),
          ),
        ),
      ],
    );
  }
}

class _LoadingFilterButton extends StatelessWidget {
  const _LoadingFilterButton();

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      radius: ArenaRadius.xl,
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.md,
        vertical: 10,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 6),
          Text('Chargement…', style: ArenaText.body),
        ],
      ),
    );
  }
}

class _ActiveCompetitionsBadges extends StatelessWidget {
  const _ActiveCompetitionsBadges({
    required this.competitionIds,
    required this.comps,
    required this.onClearOne,
  });

  final List<String> competitionIds;
  final List<FilterableCompetition> comps;
  final ValueChanged<String> onClearOne;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ArenaSpacing.xs,
      runSpacing: ArenaSpacing.xs,
      children: [
        for (final id in competitionIds)
          _buildChip(id, comps.where((c) => c.id == id).firstOrNull),
      ],
    );
  }

  Widget _buildChip(String id, FilterableCompetition? c) {
    final label = c == null ? '🏆 Compétition ciblée' : '🏆 ${c.name}';
    return Container(
      padding: const EdgeInsets.only(left: ArenaSpacing.md),
      decoration: BoxDecoration(
        gradient: ArenaUltra.tint(ArenaColors.signalBlue),
        borderRadius: ArenaRadius.pill,
        border: Border.all(color: ArenaColors.signalBlue),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: ArenaText.h3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          InkResponse(
            onTap: () => onClearOne(id),
            radius: 22,
            child: const SizedBox.square(
              dimension: 44,
              child: Icon(Icons.close_rounded, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecipientCard extends StatelessWidget {
  const _RecipientCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(child: child);
  }
}

class _ImagePickerCard extends StatelessWidget {
  const _ImagePickerCard({
    required this.pickedImage,
    required this.uploadedUrl,
    required this.uploading,
    required this.onPick,
    required this.onClear,
  });

  final File? pickedImage;
  final String? uploadedUrl;
  final bool uploading;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (pickedImage == null) {
      return SuperDropZone(
        label: 'Ajouter une image (PNG / JPG / WebP · 5 MB max)',
        onTap: onPick,
      );
    }
    return ArenaSurface(
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(ArenaRadius.sm),
            child: Image.file(
              pickedImage!,
              height: 180,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Row(
            children: [
              Icon(
                uploading
                    ? Icons.cloud_upload_outlined
                    : (uploadedUrl != null
                        ? Icons.check_circle
                        : Icons.error_outline),
                color: uploading
                    ? ArenaColors.silver
                    : (uploadedUrl != null
                        ? ArenaColors.statusOk
                        : ArenaColors.neonRed),
                size: 18,
              ),
              const SizedBox(width: ArenaSpacing.xs),
              Expanded(
                child: Text(
                  uploading
                      ? 'Upload en cours…'
                      : (uploadedUrl != null
                          ? 'Image prête à envoyer'
                          : "Échec d'upload"),
                  style: ArenaText.body,
                ),
              ),
              TextButton(
                onPressed: uploading ? null : onClear,
                child: Text(
                  'Retirer',
                  style: ArenaText.small.copyWith(
                    color: ArenaColors.neonRed,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
