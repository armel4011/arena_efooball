import 'dart:async';
import 'dart:math' as math;

import 'package:arena/core/theme/arena_theme.dart';
import 'package:flutter/material.dart';

// ============================================================================
// ARENA — Mouvement
// ============================================================================
// Une SEULE horloge par page ([ArenaMotion]) cadence toutes les animations
// d'ambiance, à ~24 images/s : les peintres l'écoutent directement (`repaint:`)
// sans reconstruire de widget. Elle s'arrête seule quand la page est couverte
// (TickerMode) ou l'app en arrière-plan, et n'existe pas si l'utilisateur a
// demandé à réduire les animations.
// ============================================================================

/// Temps écoulé (secondes) depuis l'ouverture de la page.
class ArenaClock extends ValueNotifier<double> {
  ArenaClock() : super(0);
}

class ArenaMotion extends StatefulWidget {
  const ArenaMotion({required this.child, super.key});
  final Widget child;

  /// Horloge de la page, `null` hors décor ou animations réduites.
  static ArenaClock? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MotionScope>()?.clock;

  /// Comme [of], mais `null` dans une sous-partie masquée (onglet caché).
  static ArenaClock? visibleOf(BuildContext context) =>
      TickerMode.valuesOf(context).enabled ? of(context) : null;

  @override
  State<ArenaMotion> createState() => _ArenaMotionState();
}

class _ArenaMotionState extends State<ArenaMotion> {
  // Minuteur plutôt que Ticker : un Ticker réclamerait 60 à 120 images/s.
  static const _period = Duration(milliseconds: 42);

  /// Sans contact depuis ~12 s, une mise à jour sur trois suffit.
  static const _idleTicks = 285;
  int _idle = 0;
  final _clock = ArenaClock();
  late final AppLifecycleListener _life;
  Timer? _timer;
  bool _on = true;
  bool _visible = true;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _life = AppLifecycleListener(
      onStateChange: (s) {
        _foreground = s == AppLifecycleState.resumed;
        _sync();
      },
    );
  }

  void _tick() {
    _idle++;
    if (_idle < _idleTicks) {
      _clock.value += 0.042;
    } else if (_idle % 3 == 0) {
      _clock.value += 0.126;
    }
  }

  void _sync() {
    final run = _on && _visible && _foreground;
    if (run && _timer == null) {
      _timer = Timer.periodic(_period, (_) => _tick());
    } else if (!run) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _on = !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    _visible = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _MotionScope(
        clock: _on ? _clock : null,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _idle = 0,
          onPointerMove: (_) => _idle = 0,
          child: widget.child,
        ),
      );
}

class _MotionScope extends InheritedWidget {
  const _MotionScope({required this.clock, required super.child});
  final ArenaClock? clock;
  @override
  bool updateShouldNotify(_MotionScope old) => old.clock != clock;
}

/// Reconstruit [builder] à chaque battement ; `t` vaut 0 sans horloge.
class ArenaLoop extends StatelessWidget {
  const ArenaLoop({required this.builder, this.child, super.key});
  final Widget Function(BuildContext context, double t, Widget? child) builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    // Même arbre avec ou sans horloge : l'état des enfants est préservé.
    final clock = ArenaMotion.visibleOf(context);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: clock ?? const AlwaysStoppedAnimation<double>(0),
        builder: (c, child) => builder(c, clock?.value ?? 0, child),
        child: child,
      ),
    );
  }
}

/// Flottement vertical doux (trophées, écussons).
class ArenaFloat extends StatelessWidget {
  const ArenaFloat({required this.child, this.amplitude = 7, super.key});
  final Widget child;
  final double amplitude;

  @override
  Widget build(BuildContext context) => ArenaLoop(
        builder: (_, t, child) => Transform.translate(
          offset: Offset(0, math.sin(t * 1.7) * amplitude),
          child: Transform.scale(
            scale: 1 + math.sin(t * 1.7 + 0.8) * 0.018,
            child: child,
          ),
        ),
        child: child,
      );
}

/// Battement d'échelle (« VS », réveil).
class ArenaBeat extends StatelessWidget {
  const ArenaBeat({
    required this.child,
    this.amount = 0.07,
    this.tilt = 0,
    super.key,
  });
  final Widget child;
  final double amount;

  /// Tremblement (radians) pendant le battement.
  final double tilt;

  @override
  Widget build(BuildContext context) => ArenaLoop(
        builder: (_, t, child) {
          final p = t % 1.5;
          final k = p < 0.5 ? math.sin(p / 0.5 * math.pi) : 0.0;
          return Transform.rotate(
            angle: math.sin(t * 34) * tilt * k,
            child: Transform.scale(scale: 1 + amount * k, child: child),
          );
        },
        child: child,
      );
}

/// Enfoncement au toucher, retour élastique.
class ArenaPress extends StatefulWidget {
  const ArenaPress({
    required this.child,
    this.enabled = true,
    this.scale = 0.965,
    super.key,
  });
  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<ArenaPress> createState() => _ArenaPressState();
}

class _ArenaPressState extends State<ArenaPress> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    // L'arbre garde la même forme activé ou non : l'état enfant est préservé.
    return Listener(
      onPointerDown: widget.enabled ? (_) => _set(true) : null,
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down && widget.enabled && !still ? widget.scale : 1,
        duration: _down ? ArenaDurations.micro : ArenaDurations.long,
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

/// Entrée en scène d'une carte : montée + fondu, en cascade selon sa hauteur
/// dans l'écran. Une seule fois, à l'ouverture de la page ; une carte révélée
/// plus tard par le défilement s'affiche sans délai.
class ArenaReveal extends StatefulWidget {
  const ArenaReveal({required this.child, super.key});
  final Widget child;

  @override
  State<ArenaReveal> createState() => _ArenaRevealState();
}

class _ArenaRevealState extends State<ArenaReveal>
    with SingleTickerProviderStateMixin {
  static const _ms = 400;
  AnimationController? _c;
  CurvedAnimation? _a;
  bool _decided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    final clock = ArenaMotion.of(context);
    final nested =
        context.getInheritedWidgetOfExactType<_RevealScope>() != null;
    if (clock == null || nested || clock.value > 2) return;
    final c = AnimationController(vsync: this);
    _c = c;
    _a = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject();
      final y = box is RenderBox && box.attached && box.hasSize
          ? box.localToGlobal(Offset.zero).dy
          : 0.0;
      final wait = (y * 0.3).clamp(0, 220).toInt();
      final total = wait + _ms;
      // Le délai fait partie de la courbe : aucun minuteur à annuler.
      _a!.curve = Interval(wait / total, 1, curve: Curves.easeOutCubic);
      c
        ..duration = Duration(milliseconds: total)
        ..forward();
    });
  }

  @override
  void dispose() {
    _a?.dispose();
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scoped = _RevealScope(child: widget.child);
    final a = _a;
    if (a == null) return scoped;
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(
        animation: a,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 30 * (1 - a.value)),
          child: Transform.scale(scale: 0.95 + 0.05 * a.value, child: child),
        ),
        child: scoped,
      ),
    );
  }
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required super.child});
  @override
  bool updateShouldNotify(_RevealScope old) => false;
}

/// Rejoue une glissade + fondu à chaque changement de [value] (onglets).
class ArenaSwitchIn extends StatefulWidget {
  const ArenaSwitchIn({required this.value, required this.child, super.key});
  final int value;
  final Widget child;

  @override
  State<ArenaSwitchIn> createState() => _ArenaSwitchInState();
}

class _ArenaSwitchInState extends State<ArenaSwitchIn>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 360),
  );
  late final _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  double _dir = 1;

  @override
  void didUpdateWidget(ArenaSwitchIn old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    _dir = widget.value > old.value ? 1 : -1;
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _a,
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, child) => Transform.translate(
            offset: Offset(46 * _dir * (1 - _a.value), 0),
            child: child,
          ),
          child: widget.child,
        ),
      );
}

/// Reflet qui balaie un bouton toutes les ~3,5 s.
class ArenaShinePainter extends CustomPainter {
  ArenaShinePainter(this.clock, {required this.radius}) : super(repaint: clock);
  final ArenaClock clock;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final p = (clock.value % 3.5) / 0.95;
    if (p > 1 || size.isEmpty) return;
    final w = math.max(60, size.width * 0.22).toDouble();
    final x = -w + (size.width + 2 * w) * Curves.easeInOut.transform(p);
    final rect = Rect.fromLTWH(
      x - w / 2 + size.height * 0.18,
      0,
      w,
      size.height,
    );
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      )
      ..skew(-0.35, 0)
      ..drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              ArenaColors.bone.withValues(alpha: 0),
              ArenaColors.bone.withValues(alpha: 0.42),
              ArenaColors.bone.withValues(alpha: 0),
            ],
          ).createShader(rect),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(ArenaShinePainter old) =>
      old.clock != clock || old.radius != radius;
}

/// Lueur qui fait le tour d'une carte mise en avant.
class ArenaRunnerPainter extends CustomPainter {
  ArenaRunnerPainter(this.clock, {required this.color, required this.radius})
      : super(repaint: clock);
  final ArenaClock clock;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = (Offset.zero & size).deflate(1);
    final clear = color.withValues(alpha: 0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = SweepGradient(
          colors: [
            clear,
            clear,
            Color.lerp(color, ArenaColors.bone, 0.55)!,
            clear,
          ],
          stops: const [0, 0.7, 0.92, 1],
          transform: GradientRotation(clock.value * 1.5),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(ArenaRunnerPainter old) =>
      old.clock != clock || old.color != color || old.radius != radius;
}

/// Éclat métallique qui traverse un grand titre toutes les ~5 s.
class ArenaGlint extends StatelessWidget {
  const ArenaGlint({required this.clock, required this.child, super.key});
  final ArenaClock? clock;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: clock ?? const AlwaysStoppedAnimation<double>(0),
          builder: (_, child) {
            final p = clock == null ? 2.0 : (clock!.value % 5) / 1.3;
            final x = p > 1 ? -2.0 : -1.6 + p * 3.2;
            const c = ArenaColors.bone;
            return ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment(x - 0.35, -0.3),
                end: Alignment(x + 0.35, 0.3),
                colors: [
                  c.withValues(alpha: 0),
                  c.withValues(alpha: p > 1 ? 0 : 0.9),
                  c.withValues(alpha: 0),
                ],
              ).createShader(r),
              child: child,
            );
          },
          child: child,
        ),
      );
}

/// Pluie de confettis (victoire, paiement validé) : ~6 s puis s'éteint.
class ArenaConfetti extends StatefulWidget {
  const ArenaConfetti({super.key});

  @override
  State<ArenaConfetti> createState() => _ArenaConfettiState();
}

class _ArenaConfettiState extends State<ArenaConfetti> {
  double? _start;

  @override
  Widget build(BuildContext context) {
    final clock = ArenaMotion.of(context);
    if (clock == null) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _ConfettiPainter(clock, _start ??= clock.value),
          ),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.clock, this.start) : super(repaint: clock);
  final ArenaClock clock;
  final double start;
  static const _colors = [
    ArenaColors.tierGoldWarm,
    ArenaColors.signalBlue,
    ArenaColors.neonRed,
    ArenaColors.statusOk,
    ArenaColors.bone,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value - start;
    if (t > 6 || size.isEmpty) return;
    final rnd = math.Random(11);
    final fade = t > 4.5 ? (6 - t) / 1.5 : 1.0;
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final x0 = rnd.nextDouble();
      final delay = rnd.nextDouble() * 1.6;
      final speed = 0.24 + rnd.nextDouble() * 0.26;
      final phase = rnd.nextDouble() * 6.28;
      final w = 4 + rnd.nextDouble() * 5;
      final y = (t - delay) * speed;
      if (y < 0 || y > 1.1) continue;
      canvas
        ..save()
        ..translate(
          size.width * x0 + math.sin(t * 2 + phase) * 18,
          size.height * y - 10,
        )
        ..rotate(t * 3 + phase)
        ..scale(1, math.cos(t * 6 + phase).abs() * 0.9 + 0.1)
        ..drawRect(
          Rect.fromCenter(center: Offset.zero, width: w, height: w * 1.7),
          paint..color = _colors[i % 5].withValues(alpha: 0.9 * fade),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) =>
      old.clock != clock || old.start != start;
}
