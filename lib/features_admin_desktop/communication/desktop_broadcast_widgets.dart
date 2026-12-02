part of 'desktop_broadcast_page.dart';

// ─────────────────────────────────────────────────────────────────────────
// Widgets privés
// ─────────────────────────────────────────────────────────────────────────

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onChanged});

  final _BroadcastMode mode;
  final ValueChanged<_BroadcastMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ArenaSpacing.sm,
      runSpacing: ArenaSpacing.sm,
      children: [
        DeskPill(
          label: 'NOTIFICATION PUSH',
          selected: mode == _BroadcastMode.push,
          onChanged: (_) => onChanged(_BroadcastMode.push),
        ),
        DeskPill(
          label: 'MESSAGE CHAT',
          selected: mode == _BroadcastMode.chat,
          onChanged: (_) => onChanged(_BroadcastMode.chat),
        ),
      ],
    );
  }
}

class _RecipientsBar extends StatelessWidget {
  const _RecipientsBar({required this.usersAsync});

  final AsyncValue<List<dynamic>> usersAsync;

  @override
  Widget build(BuildContext context) {
    return usersAsync.when(
      loading: () => const _RecipientCard(
        icon: FluentIcons.people,
        color: ArenaColors.silver,
        text: 'Calcul du nombre de destinataires…',
        showRing: true,
      ),
      error: (e, _) => _RecipientCard(
        icon: FluentIcons.error_badge,
        color: ArenaColors.neonRed,
        text: 'Erreur de filtre : $e',
      ),
      data: (list) => list.isEmpty
          ? const _RecipientCard(
              icon: FluentIcons.warning,
              color: ArenaColors.statusWarn,
              text: 'Aucun destinataire — ajustez les filtres.',
            )
          : _RecipientCard(
              icon: FluentIcons.group,
              color: ArenaColors.signalBlue,
              count: list.length,
              text: 'destinataire(s) ciblé(s)',
            ),
    );
  }
}

class _RecipientCard extends StatelessWidget {
  const _RecipientCard({
    required this.icon,
    required this.color,
    required this.text,
    this.count,
    this.showRing = false,
  });

  final IconData icon;
  final Color color;
  final String text;

  /// Nombre de destinataires, en très grand.
  final int? count;
  final bool showRing;

  @override
  Widget build(BuildContext context) {
    return DesktopUltraCard(
      accent: color,
      child: Row(
        children: [
          if (count != null)
            Flexible(child: DeskAmount('$count', color: color, size: 72))
          else if (showRing)
            const SizedBox(
              height: 24,
              width: 24,
              child: ProgressRing(strokeWidth: 2),
            )
          else
            ArenaIconTile(icon: icon, color: color, size: 44),
          const SizedBox(width: ArenaSpacing.lg),
          Expanded(
            child: Text(text, style: ArenaText.h3.copyWith(fontSize: 15)),
          ),
        ],
      ),
    );
  }
}

class _ImagePicker extends StatelessWidget {
  const _ImagePicker({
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
      return DeskDropZone(
        label: 'Ajouter une image (PNG / JPG / WebP)',
        onPressed: onPick,
      );
    }

    return DesktopUltraCard(
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(ArenaRadius.sm),
            child: Image.file(
              pickedImage!,
              height: 160,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (uploading)
                const SizedBox(
                  height: 14,
                  width: 14,
                  child: ProgressRing(strokeWidth: 2),
                )
              else
                Icon(
                  uploadedUrl != null
                      ? FluentIcons.completed_solid
                      : FluentIcons.error_badge,
                  size: 16,
                  color: uploadedUrl != null
                      ? ArenaColors.statusOk
                      : ArenaColors.neonRed,
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  uploading
                      ? 'Upload en cours…'
                      : (uploadedUrl != null
                          ? 'Image prête à envoyer'
                          : 'Échec de l’upload'),
                  style: deskMuted,
                ),
              ),
              HyperlinkButton(
                onPressed: uploading ? null : onClear,
                child: Text(
                  'Retirer',
                  style: ArenaText.h3.copyWith(
                    color: deskLight(ArenaColors.neonRed),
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
