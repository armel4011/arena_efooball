import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:flutter/material.dart';

/// Décor d'une route : visuel, teinte, part de hauteur, cadrage.
typedef ArenaStageSpec = (String, Color, double, Alignment);

/// Pages qui peignent déjà leur propre plein écran (ou une vidéo).
const _ownBackdrop = {
  'user.home',
  'user.splash',
  'user.intro',
  'user.onboarding',
  'user.matchAlarm',
  'user.watchStream',
  'user.matchInProgressPreview',
  'admin.intro',
  'admin.streamWatch',
};

/// Pages coiffées de leur propre bandeau : lumières seules, sans visuel.
const _ownBand = {
  'user.matchRoom',
  'user.matchHistory',
  'user.competitionDetail',
  'user.liveStreams',
  'admin.competitionDetail',
};

/// Décor associé au nom d'une route, `null` si elle a le sien.
ArenaStageSpec? arenaStageFor(String? routeName, {required bool admin}) {
  final n = routeName ?? '';
  if (_ownBackdrop.contains(n)) return null;
  bool has(String s) => n.toLowerCase().contains(s);
  bool any(List<String> l) => l.any(has);

  const gold = ArenaColors.tierGoldWarm;
  const duel = (ArenaVisuals.duel, 0.36, Alignment.center);
  (String, double, Alignment) visual;
  Color accent;
  if (any(['payment', 'payout', 'revenue', 'collector'])) {
    visual = (ArenaVisuals.winnings, 0.5, Alignment.center);
    accent = gold;
  } else if (any(['matchhistory', 'bracket'])) {
    visual = (ArenaVisuals.podium, 0.6, Alignment.center);
    accent = gold;
  } else if (any(['stream', 'broadcast', 'promobanner', 'tutorial'])) {
    visual = (ArenaVisuals.live, 0.42, Alignment.center);
    accent = ArenaColors.neonRed;
  } else if (any(['chat', 'inbox', 'messages', 'support'])) {
    visual = duel;
    accent = kStageViolet;
  } else if (any(['match', 'dispute', 'recording', 'arbitr'])) {
    visual = duel;
    accent = ArenaColors.signalBlue;
  } else if (any(['competition', 'registration', 'game'])) {
    visual = (ArenaVisuals.trophy, 0.6, Alignment.topCenter);
    accent = ArenaColors.signalBlue;
  } else if (any(['profile', 'friends', 'users'])) {
    visual = (ArenaVisuals.podium, 0.6, Alignment.center);
    accent = ArenaColors.signalBlue;
  } else if (has('draughts')) {
    visual = (ArenaVisuals.draughts, 0.42, Alignment.center);
    accent = ArenaColors.neonRed;
  } else {
    visual = admin
        ? (ArenaVisuals.shield, 0.56, Alignment.topCenter)
        : (ArenaVisuals.hero, 0.56, const Alignment(0, -0.2));
    accent = ArenaColors.signalBlue;
  }
  // La console admin reste rouge ; l'or y signale l'argent.
  if (admin && accent != gold) accent = ArenaColors.neonRed;
  return (
    visual.$1,
    accent,
    _ownBand.contains(n) ? 0 : visual.$2,
    visual.$3,
  );
}

/// Peint un décor derrière chaque page, puis délègue l'animation au
/// constructeur par défaut de la plateforme.
class ArenaStagePageTransitionsBuilder extends PageTransitionsBuilder {
  const ArenaStagePageTransitionsBuilder(this.base, {required this.admin});

  final PageTransitionsBuilder base;
  final bool admin;

  @override
  Duration get transitionDuration => base.transitionDuration;

  @override
  Duration get reverseTransitionDuration => base.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      base.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final spec = arenaStageFor(route.settings.name, admin: admin);
    return base.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      spec == null
          ? ColoredBox(color: ArenaColors.void_, child: child)
          : ArenaStage(
              asset: spec.$1,
              accent: spec.$2,
              imageHeight: spec.$3,
              alignment: spec.$4,
              quiet: true,
              child: _PageEntrance(animation: animation, child: child),
            ),
    );
  }
}

/// Thème de transitions à poser sur `MaterialApp`.
PageTransitionsTheme arenaStageTransitions({required bool admin}) =>
    PageTransitionsTheme(
      builders: {
        for (final e in const PageTransitionsTheme().builders.entries)
          e.key: ArenaStagePageTransitionsBuilder(e.value, admin: admin),
      },
    );

/// Contenu qui monte et apparaît par-dessus le décor, déjà en place.
class _PageEntrance extends StatelessWidget {
  const _PageEntrance({required this.animation, required this.child});
  final Animation<double> animation;
  final Widget child;

  static final _curve = CurveTween(
    curve: const Interval(0.15, 1, curve: Curves.easeOutCubic),
  );
  static final _rise = Tween<Offset>(
    begin: const Offset(0, 0.045),
    end: Offset.zero,
  );

  @override
  Widget build(BuildContext context) {
    // Même arbre avec ou sans animation : l'état de la page est préservé.
    final still = ArenaMotion.of(context) == null;
    final a = still
        ? const AlwaysStoppedAnimation<double>(1)
        : animation.drive(_curve);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(position: a.drive(_rise), child: child),
    );
  }
}
