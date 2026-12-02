// ════════════════════════════════════════════════════════════════════
// ARENA — Écran de démarrage ULTRA+ (app joueur) — 7 s, à chaque ouverture
// ════════════════════════════════════════════════════════════════════
// Séquence, en temps de scénario 0 → 10 (joué en [kUltraSplashDuration],
// soit 7 s réelles : chaque repère ci-dessous × 0,7) :
//   0,0 – 1,4  Étincelle au centre, les projecteurs de la scène s'allument
//   1,2 – 2,6  Onde de choc + chevrons du logo qui entrent un à un
//   2,6 – 4,2  « ARENA » chromé (lettres qui se resserrent) + slogan
//   4,2 – 7,8  Défilé des jeux en perspective (eFootball, Mobile FC,
//              Dream League, Dames, Échecs)
//   7,8 – 9,3  Trophée + « Joue. Gagne. Encaisse. »
//   9,3 – 10,0 Fondu au noir, puis [onComplete]
// Toucher l'écran passe directement à la suite.
//
// La fin est cadencée par une minuterie, pas par l'animation : couvert par un
// autre écran (alarme de match, appel), le ticker se met en pause mais le
// démarrage doit quand même aboutir (voir cold_start_navigation_test).
// Animations réduites (accessibilité) : image fixe, fin après 2 s.
// ════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:math' as math;

import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Durée totale de l'écran de démarrage ULTRA+.
const Duration kUltraSplashDuration = Duration(seconds: 7);

/// Longueur du scénario (unités de temps des repères `_seg`).
const double _kTimeline = 10;

/// Durée quand l'utilisateur a demandé à réduire les animations.
const Duration kUltraSplashReducedDuration = Duration(seconds: 2);

/// Jeux présentés pendant le défilé (visuel + nom).
const List<(String, String)> kUltraSplashGames = [
  (ArenaVisuals.football, 'eFootball'),
  (ArenaVisuals.mobileFc, 'Mobile FC'),
  (ArenaVisuals.dreamLeague, 'Dream League Soccer'),
  (ArenaVisuals.draughts, 'Jeu de Dames'),
  (ArenaVisuals.chess, 'Échecs'),
];

class UltraSplashScreen extends StatefulWidget {
  const UltraSplashScreen({required this.onComplete, super.key});

  final VoidCallback onComplete;

  @override
  State<UltraSplashScreen> createState() => _UltraSplashScreenState();
}

class _UltraSplashScreenState extends State<UltraSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  final ArenaClock _clock = ArenaClock();
  Timer? _timer;
  bool _done = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: kUltraSplashDuration)
      ..addListener(() => _clock.value = _seconds);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _ctrl.value = 0.85; // composition finale (trophée), sans mouvement
      _timer = Timer(kUltraSplashReducedDuration, _finish);
    } else {
      _ctrl.forward();
      _timer = Timer(kUltraSplashDuration, _finish);
    }
  }

  /// Position dans le scénario (0 → [_kTimeline]), quelle que soit la durée.
  double get _seconds => _ctrl.value * _kTimeline;

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    _timer?.cancel();
    widget.onComplete();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: ArenaColors.void_,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: Semantics(
          button: true,
          label: l10n.splashUltraSkip,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) => _UltraSplashFrame(
              t: _seconds,
              clock: _clock,
              tagline: l10n.splashTagline,
              pitch: l10n.splashUltraPitch,
              skipHint: l10n.splashUltraSkip,
            ),
          ),
        ),
      ),
    );
  }
}

/// Progression 0→1 entre [a] et [b] secondes, adoucie par [curve].
double _seg(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) {
  if (t <= a) return 0;
  if (t >= b) return 1;
  return curve.transform((t - a) / (b - a));
}

/// Une image de la séquence au temps [t] (secondes). Sans état : testable et
/// rejouable à n'importe quel instant.
class _UltraSplashFrame extends StatelessWidget {
  const _UltraSplashFrame({
    required this.t,
    required this.clock,
    required this.tagline,
    required this.pitch,
    required this.skipHint,
  });

  final double t;
  final ArenaClock clock;
  final String tagline;
  final String pitch;
  final String skipHint;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final lights = _seg(t, 0.2, 2.2);
    final heroIn = _seg(t, 0.6, 2.4) * 0.5;
    final outro = _seg(t, 9.3, 10, Curves.easeIn);
    // Le bloc logo + titre remonte pour laisser la place au défilé.
    final lift = _seg(t, 4, 4.8, Curves.easeInOutCubic);
    final logoOut = _seg(t, 7.6, 8.2);
    final logoTop = size.height * (0.30 - 0.16 * lift);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Arène en fond, léger zoom continu (effet caméra).
        Opacity(
          opacity: heroIn,
          child: Transform.scale(
            scale: 1.18 - 0.14 * (t / 10),
            child: const ArenaVisual(
              asset: ArenaVisuals.hero,
              veil: ArenaVeil.full,
            ),
          ),
        ),
        // Projecteurs, halos et sol lumineux du décor ULTRA+.
        RepaintBoundary(
          child: CustomPaint(
            painter: ArenaStagePainter(
              ArenaColors.signalBlue,
              strength: lights,
              clock: clock,
            ),
          ),
        ),
        _Spark(t: t, center: Offset(size.width / 2, size.height * 0.42)),
        _Shockwave(t: t, center: Offset(size.width / 2, size.height * 0.42)),
        // Logo + titre.
        Positioned(
          left: 0,
          right: 0,
          top: logoTop,
          child: Opacity(
            opacity: 1 - logoOut,
            child: Transform.scale(
              scale: 1 - 0.28 * lift,
              child: _LogoBlock(t: t, tagline: tagline),
            ),
          ),
        ),
        _GameParade(t: t),
        _TrophyFinale(t: t, pitch: pitch),
        // Barre de progression + invitation à passer.
        Positioned(
          left: ArenaSpacing.xl,
          right: ArenaSpacing.xl,
          bottom: ArenaSpacing.xl + MediaQuery.paddingOf(context).bottom,
          child: Opacity(
            opacity: _seg(t, 1, 2) * (1 - outro),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  skipHint,
                  style: ArenaText.bodyMuted.copyWith(fontSize: 12),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                _ProgressBar(value: (t / 10).clamp(0.0, 1.0)),
              ],
            ),
          ),
        ),
        // Fondu au noir final.
        IgnorePointer(
          child: ColoredBox(
            color: ArenaColors.void_.withValues(alpha: outro),
          ),
        ),
      ],
    );
  }
}

class _Spark extends StatelessWidget {
  const _Spark({required this.t, required this.center});
  final double t;
  final Offset center;

  @override
  Widget build(BuildContext context) {
    final grow = _seg(t, 0.3, 1.2, Curves.easeOutBack);
    final fade = 1 - _seg(t, 1.2, 1.8);
    if (grow == 0 || fade == 0) return const SizedBox.shrink();
    final d = 10 + 70 * grow;
    return Positioned(
      left: center.dx - d / 2,
      top: center.dy - d / 2,
      width: d,
      height: d,
      child: IgnorePointer(
        child: Opacity(
          opacity: fade,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  ArenaColors.bone,
                  ArenaColors.iceCyan.withValues(alpha: 0.8),
                  ArenaColors.signalBlue.withValues(alpha: 0),
                ],
                stops: const [0, 0.35, 1],
              ),
              boxShadow: [
                BoxShadow(
                  color: ArenaColors.signalBlue.withValues(alpha: 0.7 * fade),
                  blurRadius: 60,
                  spreadRadius: 10,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Shockwave extends StatelessWidget {
  const _Shockwave({required this.t, required this.center});
  final double t;
  final Offset center;

  @override
  Widget build(BuildContext context) {
    final p = _seg(t, 1.2, 2.4, Curves.easeOutCubic);
    if (p == 0 || p == 1) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(painter: _RingPainter(center: center, progress: p)),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.center, required this.progress});
  final Offset center;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.longestSide * 0.7 * progress;
    final a = (1 - progress) * 0.8;
    canvas
      ..drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 + 10 * (1 - progress)
          ..color = ArenaColors.iceCyan.withValues(alpha: a),
      )
      ..drawCircle(
        center,
        r * 0.82,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ArenaColors.neonRed.withValues(alpha: a * 0.6),
      );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

class _LogoBlock extends StatelessWidget {
  const _LogoBlock({required this.t, required this.tagline});
  final double t;
  final String tagline;

  @override
  Widget build(BuildContext context) {
    final title = _seg(t, 2.6, 3.6);
    final sub = _seg(t, 3.3, 4.2);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 170,
          height: 120,
          child: CustomPaint(painter: _ChevronsPainter(t: t)),
        ),
        const SizedBox(height: ArenaSpacing.sm),
        Opacity(
          opacity: title,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - title)),
            child: ArenaChromeText(
              'ARENA',
              style: ArenaText.display.copyWith(
                fontSize: 84,
                letterSpacing: 6 + 26 * (1 - title),
                height: 1,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        const SizedBox(height: ArenaSpacing.xs),
        Opacity(
          opacity: sub,
          child: Text(
            tagline.toUpperCase(),
            textAlign: TextAlign.center,
            style: ArenaText.section.copyWith(
              color: ArenaColors.iceCyan,
              letterSpacing: 4,
            ),
          ),
        ),
      ],
    );
  }
}

/// Les 3 chevrons du logo, qui entrent l'un après l'autre par la gauche avec
/// une traînée lumineuse.
class _ChevronsPainter extends CustomPainter {
  _ChevronsPainter({required this.t});
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final colors = [
      ArenaColors.bone,
      ArenaColors.neonRed,
      ArenaColors.bone.withValues(alpha: 0.55),
    ];
    for (var i = 0; i < 3; i++) {
      final p = _seg(t, 1.4 + 0.32 * i, 2.1 + 0.32 * i, Curves.easeOutBack);
      if (p == 0) continue;
      final dx = -w * 0.6 * (1 - p);
      final x0 = w * (0.10 + 0.26 * i) + dx;
      final path = Path()
        ..moveTo(x0, 0)
        ..lineTo(x0 + w * 0.2, 0)
        ..lineTo(x0 + w * 0.2 + h * 0.5, h / 2)
        ..lineTo(x0 + w * 0.2, h)
        ..lineTo(x0, h)
        ..lineTo(x0 + h * 0.5, h / 2)
        ..close();
      final alpha = p.clamp(0.0, 1.0);
      canvas
        ..drawPath(
          path,
          Paint()
            ..color = colors[i].withValues(alpha: colors[i].a * alpha)
            ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6),
        )
        ..drawPath(
          path,
          Paint()..color = colors[i].withValues(alpha: colors[i].a * alpha),
        );
    }
  }

  @override
  bool shouldRepaint(_ChevronsPainter old) => old.t != t;
}

/// Défilé des jeux : chaque carte arrive de la droite en pivotant, s'arrête
/// au centre, puis repart à gauche.
class _GameParade extends StatelessWidget {
  const _GameParade({required this.t});
  final double t;

  static const double _start = 4.2;
  static const double _slot = 0.72;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final cardW = math.min(size.width * 0.62, 280).toDouble();
    final cardH = cardW * 1.3;
    final top = size.height * 0.40;
    final children = <Widget>[];
    final labels = <Widget>[];
    for (var i = 0; i < kUltraSplashGames.length; i++) {
      final a = _start + _slot * i;
      // -1 (à droite, entrée) → 0 (centre) → 1 (sortie à gauche)
      final enter = _seg(t, a - 0.35, a + 0.25, Curves.easeOutCubic);
      final leave =
          _seg(t, a + _slot - 0.1, a + _slot + 0.5, Curves.easeInCubic);
      if (enter == 0 || leave == 1) continue;
      // 1 = à droite (entrée) → 0 = centre → -1 = sortie à gauche.
      final shownPos = enter < 1 ? (1 - enter) : -leave;
      final (asset, label) = kUltraSplashGames[i];
      final dist = shownPos.abs();
      children.add(
        Positioned(
          left: (size.width - cardW) / 2 + shownPos * size.width * 0.95,
          top: top,
          width: cardW,
          height: cardH,
          child: Opacity(
            // Les cartes de côté s'effacent vite : jamais deux bien visibles.
            opacity: (1 - dist * 1.6).clamp(0.0, 1.0),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0015)
                ..rotateY(-0.85 * shownPos)
                ..scaleByDouble(1 - 0.15 * dist, 1 - 0.15 * dist, 1, 1),
              child: _GameCard(asset: asset, height: cardH),
            ),
          ),
        ),
      );
      // Nom du jeu : fixe sous la carte, visible seulement quand elle est
      // centrée (un seul nom à la fois, pas de chevauchement).
      labels.add(
        Positioned(
          left: ArenaSpacing.lg,
          right: ArenaSpacing.lg,
          top: top + cardH + ArenaSpacing.sm,
          child: Opacity(
            opacity: (1 - dist * 4).clamp(0.0, 1.0),
            child: ArenaChromeText(
              label.toUpperCase(),
              style: ArenaText.h2,
              textAlign: TextAlign.center,
              fit: true,
            ),
          ),
        ),
      );
    }
    return Stack(children: [...children, ...labels]);
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({required this.asset, required this.height});
  final String asset;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
        boxShadow: ArenaUltra.glow(ArenaColors.signalBlue),
      ),
      child: ArenaVisual(asset: asset, veil: ArenaVeil.bottom),
    );
  }
}

class _TrophyFinale extends StatelessWidget {
  const _TrophyFinale({required this.t, required this.pitch});
  final double t;
  final String pitch;

  @override
  Widget build(BuildContext context) {
    final p = _seg(t, 7.8, 8.6, Curves.easeOutBack);
    final text = _seg(t, 8.4, 9.1);
    if (p == 0) return const SizedBox.shrink();
    return Align(
      alignment: const Alignment(0, -0.1),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: p.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 0.6 + 0.4 * p,
              child: const ArenaOrb(asset: ArenaVisuals.trophy, size: 240),
            ),
          ),
          const SizedBox(height: ArenaSpacing.md),
          Opacity(
            opacity: text,
            child: Transform.translate(
              offset: Offset(0, 16 * (1 - text)),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ArenaSpacing.lg,
                ),
                child: ArenaChromeText(
                  pitch.toUpperCase(),
                  style: ArenaText.h1,
                  color: ArenaColors.tierGoldWarm,
                  textAlign: TextAlign.center,
                  fit: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: ArenaColors.bone.withValues(alpha: 0.12)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [ArenaColors.signalBlue, ArenaColors.neonRed],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
