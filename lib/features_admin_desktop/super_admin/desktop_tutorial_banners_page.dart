import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/core/utils/supported_countries.dart';
import 'package:arena/core/utils/youtube_url.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/tutorial_video.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/tutorial_video_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_totp_gate.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/payment_operator_slug.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Langues supportées par l'app (fr/en/es/pt) + « Toutes langues » (null).
const Map<String, String> _kVideoLocales = {
  'fr': '🇫🇷 Français',
  'en': '🇬🇧 English',
  'es': '🇪🇸 Español',
  'pt': '🇵🇹 Português',
};

/// Super-admin · Bannières tutoriel (desktop) — gestion CRUD des bannières
/// de prise en main, équivalent Fluent UI de l'écran mobile
/// `SuperAdminTutorialVideo`.
///
/// Plusieurs bannières peuvent être actives, chacune ciblant une page
/// (Accueil / Compétitions / Profil / Messagerie) ou toutes (Toutes les
/// pages). La fenêtre d'affichage par nouvel utilisateur (jours) est gérée
/// par bannière. Toutes les mutations exigent un step-up TOTP
/// ([showDesktopTotpGate]) + un audit log.
///
/// Réutilise [allTutorialBannersProvider], [tutorialVideoRepositoryProvider]
/// et [adminAuditLogRepositoryProvider] (mêmes providers que le mobile).
class DesktopTutorialBannersPage extends ConsumerWidget {
  const DesktopTutorialBannersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bannersAsync = ref.watch(allTutorialBannersProvider);

    return DeskPage(
      title: 'BANNIÈRES TUTO',
      actions: [
        DeskButton(
          label: 'Ajouter une bannière',
          icon: FluentIcons.add,
          onPressed: () => _openForm(context, ref, existing: null),
        ),
      ],
      child: bannersAsync.when(
        loading: () => const Center(child: ProgressRing()),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(24),
          child: InfoBar(
            title: const Text('Erreur de chargement'),
            content: Text('$e'),
            severity: InfoBarSeverity.error,
          ),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const DeskEmpty(
              icon: FluentIcons.video,
              message: 'Aucune bannière. Cliquez sur « Ajouter une bannière » '
                  'pour en créer une.',
            );
          }
          return DeskGridList(
            minTile: 250,
            maxCols: 3,
            itemCount: list.length,
            itemBuilder: (_, i) => _BannerCard(banner: list[i]),
          );
        },
      ),
    );
  }
}

Future<void> _openForm(
  BuildContext context,
  WidgetRef ref, {
  required TutorialVideo? existing,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _BannerFormDialog(existing: existing),
  );
}

/// Ligne de contexte sous une vidéo : jeu (salle / intro de rôle), pays (tuto
/// paiement) ou durée d'affichage (bannières de page).
String _bannerContextLabel(TutorialVideo v) {
  if (v.targetPage.needsGame) {
    final side = v.targetPage.needsRoleSide
        ? ' · ${v.roleSide == MatchRoleSide.away.wire ? MatchRoleSide.away.labelFr : MatchRoleSide.home.labelFr}'
        : '';
    return '🎮 ${v.gameType?.label ?? '—'}$side';
  }
  if (v.targetPage.needsCountry) {
    final c =
        kSupportedCountries.where((e) => e.code == v.countryCode).firstOrNull;
    final country =
        c == null ? (v.countryCode ?? '—') : '${c.flag} ${c.name}';
    final op = v.operatorCode == null
        ? 'tous opérateurs'
        : operatorReadableFromCode(v.operatorCode!);
    return '🌍 $country · 📶 $op';
  }
  return '${v.displayDays} jour${v.displayDays > 1 ? 's' : ''}';
}

/// Carte récapitulative d'une bannière dans la liste admin desktop.
class _BannerCard extends ConsumerWidget {
  const _BannerCard({required this.banner});

  final TutorialVideo banner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = banner.isActive;
    const accent = _on;

    return DeskCard(
      fill: false,
      accent: active ? accent : null,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 200,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ArenaVisual(asset: _visual, veil: ArenaVeil.bottom),
                ),
                const Center(
                  child: Icon(
                    FluentIcons.play_solid,
                    size: 44,
                    color: ArenaColors.bone,
                  ),
                ),
                Positioned(
                  top: 18,
                  left: 18,
                  child: DeskBadge(
                    active ? 'ACTIVE' : 'INACTIVE',
                    color: active ? accent : ArenaColors.silver,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DeskName(banner.title, size: 32, maxLines: 2),
                  const SizedBox(height: ArenaSpacing.sm),
                  Text(
                    '${banner.targetPage.labelFr}  ·  ${_bannerContextLabel(banner)}',
                    style: deskBody.copyWith(fontSize: 13),
                  ),
                  Text(
                    banner.videoUrl,
                    style: ArenaText.monoSmall.copyWith(fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Spacer(),
                  const SizedBox(height: ArenaSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: DeskButton(
                          label: 'Modifier',
                          solid: false,
                          color: ArenaColors.silver,
                          expand: true,
                          onPressed: () =>
                              _openForm(context, ref, existing: banner),
                        ),
                      ),
                      const SizedBox(width: ArenaSpacing.sm),
                      Expanded(
                        child: DeskButton(
                          label: active ? 'Désactiver' : 'Activer',
                          solid: !active,
                          color: active ? ArenaColors.silver : _on,
                          expand: true,
                          onPressed: () => _toggleActive(context, ref, banner),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: ArenaSpacing.xs),
                  Center(
                    child: HyperlinkButton(
                      onPressed: () => _delete(context, ref, banner),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'Supprimer',
                          style: ArenaText.h3.copyWith(
                            color: deskLight(ArenaColors.neonRed),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const Color _on = ArenaColors.statusOk;

  /// Illustration : le jeu ciblé, le paiement, sinon l'ambiance générale.
  String get _visual {
    final game = banner.gameType;
    if (banner.targetPage.needsGame && game != null) {
      return deskGameVisual(game);
    }
    return banner.targetPage.needsCountry
        ? ArenaVisuals.winnings
        : ArenaVisuals.hero;
  }

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    TutorialVideo banner,
  ) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final next = !banner.isActive;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: next
          ? 'Activer la bannière tutoriel « ${banner.title} »'
          : 'Désactiver la bannière tutoriel « ${banner.title} »',
    );
    if (!totpOk || !context.mounted) return;
    try {
      await ref
          .read(tutorialVideoRepositoryProvider)
          .setActive(banner.id, next);
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action:
            next ? 'tutorial_video_activated' : 'tutorial_video_deactivated',
        targetType: 'tutorial_video',
        targetId: banner.id,
        beforeState: {'is_active': banner.isActive},
        afterState: {'is_active': next},
      );
      if (!context.mounted) return;
      await _showResult(
        context,
        next ? 'Bannière activée.' : 'Bannière désactivée.',
        isError: false,
      );
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    TutorialVideo banner,
  ) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        title: const Text('Supprimer la bannière ?'),
        content: Text(
          'La bannière « ${banner.title} » sera supprimée définitivement. '
          'Cette action est irréversible.',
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
    if (confirm != true || !context.mounted) return;

    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Supprimer la bannière tutoriel « ${banner.title} »',
    );
    if (!totpOk || !context.mounted) return;
    try {
      await ref.read(tutorialVideoRepositoryProvider).deleteBanner(banner.id);
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'tutorial_video_deleted',
        targetType: 'tutorial_video',
        targetId: banner.id,
        beforeState: {
          'title': banner.title,
          'video_url': banner.videoUrl,
          'target_page': banner.targetPage.wire,
          'display_days': banner.displayDays,
          'is_active': banner.isActive,
          'game': banner.game,
          'country_code': banner.countryCode,
        },
      );
      if (!context.mounted) return;
      await _showResult(context, 'Bannière supprimée.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }
}

/// Formulaire en [ContentDialog] pour créer / modifier une bannière.
class _BannerFormDialog extends ConsumerStatefulWidget {
  const _BannerFormDialog({required this.existing});

  final TutorialVideo? existing;

  @override
  ConsumerState<_BannerFormDialog> createState() => _BannerFormDialogState();
}

class _BannerFormDialogState extends ConsumerState<_BannerFormDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _daysCtrl;
  late TutorialPage _page;
  GameType? _game;
  String? _country;
  MatchRoleSide? _roleSide;
  String? _locale;
  // Opérateur du tuto paiement (optionnel) — libellé libre → slug à la sauvegarde.
  late final TextEditingController _operatorCtrl;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  /// Slug d'opérateur saisi (MAJUSCULE), ou `null` si le champ est vide.
  String? get _operatorSlug {
    final raw = _operatorCtrl.text.trim();
    return raw.isEmpty ? null : operatorSlugForLabel(raw);
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _urlCtrl = TextEditingController(text: e?.videoUrl ?? '');
    _daysCtrl = TextEditingController(text: (e?.displayDays ?? 7).toString());
    _page = e?.targetPage ?? TutorialPage.home;
    _game = e?.gameType;
    _country = e?.countryCode;
    _roleSide = _sideFromWire(e?.roleSide);
    _locale = e?.locale;
    _operatorCtrl = TextEditingController(
      text: e?.operatorCode == null
          ? ''
          : operatorReadableFromCode(e!.operatorCode!),
    );
  }

  static MatchRoleSide? _sideFromWire(String? wire) {
    if (wire == null) return null;
    for (final s in MatchRoleSide.values) {
      if (s.wire == wire) return s;
    }
    return null;
  }

  /// Change de cible et réinitialise les discriminants devenus hors-sujet, pour
  /// ne jamais soumettre un couple incohérent (le CHECK DB le refuserait).
  void _onPageChanged(TutorialPage p) {
    setState(() {
      _page = p;
      if (!p.needsGame) _game = null;
      if (!p.needsCountry) _country = null;
      if (!p.needsRoleSide) _roleSide = null;
      if (!p.supportsOperator) _operatorCtrl.clear();
      if (p.needsGame && !gamesForTutorialPage(p).contains(_game)) _game = null;
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _urlCtrl.dispose();
    _daysCtrl.dispose();
    _operatorCtrl.dispose();
    super.dispose();
  }

  String get _title => _titleCtrl.text.trim();
  String get _url => _urlCtrl.text.trim();

  int? get _displayDays {
    final n = int.tryParse(_daysCtrl.text.trim());
    if (n == null || n < 1 || n > 365) return null;
    return n;
  }

  /// Cibles IN-APP → lien YouTube exploitable exigé ; bannières de page →
  /// simple URL http(s) (ouverture externe).
  bool get _urlValid {
    if (_page.isInApp) return isPlayableYoutubeUrl(_url);
    final uri = Uri.tryParse(_url);
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  /// Discriminant(s) requis présent(s) selon la cible. L'intro de rôle exige À
  /// LA FOIS un jeu ET un côté (Domicile/Extérieur).
  bool get _contextValid {
    if (_page.needsGame && _game == null) return false;
    if (_page.needsCountry && _country == null) return false;
    if (_page.needsRoleSide && _roleSide == null) return false;
    if (!_page.needsGame && !_page.needsCountry) return _displayDays != null;
    return true;
  }

  bool get _canSave =>
      !_saving &&
      _title.isNotEmpty &&
      _url.isNotEmpty &&
      _urlValid &&
      _contextValid;

  Future<void> _save() async {
    if (!_canSave) return;
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: _isEdit
          ? 'Modifier la bannière tutoriel « $_title »'
          : 'Créer une bannière tutoriel « $_title »',
    );
    if (!totpOk || !mounted) return;

    setState(() => _saving = true);
    // Les cibles contextuelles n'utilisent pas la fenêtre d'affichage.
    final days = _displayDays ?? 7;
    final gameWire = _page.needsGame ? _game?.value : null;
    final country = _page.needsCountry ? _country : null;
    final roleSide = _page.needsRoleSide ? _roleSide?.wire : null;
    final operatorCode = _page.supportsOperator ? _operatorSlug : null;
    final repo = ref.read(tutorialVideoRepositoryProvider);
    final audit = ref.read(adminAuditLogRepositoryProvider);
    try {
      if (_isEdit) {
        final before = widget.existing!;
        await repo.updateBanner(
          id: before.id,
          title: _title,
          videoUrl: _url,
          targetPage: _page,
          displayDays: days,
          isActive: before.isActive,
          game: gameWire,
          countryCode: country,
          roleSide: roleSide,
          operatorCode: operatorCode,
          locale: _locale,
          updatedBy: adminId,
        );
        await audit.record(
          adminId: adminId,
          action: 'tutorial_video_updated',
          targetType: 'tutorial_video',
          targetId: before.id,
          beforeState: {
            'title': before.title,
            'video_url': before.videoUrl,
            'target_page': before.targetPage.wire,
            'display_days': before.displayDays,
            'game': before.game,
            'country_code': before.countryCode,
            'role_side': before.roleSide,
            'operator_code': before.operatorCode,
          },
          afterState: {
            'title': _title,
            'video_url': _url,
            'target_page': _page.wire,
            'display_days': days,
            'game': gameWire,
            'country_code': country,
            'role_side': roleSide,
            'operator_code': operatorCode,
          },
        );
      } else {
        await repo.createBanner(
          title: _title,
          videoUrl: _url,
          targetPage: _page,
          displayDays: days,
          game: gameWire,
          countryCode: country,
          roleSide: roleSide,
          operatorCode: operatorCode,
          locale: _locale,
          updatedBy: adminId,
        );
        await audit.record(
          adminId: adminId,
          action: 'tutorial_video_created',
          targetType: 'tutorial_video',
          afterState: {
            'title': _title,
            'video_url': _url,
            'target_page': _page.wire,
            'display_days': days,
            'game': gameWire,
            'country_code': country,
            'role_side': roleSide,
            'operator_code': operatorCode,
          },
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      await _showResult(
        context,
        _isEdit ? 'Bannière modifiée.' : 'Bannière créée.',
        isError: false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showUrlError = _url.isNotEmpty && !_urlValid;
    final showDaysError =
        _daysCtrl.text.trim().isNotEmpty && _displayDays == null;

    return ContentDialog(
          style: deskDialogStyle,
      constraints: const BoxConstraints(maxWidth: 520),
      title: Text(
        _isEdit ? 'MODIFIER LA BANNIÈRE' : 'NOUVELLE BANNIÈRE',
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InfoLabel(
              label: 'Titre',
              child: TextBox(
                padding: kDesktopFieldPadding,
                decoration: kDesktopFieldDecoration,
                foregroundDecoration: kDesktopFieldBorder,
                controller: _titleCtrl,
                placeholder: 'Ex. Comment créer ta première compétition',
                autofocus: true,
                enabled: !_saving,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 16),
            InfoLabel(
              label: 'Lien vidéo',
              child: TextBox(
                padding: kDesktopFieldPadding,
                decoration: kDesktopFieldDecoration,
                foregroundDecoration: kDesktopFieldBorder,
                controller: _urlCtrl,
                placeholder: 'https://youtu.be/…',
                enabled: !_saving,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _page.isInApp
                  ? "Lien YouTube lu DANS l'app (youtu.be / watch?v=…)."
                  : 'Lien http/https ouvert dans le navigateur externe.',
              style: ArenaText.bodyMuted,
            ),
            if (showUrlError) ...[
              const SizedBox(height: 8),
              InfoBar(
                title: const Text('Lien invalide'),
                content: Text(
                  _page.isInApp
                      ? 'Lien YouTube invalide — la vidéo ne se lira pas '
                          "dans l'app."
                      : 'Utilisez une URL http(s) complète.',
                ),
                severity: InfoBarSeverity.warning,
              ),
            ],
            const SizedBox(height: 16),
            InfoLabel(
              label: 'Cible',
              child: ComboBox<TutorialPage>(
                value: _page,
                isExpanded: true,
                items: [
                  for (final p in TutorialPage.values)
                    ComboBoxItem(value: p, child: Text(p.labelFr)),
                ],
                onChanged: _saving
                    ? null
                    : (p) => p == null ? null : _onPageChanged(p),
              ),
            ),
            const SizedBox(height: 16),
            // Discriminant contextuel : jeu, pays, ou fenêtre d'affichage.
            if (_page.needsGame)
              InfoLabel(
                label: 'Jeu',
                child: ComboBox<GameType>(
                  value: _game,
                  isExpanded: true,
                  placeholder: const Text('Choisir un jeu'),
                  items: [
                    for (final g in gamesForTutorialPage(_page))
                      ComboBoxItem(value: g, child: Text(g.label)),
                  ],
                  onChanged: _saving
                      ? null
                      : (g) => g == null ? null : setState(() => _game = g),
                ),
              )
            else if (_page.needsCountry) ...[
              InfoLabel(
                label: 'Pays',
                child: ComboBox<String>(
                  value: _country,
                  isExpanded: true,
                  placeholder: const Text('Choisir un pays'),
                  items: [
                    for (final c in kSupportedCountries)
                      ComboBoxItem(
                        value: c.code,
                        child: Text('${c.flag}  ${c.name}'),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (c) => c == null ? null : setState(() => _country = c),
                ),
              ),
              if (_page.supportsOperator) ...[
                const SizedBox(height: 16),
                InfoLabel(
                  label: 'Opérateur (optionnel)',
                  child: TextBox(
                    padding: kDesktopFieldPadding,
                    decoration: kDesktopFieldDecoration,
                    foregroundDecoration: kDesktopFieldBorder,
                    controller: _operatorCtrl,
                    placeholder: 'Orange Money, MTN MoMo, Wave…',
                    enabled: !_saving,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Laisse vide pour une vidéo valable pour TOUS les opérateurs '
                  'du pays. Renseigne un opérateur pour une vidéo qui ne '
                  'concerne que lui.',
                  style: ArenaText.bodyMuted,
                ),
              ],
            ] else ...[
              InfoLabel(
                label: "Durée d'affichage pour les nouveaux (jours)",
                child: TextBox(
                  padding: kDesktopFieldPadding,
                  decoration: kDesktopFieldDecoration,
                  foregroundDecoration: kDesktopFieldBorder,
                  controller: _daysCtrl,
                  placeholder: '7',
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "La bannière s'affiche à chaque nouvel utilisateur pendant ce "
                'nombre de jours après sa 1re impression (1 à 365), puis '
                'disparaît.',
                style: ArenaText.bodyMuted,
              ),
              if (showDaysError) ...[
                const SizedBox(height: 8),
                const InfoBar(
                  title: Text('Durée invalide'),
                  content: Text('Entrez un nombre entre 1 et 365.'),
                  severity: InfoBarSeverity.warning,
                ),
              ],
            ],
            // Intro de rôle : EN PLUS du jeu, choisir le côté (Domicile et
            // Extérieur ont chacun leur vidéo).
            if (_page.needsRoleSide) ...[
              const SizedBox(height: 16),
              InfoLabel(
                label: 'Côté (Domicile / Extérieur)',
                child: ComboBox<MatchRoleSide>(
                  value: _roleSide,
                  isExpanded: true,
                  placeholder: const Text('Choisir un côté'),
                  items: [
                    for (final s in MatchRoleSide.values)
                      ComboBoxItem(value: s, child: Text(s.labelFr)),
                  ],
                  onChanged: _saving
                      ? null
                      : (s) => s == null ? null : setState(() => _roleSide = s),
                ),
              ),
            ],
            const SizedBox(height: 16),
            InfoLabel(
              label: 'Langue (optionnel)',
              child: ComboBox<String?>(
                value: _locale,
                isExpanded: true,
                placeholder: const Text('🌐 Toutes langues'),
                items: [
                  const ComboBoxItem(child: Text('🌐 Toutes langues')),
                  for (final e in _kVideoLocales.entries)
                    ComboBoxItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: _saving ? null : (l) => setState(() => _locale = l),
              ),
            ),
          ],
        ),
      ),
      actions: [
        Button(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _canSave ? _save : null,
          child: _saving
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: ProgressRing(strokeWidth: 2.5),
                )
              : Text(_isEdit ? 'Enregistrer' : 'Créer la bannière'),
        ),
      ],
    );
  }
}

Future<void> _showResult(
  BuildContext context,
  String message, {
  required bool isError,
}) async {
  await displayInfoBar(
    context,
    builder: (ctx, close) => InfoBar(
      title: Text(isError ? 'Échec' : 'Succès'),
      content: Text(message),
      severity: isError ? InfoBarSeverity.error : InfoBarSeverity.success,
      onClose: close,
    ),
  );
}
