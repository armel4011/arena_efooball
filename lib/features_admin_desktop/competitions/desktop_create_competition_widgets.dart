part of 'desktop_create_competition_page.dart';

// ─────────────────────────────────────────────────────────────────────
// Widgets privés
// ─────────────────────────────────────────────────────────────────────

class _StepsRail extends StatelessWidget {
  const _StepsRail({
    required this.steps,
    required this.current,
    required this.onTap,
    required this.canTap,
  });

  final List<String> steps;
  final int current;
  final ValueChanged<int> onTap;

  /// Étape atteignable au clic (les étapes en avant d'une étape invalide sont
  /// désactivées → on ne peut pas sauter le Récap sans tout renseigner).
  final bool Function(int) canTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: _StepTile(
              index: i,
              label: steps[i],
              active: i == current,
              done: i < current,
              first: i == 0,
              last: i == steps.length - 1,
              enabled: canTap(i),
              onTap: () => onTap(i),
            ),
          ),
      ],
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.index,
    required this.label,
    required this.active,
    required this.done,
    required this.enabled,
    required this.onTap,
    required this.first,
    required this.last,
  });

  final bool first;
  final bool last;
  final int index;
  final String label;
  final bool active;
  final bool done;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = !enabled
        ? ArenaColors.silverDim
        : active
            ? ArenaColors.neonRed
            : ArenaColors.silver;
    return HoverButton(
      onPressed: enabled ? onTap : null,
      builder: (context, states) {
        final hovered = states.isHovered;
        final color = done
            ? ArenaColors.statusOk
            : (active ? ArenaColors.neonRed : null);
        return FocusBorder(
          focused: states.isFocused,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _link(visible: !first, reached: active || done),
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: color == null
                          ? ArenaUltra.glass
                          : ArenaUltra.button(color),
                      border: Border.all(
                        color: hovered && enabled
                            ? ArenaColors.bone
                            : ArenaColors.borderHi,
                      ),
                      boxShadow: active ? ArenaUltra.glow(color!) : null,
                    ),
                    child: done
                        ? const Icon(
                            FluentIcons.accept,
                            size: 14,
                            color: ArenaColors.blackPure,
                          )
                        : Text(
                            '${index + 1}',
                            style: ArenaText.h2.copyWith(
                              color: active ? null : accent,
                              letterSpacing: 0,
                            ),
                          ),
                  ),
                  _link(visible: !last, reached: done),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: ArenaText.h3.copyWith(
                  color: active ? null : accent,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Demi-trait reliant une étape à sa voisine.
  Widget _link({required bool visible, required bool reached}) => Expanded(
        child: Container(
          height: 2,
          color: !visible
              ? null
              : reached
                  ? ArenaColors.statusOk
                  : ArenaColors.borderHi,
        ),
      );
}

/// Dialog de saisie d'un NOM (modèle de description / barème). Isolé dans un
/// StatefulWidget qui possède son controller (dispose sûr, pas de crash
/// `_dependents` — parité robustesse avec le wizard mobile).
class _NameInputDialog extends StatefulWidget {
  const _NameInputDialog({required this.title, required this.placeholder});

  final String title;
  final String placeholder;

  @override
  State<_NameInputDialog> createState() => _NameInputDialogState();
}

class _NameInputDialogState extends State<_NameInputDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: Text(widget.title),
      content: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextBox(
          padding: kDesktopFieldPadding,
          decoration: kDesktopFieldDecoration,
          foregroundDecoration: kDesktopFieldBorder,
          controller: _ctrl,
          autofocus: true,
          placeholder: widget.placeholder,
        ),
      ),
      actions: [
        DesktopGhostButton(
          label: 'Annuler',
          onPressed: () => Navigator.of(context).pop(),
        ),
        DesktopCta(
          label: 'Enregistrer',
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
        ),
      ],
    );
  }
}

/// Ouvre [_NameInputDialog] et renvoie le nom saisi (ou null si annulé).
Future<String?> _promptName(
  BuildContext context, {
  required String title,
  required String placeholder,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NameInputDialog(title: title, placeholder: placeholder),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ArenaSectionTitle(
        text.toUpperCase(),
        color: ArenaColors.neonRed,
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(label, style: ArenaText.bodyMuted.copyWith(fontSize: 13)),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: ArenaText.h3,
            ),
          ),
        ],
      ),
    );
  }
}
