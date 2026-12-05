import 'package:arena/core/router/admin_desktop_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/features_admin_desktop/notifications/desktop_notification_bell.dart';
import 'package:arena/features_admin_desktop/notifications/desktop_notification_service.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/shared/desktop_window_controls.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:window_manager/window_manager.dart';

/// Entrée du menu latéral desktop.
class _NavEntry {
  const _NavEntry({
    required this.route,
    required this.icon,
    required this.label,
    this.superAdminOnly = false,
    this.section,
  });

  final String route;
  final IconData icon;
  final String label;
  final bool superAdminOnly;

  /// Clé de section [kAdminSections] pour le gating par périmètre. `null`
  /// = destination toujours visible (dashboard / vue d'ensemble).
  final String? section;
}

const List<_NavEntry> _mainEntries = [
  _NavEntry(
    route: AdminDesktopRoutes.dashboard,
    icon: FluentIcons.view_dashboard,
    label: 'Tableau de bord',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.competitions,
    icon: FluentIcons.trophy2,
    label: 'Compétitions',
    section: 'competitions',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.matches,
    icon: FluentIcons.game,
    label: 'Matchs',
    section: 'matches',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.streams,
    icon: FluentIcons.video,
    label: 'Streams live',
    section: 'streams',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.payouts,
    icon: FluentIcons.money,
    label: 'Paiements',
    section: 'payouts',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.giftClaims,
    icon: FluentIcons.giftbox,
    label: 'Lots physiques',
    section: 'payouts',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.recordings,
    icon: FluentIcons.video,
    label: 'Enregistrements',
    section: 'recordings',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.auditLog,
    icon: FluentIcons.compliance_audit,
    label: "Journal d'audit",
    section: 'audit',
  ),
];

const List<_NavEntry> _superEntries = [
  _NavEntry(
    route: AdminDesktopRoutes.superDashboard,
    icon: FluentIcons.org,
    label: "Vue d'ensemble",
    superAdminOnly: true,
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superUsers,
    icon: FluentIcons.people,
    label: 'Utilisateurs',
    superAdminOnly: true,
    section: 'users',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superPaymentsValidation,
    icon: FluentIcons.receipt_check,
    label: 'Validation paiements',
    superAdminOnly: true,
    section: 'payments',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superPayouts,
    icon: FluentIcons.send,
    label: 'Versements',
    superAdminOnly: true,
    section: 'payouts',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superInvitations,
    icon: FluentIcons.add_friend,
    label: 'Invitations admin',
    superAdminOnly: true,
    section: 'invitations',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superRevenue,
    icon: FluentIcons.chart,
    label: 'Revenus',
    superAdminOnly: true,
    section: 'revenue',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superBroadcast,
    icon: FluentIcons.megaphone,
    label: 'Diffusion',
    superAdminOnly: true,
    section: 'broadcast',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superPromoBanner,
    icon: FluentIcons.photo2,
    label: 'Bannière promo',
    superAdminOnly: true,
    section: 'promo',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superReintegration,
    icon: FluentIcons.follow_user,
    label: 'Réintégrations',
    superAdminOnly: true,
    section: 'reintegration',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superSupport,
    icon: FluentIcons.chat,
    label: 'Support',
    superAdminOnly: true,
    section: 'support',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superAppUpdate,
    icon: FluentIcons.cloud_download,
    label: 'Mise à jour app',
    superAdminOnly: true,
    section: 'app_update',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superGames,
    icon: FluentIcons.game,
    label: 'Jeux',
    superAdminOnly: true,
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superFreeCredits,
    icon: FluentIcons.giftbox,
    label: 'Compétitions gratuites',
    superAdminOnly: true,
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superWhatsAppGroup,
    icon: FluentIcons.chat,
    label: 'Groupe WhatsApp',
    superAdminOnly: true,
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superTutorialBanners,
    icon: FluentIcons.video,
    label: 'Bannières tuto',
    superAdminOnly: true,
    section: 'tutorial',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superGameRules,
    icon: FluentIcons.bulleted_list,
    label: 'Règles par jeu',
    superAdminOnly: true,
    section: 'tutorial',
  ),
  _NavEntry(
    route: AdminDesktopRoutes.superAntiCheat,
    icon: FluentIcons.shield,
    label: 'Anti-triche',
    superAdminOnly: true,
    section: 'anticheat',
  ),
];

/// Coquille de navigation desktop — barre latérale Fluent (NavigationView)
/// entourant le contenu routé par GoRouter (ShellRoute).
///
/// La sélection du menu est dérivée de la route courante ; cliquer sur un
/// item fait un `context.go(...)`. Les sections super-admin n'apparaissent
/// que si le profil courant a le rôle `super_admin`.
class AdminDesktopShell extends ConsumerWidget {
  const AdminDesktopShell({
    required this.child,
    required this.currentPath,
    super.key,
  });

  static const double _paneWidth = 240;

  /// Contenu de la route active (injecté par le ShellRoute).
  final Widget child;

  /// Chemin de la route active (ex. `/competitions`).
  final String currentPath;

  /// Une destination sans `section` (dashboard / vue d'ensemble) reste
  /// toujours visible ; sinon on applique le périmètre de l'admin courant.
  static bool _entryVisible(_NavEntry e, Profile? profile) =>
      e.section == null || adminCanSection(profile, e.section!);

  List<_NavEntry> _visibleEntries({
    required bool isSuperAdmin,
    required Profile? profile,
  }) =>
      [
        ..._mainEntries,
        if (isSuperAdmin) ..._superEntries,
      ].where((e) => _entryVisible(e, profile)).toList();

  int? _selectedIndex(List<_NavEntry> entries) {
    // Correspondance par préfixe : `/competitions/xyz` sélectionne
    // l'item `/competitions`. Le dashboard (`/`) ne matche que lui-même.
    // Une correspondance exacte gagne (`/payouts/gifts` ≠ `/payouts`).
    final exact = entries.indexWhere((e) => e.route == currentPath);
    if (exact >= 0) return exact;
    for (var i = 0; i < entries.length; i++) {
      final route = entries[i].route;
      if (route == AdminDesktopRoutes.dashboard) {
        if (currentPath == route) return i;
        continue;
      }
      if (currentPath == route || currentPath.startsWith('$route/')) {
        return i;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final isSuperAdmin = profile?.isSuperAdmin ?? false;
    final entries =
        _visibleEntries(isSuperAdmin: isSuperAdmin, profile: profile);
    final selected = _selectedIndex(entries);

    // Active l'abonnement Realtime (paiements/litiges/messages/réintégrations)
    // dès que le shell est monté — sinon le provider ne s'instancierait qu'à
    // la première ouverture de la cloche.
    ref.watch(desktopNotificationsProvider);

    final visibleMain =
        _mainEntries.where((e) => _entryVisible(e, profile)).toList();
    final visibleSuper =
        _superEntries.where((e) => _entryVisible(e, profile)).toList();

    final items = <NavigationPaneItem>[
      ...visibleMain.map((e) => _paneItem(context, e)),
      if (isSuperAdmin && visibleSuper.isNotEmpty) ...[
        PaneItemSeparator(),
        // `PaneItemHeader` n'est jamais dessiné en mode étendu par
        // fluent_ui 4.15 : on passe par un adaptateur.
        PaneItemWidgetAdapter(
          applyPadding: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 2, 0, 6),
            child: Text(
              'SUPER ADMIN',
              style: ArenaText.monoSmall.copyWith(
                color: ArenaColors.tierGold,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
        ...visibleSuper.map((e) => _paneItem(context, e)),
      ],
    ];

    final theme = FluentTheme.of(context);
    final navText = ArenaText.body.copyWith(fontSize: 13, height: 1.2);

    return DesktopUltraBackground(
      child: Stack(
        children: [
          // Colonne de navigation, sur toute la hauteur de la fenêtre.
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: _paneWidth,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: ArenaUltra.glass,
                border: Border(right: BorderSide(color: ArenaColors.borderHi)),
              ),
            ),
          ),
          FluentTheme(
            // Densité resserrée et pilule rouge : pour la navigation seulement,
            // le contenu retrouve le thème d'origine (`paneBodyBuilder`).
            data: theme.copyWith(
              visualDensity: const VisualDensity(vertical: -4),
              scaffoldBackgroundColor: kDesktopClear,
              navigationPaneTheme: NavigationPaneThemeData(
                backgroundColor: kDesktopClear,
                highlightColor: kDesktopClear,
                selectedTextStyle: WidgetStatePropertyAll(
                  navText.copyWith(fontWeight: FontWeight.w700),
                ),
                unselectedTextStyle: WidgetStateProperty.resolveWith(
                  (states) => navText.copyWith(
                    color: states.isHovered ? null : ArenaColors.silver,
                  ),
                ),
              ),
            ),
            child: _navigation(context, ref, profile, selected, items),
          ),
        ],
      ),
    );
  }

  Widget _navigation(
    BuildContext context,
    WidgetRef ref,
    Profile? profile,
    int? selected,
    List<NavigationPaneItem> items,
  ) {
    final theme = FluentTheme.of(context);
    return NavigationView(
      contentShape: const RoundedRectangleBorder(),
      titleBar: TitleBar(
        isBackButtonVisible: false,
        // Barre native masquée (TitleBarStyle.hidden) → cette barre Fluent
        // gère le déplacement de la fenêtre + le double-clic agrandir.
        onDragStarted: windowManager.startDragging,
        onDoubleTap: toggleMaximize,
        captionControls: const DesktopWindowCaption(),
        title: const Padding(
          padding: EdgeInsetsDirectional.only(start: 12),
          child: DesktopBrand(),
        ),
        // Un contenu, même vide, donne à la barre sa hauteur confortable (48).
        content: const SizedBox.shrink(),
        endHeader: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (profile != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    profile.username,
                    style: ArenaText.bodyMuted.copyWith(fontSize: 13),
                  ),
                ),
              const DesktopNotificationBell(),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(FluentIcons.contact, size: 16),
                onPressed: () => context.go(AdminDesktopRoutes.profile),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(FluentIcons.sign_out, size: 16),
                onPressed: () async {
                  await ref.read(signOutProvider)();
                },
              ),
            ],
          ),
        ),
      ),
      pane: NavigationPane(
        selected: selected,
        displayMode: PaneDisplayMode.expanded,
        size: const NavigationPaneSize(openWidth: _paneWidth),
        items: items,
        footerItems: [
          PaneItemSeparator(),
          _paneItem(
            context,
            const _NavEntry(
              route: AdminDesktopRoutes.profile,
              icon: FluentIcons.contact_card,
              label: 'Mon profil',
            ),
            leading: DesktopAvatar(
              name: profile?.username ?? '',
              color: theme.accentColor.normal,
              size: 22,
            ),
          ),
        ],
      ),
      paneBodyBuilder: (item, body) => FluentTheme(data: theme, child: child),
    );
  }

  PaneItem _paneItem(
    BuildContext context,
    _NavEntry entry, {
    Widget? leading,
  }) {
    final red = FluentTheme.of(context).accentColor;
    return PaneItem(
      icon: leading ?? Icon(entry.icon),
      title: Text(entry.label),
      body: const SizedBox.shrink(),
      tileColor: WidgetStateProperty.resolveWith(
        (states) => states.isHovered || states.isPressed
            ? red.normal.withValues(alpha: 0.16)
            : leading == null
                ? kDesktopClear
                : ArenaColors.carbon2,
      ),
      selectedTileColor: WidgetStateProperty.resolveWith(
        (states) => states.isPressed ? red.dark : red.normal,
      ),
      onTap: () => context.go(entry.route),
    );
  }
}
