import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/whatsapp_group_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écran super-admin desktop : groupes WhatsApp obligatoires en nombre
/// illimité (« Nouveau groupe »), bascule automatique à 1020 validations.
/// Équivalent Fluent de SuperAdminWhatsAppGroup.
class DesktopWhatsAppGroupPage extends ConsumerStatefulWidget {
  const DesktopWhatsAppGroupPage({super.key});

  @override
  ConsumerState<DesktopWhatsAppGroupPage> createState() =>
      _DesktopWhatsAppGroupPageState();
}

class _GroupDraft {
  _GroupDraft({this.stats, String url = '', String name = ''})
      : url = TextEditingController(text: url),
        name = TextEditingController(text: name);

  final WhatsAppGroupSlot? stats;
  final TextEditingController url;
  final TextEditingController name;

  int? get id => stats?.id;

  void dispose() {
    url.dispose();
    name.dispose();
  }
}

class _DesktopWhatsAppGroupPageState
    extends ConsumerState<DesktopWhatsAppGroupPage> {
  final List<_GroupDraft> _drafts = [];

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final groups =
          await ref.read(whatsAppGroupRepositoryProvider).fetchGroups();
      for (final d in _drafts) {
        d.dispose();
      }
      _drafts
        ..clear()
        ..addAll([
          for (final g in groups)
            _GroupDraft(stats: g, url: g.inviteUrl, name: g.groupName),
        ]);
    } catch (e) {
      _error = arenaErrorMessage(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _addGroup() {
    final suggestion = WhatsAppGroupRepository.suggestNextName(
      _drafts.map((d) => d.name.text).where((n) => n.trim().isNotEmpty),
    );
    setState(() => _drafts.add(_GroupDraft(name: suggestion)));
  }

  Future<void> _removeGroup(int index) async {
    final draft = _drafts[index];
    final members = draft.stats?.members ?? 0;
    if (members > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
          title: const Text('Supprimer ce groupe ?'),
          content: Text(
            '$members joueur(s) l’ont validé. Ils restent validés, mais ne '
            'compteront plus dans le remplissage. La suppression est '
            'appliquée à l’enregistrement.',
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Supprimer'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _drafts.removeAt(index));
    draft.dispose();
  }

  Future<void> _save({bool disable = false}) async {
    if (disable) {
      for (final d in _drafts) {
        d.dispose();
      }
      _drafts.clear();
    }
    setState(() {
      _saving = true;
      _error = null;
      _success = null;
    });
    try {
      await ref.read(whatsAppGroupRepositoryProvider).saveGroups([
        for (final d in _drafts)
          (id: d.id, inviteUrl: d.url.text, groupName: d.name.text),
      ]);
      await _load();
      if (mounted) {
        setState(
          () => _success = disable
              ? 'Étape « groupe WhatsApp » désactivée.'
              : 'Groupes WhatsApp enregistrés.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = arenaErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _allFull {
    final saved = _drafts.map((d) => d.stats).whereType<WhatsAppGroupSlot>();
    return saved.isNotEmpty && saved.every((s) => s.isFull);
  }

  @override
  Widget build(BuildContext context) {
    return DeskPage(
      title: 'GROUPES WHATSAPP',
      actions: [
        if (!_loading)
          DeskButton(
            label: '+ Nouveau groupe',
            solid: false,
            color: ArenaColors.success,
            onPressed: _saving ? null : _addGroup,
          ),
      ],
      child: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: kDeskListPadding,
              children: [
                Text(
                  'Tout joueur doit rejoindre l’un de ces groupes puis saisir '
                  'son nom. Les nouveaux reçoivent le lien du premier groupe '
                  'non plein (${WhatsAppGroupRepository.defaultCapacity} '
                  'validations), puis du suivant. Le remplissage compte les '
                  'joueurs ARENA ayant validé (WhatsApp ne communique pas son '
                  'nombre de membres).',
                  style: deskMuted,
                ),
                if (_allFull) ...[
                  const SizedBox(height: 12),
                  const InfoBar(
                    title: Text('Tous les groupes sont pleins'),
                    content: Text(
                      'Les nouveaux joueurs ne sont plus bloqués. Ajoute un '
                      'groupe.',
                    ),
                    severity: InfoBarSeverity.warning,
                  ),
                ],
                const SizedBox(height: ArenaSpacing.xl),
                if (_drafts.isEmpty)
                  const DeskEmpty(
                    icon: FluentIcons.group,
                    message:
                        'Aucun groupe : l’étape est inactive. Ajoute un groupe '
                        'pour l’activer.',
                  )
                else
                  DeskGrid(
                    minTile: 250,
                    maxCols: 3,
                    children: [
                      for (var i = 0; i < _drafts.length; i++)
                        _groupCard(i + 1, _drafts[i], () => _removeGroup(i)),
                    ],
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  InfoBar(
                    title: const Text('Erreur'),
                    content: Text(_error!),
                    severity: InfoBarSeverity.error,
                  ),
                ],
                if (_success != null) ...[
                  const SizedBox(height: 12),
                  InfoBar(
                    title: const Text('OK'),
                    content: Text(_success!),
                    severity: InfoBarSeverity.success,
                  ),
                ],
                const SizedBox(height: ArenaSpacing.xl),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: DeskButton(
                        label: _saving ? 'Enregistrement…' : 'Enregistrer',
                        color: ArenaColors.success,
                        large: true,
                        expand: true,
                        onPressed: _saving ? null : _save,
                      ),
                    ),
                    const SizedBox(width: ArenaSpacing.lg),
                    Expanded(
                      child: DeskButton(
                        label: "Désactiver l'étape",
                        solid: false,
                        large: true,
                        expand: true,
                        onPressed: _saving || _drafts.isEmpty
                            ? null
                            : () => _save(disable: true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _groupCard(int number, _GroupDraft draft, VoidCallback onRemove) {
    final stats = draft.stats;
    final (String badge, Color color) = stats == null
        ? ('NOUVEAU', ArenaColors.signalBlue)
        : stats.isCurrent
            ? ('EN COURS', ArenaColors.success)
            : stats.isFull
                ? ('PLEIN', ArenaColors.neonRed)
                : ('EN ATTENTE', ArenaColors.silver);
    final percent = stats == null
        ? 0.0
        : (stats.members / stats.capacity * 100).clamp(0, 100).toDouble();
    return DeskCard(
      key: ObjectKey(draft),
      accent: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Groupe $number',
                  style: ArenaText.h3.copyWith(fontSize: 17),
                ),
              ),
              DeskBadge(badge, color: color),
              const SizedBox(width: ArenaSpacing.sm),
              DeskIconButton(
                icon: FluentIcons.delete,
                color: ArenaColors.neonRed,
                onPressed: _saving ? null : onRemove,
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.xl),
          Center(
            child: SizedBox.square(
              dimension: 140,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProgressRing(
                    value: percent,
                    strokeWidth: 13,
                    activeColor: color,
                    backgroundColor: ArenaColors.steel,
                  ),
                  Center(
                    child: DeskName(
                      stats == null ? '—' : '${percent.floor()}%',
                      size: 48,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text(
            stats == null ? '' : '${stats.members} / ${stats.capacity} validés',
            textAlign: TextAlign.center,
            style: ArenaText.mono.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: ArenaSpacing.md),
          TextBox(
            padding: kDesktopFieldPadding,
            decoration: kDesktopFieldDecoration,
            foregroundDecoration: kDesktopFieldBorder,
            controller: draft.url,
            placeholder: 'https://chat.whatsapp.com/…',
            prefix: const DesktopFieldIcon(FluentIcons.link),
            enabled: !_saving,
          ),
          const SizedBox(height: ArenaSpacing.md),
          TextBox(
            padding: kDesktopFieldPadding,
            decoration: kDesktopFieldDecoration,
            foregroundDecoration: kDesktopFieldBorder,
            controller: draft.name,
            placeholder: 'Nom exact du groupe',
            prefix: const DesktopFieldIcon(FluentIcons.group),
            enabled: !_saving,
          ),
        ],
      ),
    );
  }
}
