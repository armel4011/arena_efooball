import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/admin/admin_recordings_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

/// Écran admin « Enregistrements » : consultation directe des captures
/// anti-triche (recorder natif + LiveKit), indépendamment d'un litige.
///
/// La rétention est de 1 jour (sauf litige ouvert) — le jeu de données reste
/// donc petit ; on liste tout et on filtre côté client par compétition/joueur.
/// Un tap signe l'URL (1h) et ouvre la vidéo dans le lecteur externe.
class AdminRecordingsPage extends ConsumerStatefulWidget {
  const AdminRecordingsPage({super.key});

  @override
  ConsumerState<AdminRecordingsPage> createState() =>
      _AdminRecordingsPageState();
}

class _AdminRecordingsPageState extends ConsumerState<AdminRecordingsPage> {
  String _query = '';
  bool _opening = false;

  Future<void> _open(AdminRecording rec) async {
    final path = rec.objectPath;
    final messenger = ScaffoldMessenger.of(context);
    if (path == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enregistrement indisponible (purgé).')),
      );
      return;
    }
    setState(() => _opening = true);
    try {
      final url =
          await ref.read(adminRecordingsRepositoryProvider).signedUrl(path);
      final uri = Uri.tryParse(url);
      var ok = false;
      if (uri != null) {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      if (!ok && mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text("Impossible d'ouvrir la vidéo.")),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(arenaErrorMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recordings = ref.watch(adminRecordingsProvider);

    return Scaffold(
      appBar: const ArenaAppBar(title: 'ENREGISTREMENTS'),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ArenaSpacing.lg,
                  ArenaSpacing.lg,
                  ArenaSpacing.lg,
                  ArenaSpacing.sm,
                ),
                child: TextField(
                  style: ArenaText.body.copyWith(color: ArenaColors.bone),
                  onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'Filtrer par compétition, pays ou joueur…',
                    prefixIcon:
                        Icon(Icons.search, color: ArenaColors.silver),
                  ),
                ),
              ),
              if (_opening) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: recordings.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(ArenaSpacing.lg),
                      child: Text(
                        arenaErrorMessage(e),
                        textAlign: TextAlign.center,
                        style: ArenaText.body
                            .copyWith(color: ArenaColors.silver),
                      ),
                    ),
                  ),
                  data: (all) {
                    final list = _query.isEmpty
                        ? all
                        : all
                            .where((r) => r.searchHaystack.contains(_query))
                            .toList(growable: false);
                    if (list.isEmpty) {
                      return Center(
                        child: Text(
                          all.isEmpty
                              ? 'Aucun enregistrement récent.'
                              : 'Aucun résultat pour « $_query ».',
                          style: ArenaText.body
                              .copyWith(color: ArenaColors.silver),
                        ),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(adminRecordingsProvider),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(ArenaSpacing.lg),
                        itemCount: list.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: ArenaSpacing.md),
                        itemBuilder: (context, i) => _RecordingTile(
                          rec: list[i],
                          onTap: () => _open(list[i]),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordingTile extends StatelessWidget {
  const _RecordingTile({required this.rec, required this.onTap});

  final AdminRecording rec;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final started = rec.startedAt;
    final when = started == null
        ? '—'
        : DateFormat('d MMM HH:mm', 'fr').format(started);
    final players = [
      if (rec.playerUsername != null) rec.playerUsername!,
      if (rec.opponentUsername != null) rec.opponentUsername!,
    ].join(' vs ');

    return Semantics(
      button: true,
      child: ArenaSurface(
        accent: rec.hasOpenDispute ? ArenaColors.statusWarn : null,
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Stack(
          children: [
            const Positioned.fill(
              child: ArenaVisual(
                asset: ArenaVisuals.duel,
                veil: ArenaVeil.bottom, opaque: true,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: ArenaSpacing.sm,
                    runSpacing: ArenaSpacing.xs,
                    children: [
                      _Tag(rec.isLiveKit ? 'LiveKit' : 'Natif'),
                      if (rec.countryCode != null &&
                          rec.countryCode!.isNotEmpty)
                        _Tag(rec.countryCode!),
                      if (rec.hasOpenDispute)
                        const _Tag('LITIGE', color: ArenaColors.statusWarn),
                    ],
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  const Center(child: _PlayDisc()),
                  const SizedBox(height: ArenaSpacing.sm),
                  Text(
                    players.isEmpty ? 'Joueur ?' : players,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ArenaText.h1.copyWith(fontSize: 26),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          rec.competitionName ?? 'Compétition ?',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ArenaText.h3,
                        ),
                      ),
                      const SizedBox(width: ArenaSpacing.sm),
                      Text(
                        when,
                        style: ArenaText.mono,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Étiquette lisible posée sur le visuel.
class _Tag extends StatelessWidget {
  const _Tag(this.label, {this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: c == null ? ArenaUltra.glass : ArenaUltra.button(c),
        borderRadius: BorderRadius.circular(ArenaRadius.round),
        border: Border.all(color: ArenaColors.borderHi),
      ),
      child: Text(
        label.toUpperCase(),
        style: ArenaText.badge.copyWith(
          color: c == null ? ArenaColors.bone : ArenaColors.void_,
        ),
      ),
    );
  }
}

class _PlayDisc extends StatelessWidget {
  const _PlayDisc();

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: ArenaUltra.button(accent),
        boxShadow: ArenaUltra.glow(accent),
      ),
      child: const Icon(Icons.play_arrow, size: 34),
    );
  }
}
