import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/admin/admin_recordings_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

/// Écran desktop admin « Enregistrements » : consultation des captures
/// anti-triche (natif + LiveKit) hors litige, avec filtre compétition/joueur.
/// Rétention 1 jour ⇒ petit jeu de données ; filtre client-side.
class DesktopRecordingsPage extends ConsumerStatefulWidget {
  const DesktopRecordingsPage({super.key});

  @override
  ConsumerState<DesktopRecordingsPage> createState() =>
      _DesktopRecordingsPageState();
}

class _DesktopRecordingsPageState extends ConsumerState<DesktopRecordingsPage> {
  String _query = '';
  bool _opening = false;

  Future<void> _open(AdminRecording rec) async {
    final path = rec.objectPath;
    if (path == null) {
      _info('Enregistrement indisponible (purgé).', InfoBarSeverity.warning);
      return;
    }
    setState(() => _opening = true);
    try {
      final url =
          await ref.read(adminRecordingsRepositoryProvider).signedUrl(path);
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _info("Impossible d'ouvrir la vidéo.", InfoBarSeverity.error);
      }
    } catch (e) {
      _info(arenaErrorMessage(e), InfoBarSeverity.error);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _info(String msg, InfoBarSeverity sev) {
    if (!mounted) return;
    displayInfoBar(
      context,
      builder: (_, close) => InfoBar(
        title: Text(msg),
        severity: sev,
        onClose: close,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recordings = ref.watch(adminRecordingsProvider);

    return DeskPage(
      title: 'Enregistrements anti-triche',
      actions: [
        DeskRefresh(
          tooltip: 'Rafraîchir',
          onPressed: () => ref.invalidate(adminRecordingsProvider),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: TextBox(
              padding: kDesktopFieldPadding,
              decoration: kDesktopFieldDecoration,
              foregroundDecoration: kDesktopFieldBorder,
              placeholder: 'Filtrer par compétition, pays ou joueur…',
              prefix: const DesktopFieldIcon(FluentIcons.search),
              onChanged: (v) =>
                  setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          if (_opening) const ProgressBar(),
          Expanded(
            child: recordings.when(
              loading: () => const Center(child: ProgressRing()),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: InfoBar(
                  title: const Text('Erreur'),
                  content: Text(arenaErrorMessage(e)),
                  severity: InfoBarSeverity.error,
                ),
              ),
              data: (all) {
                final list = _query.isEmpty
                    ? all
                    : all
                        .where((r) => r.searchHaystack.contains(_query))
                        .toList(growable: false);
                if (list.isEmpty) {
                  return DeskEmpty(
                    icon: FluentIcons.video,
                    message: all.isEmpty
                        ? 'Aucun enregistrement récent.'
                        : 'Aucun résultat pour « $_query ».',
                  );
                }
                return DeskGridList(
                  minTile: 250,
                  maxCols: 3,
                  itemCount: list.length,
                  itemBuilder: (_, i) =>
                      _RecordingCard(rec: list[i], onOpen: () => _open(list[i])),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordingCard extends StatelessWidget {
  const _RecordingCard({required this.rec, required this.onOpen});

  final AdminRecording rec;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final started = rec.startedAt;
    final when = started == null
        ? '—'
        : DateFormat('d MMM HH:mm', 'fr').format(started);
    final names = [
      if (rec.playerUsername != null) rec.playerUsername!,
      if (rec.opponentUsername != null) rec.opponentUsername!,
    ];
    final accent = rec.hasOpenDispute ? ArenaColors.warning : null;

    return DeskCard(
      fill: false,
      accent: accent,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 190,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: ArenaVisual(
                    asset: ArenaVisuals.duel,
                    veil: ArenaVeil.bottom,
                  ),
                ),
                const Center(
                  child: Icon(
                    FluentIcons.play_solid,
                    size: 44,
                    color: ArenaColors.bone,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(ArenaSpacing.lg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: ArenaSpacing.sm,
                          runSpacing: ArenaSpacing.sm,
                          children: [
                            DeskTag(rec.isLiveKit ? 'LiveKit' : 'Natif'),
                            if (rec.countryCode != null &&
                                rec.countryCode!.isNotEmpty)
                              DeskTag(rec.countryCode!),
                          ],
                        ),
                      ),
                      if (accent != null) DeskBadge('LITIGE', color: accent),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DeskName(
                    names.isEmpty ? 'Joueur ?' : names.join('\nvs '),
                    size: 34,
                    maxLines: 4,
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  Text(
                    rec.competitionName ?? 'Compétition ?',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: deskBody,
                  ),
                  Text(when, style: ArenaText.mono),
                  const Spacer(),
                  const SizedBox(height: ArenaSpacing.lg),
                  DeskButton(
                    label: 'Ouvrir',
                    icon: FluentIcons.open_in_new_window,
                    large: true,
                    expand: true,
                    onPressed: onOpen,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
