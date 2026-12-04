import 'package:arena/core/services/network_status_service.dart';
import 'package:arena/core/services/realtime_resume_service.dart';
import 'package:arena/core/services/sync_queue_service.dart';
import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:arena/core/utils/platform_info.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/app_update_repository.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/game_interests_dialog.dart';
import 'package:arena/features_shared/widgets/miui_optimization_dialog.dart';
import 'package:arena/features_shared/widgets/offline_banner.dart';
import 'package:arena/features_user/chat/messages_inbox_page.dart';
import 'package:arena/features_user/competitions/competitions_list_page.dart';
import 'package:arena/features_user/home/home_page.dart';
import 'package:arena/features_user/home/update_available_dialog.dart';
import 'package:arena/features_user/home/whatsapp_group_dialog.dart';
import 'package:arena/features_user/profile/player_profile_page.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Demande de bascule d'onglet depuis ailleurs dans l'app (ex. le CTA
/// « Parcourir les tournois » de l'empty state de la home). `null` = pas de
/// demande en attente ; [MainLayout] la consomme puis la remet à `null`.
/// Index : 0 Accueil · 1 Compétitions · 2 Chat · 3 Profil.
final mainTabRequestProvider = StateProvider<int?>((_) => null);

/// Root scaffold of the User app once authenticated.
///
/// Holds 4 tabs: Home, Compétitions, Chat, Profil. Tabs 2-4 are
/// placeholders awaiting their respective phases (4, 6, 9). Uses an
/// `IndexedStack` so each tab keeps its own scroll/state when the user
/// switches away and comes back.
class MainLayout extends ConsumerStatefulWidget {
  const MainLayout({super.key});

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> {
  int _currentIndex = 0;
  DateTime? _lastBackPressedAt;
  bool _updateChecked = false;
  bool _surveyPrompted = false;

  static const _pages = <Widget>[
    HomePage(),
    CompetitionsListPage(),
    MessagesInboxBody(),
    PlayerProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Cas « profil déjà chargé à l'arrivée » (relancement de l'app). Le cas
      // « profil hydraté quelques ms après » (fin d'inscription) est couvert
      // par l'écoute de `currentProfileProvider` dans build().
      _maybePromptSurvey();
      _maybePromptUpdate();
    });
  }

  /// Affiche le sondage « jeux d'intérêt » OBLIGATOIRE une fois le compte
  /// ENTIÈREMENT créé : on n'atteint MainLayout (`/`) qu'après onboarding +
  /// auth + acceptation CGU (cf. redirect du router). Déclenché dès que le
  /// profil est chargé avec `game_interests` NULL (jamais répondu) — robuste
  /// au trou de timing juste après l'inscription, où `currentProfileProvider`
  /// peut encore être en `AsyncLoading`. `_surveyPrompted` garantit un seul
  /// affichage par session.
  ///
  /// Enchaîne ensuite l'étape OBLIGATOIRE « groupe WhatsApp » (tous les
  /// utilisateurs, dès que le super-admin a configuré un groupe) : après le
  /// sondage s'il vient d'être rempli, directement sinon.
  Future<void> _maybePromptSurvey() async {
    if (_surveyPrompted) return;
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;
    _surveyPrompted = true;
    if (!profile.hasAnsweredGameInterests && mounted) {
      await maybePromptGameInterests(context, ref);
    }
    if (mounted) await maybePromptWhatsAppGroup(context, ref);
  }

  /// Best-effort : propose une mise à jour si une version plus récente est
  /// publiée. Toute erreur (réseau, plateforme non Android) est silencieuse.
  Future<void> _maybePromptUpdate() async {
    if (_updateChecked || !isAndroidPlatform) return;
    _updateChecked = true;
    try {
      final status = await ref.read(updateStatusProvider.future);
      if (status != null && mounted) {
        await UpdateAvailableDialog.show(context, status);
      }
    } catch (_) {/* non bloquant */}
    // Après l'éventuelle MAJ : guide « garder Arena actif en arrière-plan » une
    // seule fois (exemption batterie universelle + réglages Xiaomi). Empêche
    // l'OS de tuer le processus/enregistrement. No-op si déjà exemptée (hors
    // Xiaomi) ou déjà vu.
    if (mounted) {
      await maybePromptBackgroundReliability(context, ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Anchore les services session — `realtimeResumeServiceProvider`
    // invalide les StreamProvider Supabase au foreground resume ;
    // `networkStatusServiceProvider` ecoute connectivity_plus pour le
    // banner offline ; `syncQueueServiceProvider` attache l'auto-flush
    // au retour online. Les 3 sont keep-alive (singleton session).
    ref
      ..watch(realtimeResumeServiceProvider)
      ..watch(networkStatusServiceProvider)
      ..watch(syncQueueServiceProvider)
      // Bascule d'onglet demandée ailleurs (ex. CTA empty state home).
      ..listen<int?>(mainTabRequestProvider, (_, next) {
        if (next == null) return;
        setState(() => _currentIndex = next);
        ref.read(mainTabRequestProvider.notifier).state = null;
      })
      // Sondage jeux : dès que le profil s'hydrate (typiquement juste après la
      // création du compte), on tente l'affichage. `_maybePromptSurvey` est
      // idempotent (garde `_surveyPrompted`).
      ..listen<AsyncValue<Profile?>>(currentProfileProvider, (_, next) {
        if (next.valueOrNull != null) _maybePromptSurvey();
      });
    return PopScope(
      // On gere le back system manuellement :
      //  - sur un tab non-home  -> revient sur Home
      //  - sur Home             -> double-tap dans <2s pour quitter
      canPop: false,
      onPopInvokedWithResult: _handleSystemBack,
      child: ArenaStage(
        asset: _stages[_currentIndex].$1,
        accent: _stages[_currentIndex].$2,
        imageHeight: _stages[_currentIndex].$3,
        alignment: _stages[_currentIndex].$4,
        child: Scaffold(
        backgroundColor: ArenaColors.void_.withValues(alpha: 0),
        appBar: ArenaAppBar(
          title: _titleForIndex(context, _currentIndex),
          actions: [
            if (_currentIndex == 2) const InboxComposeAction(),
          ],
        ),
        // Banner offline tout en haut du body — n'occupe d'espace que
        // quand le reseau est down (AnimatedSize collapse a height 0).
        body: Column(
          children: [
            const OfflineBanner(),
            Expanded(
              child: ArenaSwitchIn(
                value: _currentIndex,
                child: IndexedStack(index: _currentIndex, children: [
                  for (var i = 0; i < _pages.length; i++)
                    // Un onglet caché ne s'anime pas.
                    TickerMode(
                      enabled: i == _currentIndex,
                      child: _pages[i],
                    ),
                ]),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _GlowingNavBar(
          currentIndex: _currentIndex,
          onChanged: (i) => setState(() => _currentIndex = i),
        ),
      ),
      ),
    );
  }

  /// Décor de chaque onglet : visuel, teinte, hauteur, cadrage.
  static const _stages = [
    (ArenaVisuals.hero, ArenaColors.signalBlue, 0.56, Alignment(0, -0.2)),
    (ArenaVisuals.live, ArenaColors.neonRed, 0.42, Alignment.center),
    (ArenaVisuals.duel, kStageViolet, 0.32, Alignment.center),
    (ArenaVisuals.podium, ArenaColors.tierGoldWarm, 0.6, Alignment.center),
  ];

  void _handleSystemBack(bool didPop, Object? _) {
    if (didPop) return;
    if (_currentIndex != 0) {
      setState(() => _currentIndex = 0);
      return;
    }
    final now = DateTime.now();
    final last = _lastBackPressedAt;
    if (last == null || now.difference(last).inSeconds >= 2) {
      _lastBackPressedAt = now;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.mainLayoutExitConfirm),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    SystemNavigator.pop();
  }

  String _titleForIndex(BuildContext context, int i) {
    final l10n = AppLocalizations.of(context);
    return switch (i) {
      0 => l10n.mainLayoutTitleHome,
      1 => l10n.mainLayoutTitleCompetitions,
      2 => l10n.mainLayoutTitleMessages,
      3 => l10n.mainLayoutTitleProfile,
      _ => 'ARENA',
    };
  }
}

class _GlowingNavBar extends StatelessWidget {
  const _GlowingNavBar({
    required this.currentIndex,
    required this.onChanged,
  });

  final int currentIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final l10n = AppLocalizations.of(context);

    final items = [
      (Icons.home_outlined, Icons.home, l10n.mainLayoutNavHome),
      (
        Icons.sports_esports_outlined,
        Icons.sports_esports,
        l10n.mainLayoutNavCompetitions,
      ),
      (Icons.chat_bubble_outline, Icons.chat_bubble, l10n.mainLayoutNavChat),
      (Icons.person_outline, Icons.person, l10n.mainLayoutNavProfile),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ArenaSpacing.lg,
          ArenaSpacing.xs,
          ArenaSpacing.lg,
          ArenaSpacing.sm,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: ArenaUltra.glass,
            borderRadius: BorderRadius.circular(32),
            boxShadow: ArenaUltra.relief,
          ),
          child: CustomPaint(
            foregroundPainter: const ArenaEdgePainter(
              gradient: ArenaUltra.glassEdge,
              radius: 32,
            ),
            child: SizedBox(
              height: 64,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Stack(
                  children: [
                    // Pilule active qui glisse d'un onglet à l'autre.
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      alignment: Alignment(
                        -1 + 2 * currentIndex / (items.length - 1),
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / items.length,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(26),
                            gradient: ArenaUltra.button(primary),
                            boxShadow: ArenaUltra.glow(primary),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                    Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: _NavPill(
                          icon: i == currentIndex ? items[i].$2 : items[i].$1,
                          label: items[i].$3,
                          selected: i == currentIndex,
                          onTap: () => onChanged(i),
                        ),
                      ),
                  ],
                ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Onglet de la barre flottante : icône et libellé, plein si actif.
class _NavPill extends StatelessWidget {
  const _NavPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: Tooltip(
          message: label,
          child: ArenaPress(
            scale: 0.9,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(26),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedScale(
                          scale: selected ? 1.14 : 1,
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutBack,
                          child: Icon(
                          icon,
                          size: 22,
                          color: selected
                              ? ArenaColors.bone
                              : ArenaColors.textMuted,
                        ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          style: ArenaText.navLabel.copyWith(
                            color: selected
                                ? ArenaColors.bone
                                : ArenaColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
