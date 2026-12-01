part of 'create_competition_page.dart';

/// Petite popup qui demande le nom d'un modèle. StatefulWidget pour que le
/// `TextEditingController` soit créé et disposé selon le cycle de vie du
/// widget (et non à la complétion du `showDialog`, ce qui détruit le
/// controller alors que le `TextField` est encore monté → assertion
/// `_dependents.isEmpty`).
class _TemplateNameDialog extends StatefulWidget {
  const _TemplateNameDialog();

  @override
  State<_TemplateNameDialog> createState() => _TemplateNameDialogState();
}

class _TemplateNameDialogState extends State<_TemplateNameDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_ctrl.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nom du modèle'),
      content: ArenaTextField(
        controller: _ctrl,
        hint: 'Ex. Tournoi payant week-end',
        autofocus: true,
        textInputAction: TextInputAction.done,
        onChanged: (_) {},
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Bottom sheet de la bibliothèque de modèles : liste les modèles nommés,
/// chacun cliquable (insertion) avec une action de suppression. État local
/// (copie de la liste) pour se rafraîchir après suppression sans dépendre du
/// provider dans la route modale.
class _TemplateLibrarySheet extends StatefulWidget {
  const _TemplateLibrarySheet({
    required this.initial,
    required this.onInsert,
    required this.onDelete,
  });

  final List<DescriptionTemplate> initial;
  final ValueChanged<DescriptionTemplate> onInsert;
  final ValueChanged<DescriptionTemplate> onDelete;

  @override
  State<_TemplateLibrarySheet> createState() => _TemplateLibrarySheetState();
}

/// Bibliothèque GÉNÉRIQUE (nom + aperçu) — utilisée pour les modèles de
/// codes de paiement et de barème de récompenses. Mêmes ergonomie/visuel que
/// [_TemplateLibrarySheet] mais sans dépendre d'un type concret.
class _NamedTemplateSheet extends StatefulWidget {
  const _NamedTemplateSheet({
    required this.title,
    required this.subtitle,
    required this.items,
    required this.onInsert,
    required this.onDelete,
  });

  final String title;
  final String subtitle;

  /// Couples (nom, aperçu) dans l'ordre d'affichage.
  final List<({String name, String preview})> items;
  final ValueChanged<int> onInsert;
  final ValueChanged<int> onDelete;

  @override
  State<_NamedTemplateSheet> createState() => _NamedTemplateSheetState();
}

class _NamedTemplateSheetState extends State<_NamedTemplateSheet> {
  late final List<({String name, String preview})> _items = [...widget.items];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ArenaChromeText(widget.title, style: ArenaText.h1),
            const SizedBox(height: ArenaSpacing.xs),
            Text(widget.subtitle, style: ArenaTypography.bodySmall),
            const SizedBox(height: ArenaSpacing.md),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.lg),
                child: Text('Aucun modèle enregistré.', style: ArenaText.body),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _items.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: ArenaSpacing.sm),
                  itemBuilder: (_, i) {
                    final item = _items[i];
                    return _TemplateRow(
                      name: item.name,
                      preview: item.preview,
                      onTap: () => widget.onInsert(i),
                      onDelete: () {
                        widget.onDelete(i);
                        setState(() => _items.removeAt(i));
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TemplateLibrarySheetState extends State<_TemplateLibrarySheet> {
  late final List<DescriptionTemplate> _saved = [...widget.initial];

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ArenaChromeText(
              'Mes modèles de description',
              style: ArenaText.h1,
            ),
            const SizedBox(height: ArenaSpacing.xs),
            Text(
              'Touche un modèle pour insérer son texte dans la description.',
              style: ArenaTypography.bodySmall,
            ),
            const SizedBox(height: ArenaSpacing.md),
            if (saved.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.lg),
                child: Text('Aucun modèle enregistré.', style: ArenaText.body),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: saved.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: ArenaSpacing.sm),
                  itemBuilder: (_, i) {
                    final tpl = saved[i];
                    final preview = tpl.text.replaceAll('\n', ' ').trim();
                    return _TemplateRow(
                      name: tpl.name,
                      preview: preview,
                      onTap: () => widget.onInsert(tpl),
                      onDelete: () {
                        widget.onDelete(tpl);
                        setState(() => _saved.removeAt(i));
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Ligne d'un modèle : insertion au toucher, suppression à droite.
class _TemplateRow extends StatelessWidget {
  const _TemplateRow({
    required this.name,
    required this.preview,
    required this.onTap,
    required this.onDelete,
  });

  final String name;
  final String preview;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        padding: const EdgeInsets.all(ArenaSpacing.md),
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: ArenaText.h3.copyWith(fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ArenaTypography.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(
                Icons.delete_outline,
                color: ArenaColors.danger,
              ),
              tooltip: 'Supprimer',
              onPressed: onDelete,
            ),
          ],
        ),
      );
}
