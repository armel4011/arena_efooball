import 'dart:math' as math;

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Galerie en perspective : la carte choisie fait face, ses voisines pivotent,
/// reculent et s'estompent. On glisse du doigt, on touche une voisine ou on
/// utilise les flèches. Aucun coût au repos : rien ne tourne hors mouvement.
class ArenaPerspectiveGallery extends StatefulWidget {
  const ArenaPerspectiveGallery({
    required this.ids,
    required this.itemBuilder,
    super.key,
  });

  /// Identifiants stables : la carte choisie le reste si la liste se met à jour.
  final List<String> ids;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<ArenaPerspectiveGallery> createState() =>
      _ArenaPerspectiveGalleryState();
}

class _ArenaPerspectiveGalleryState extends State<ArenaPerspectiveGallery>
    with SingleTickerProviderStateMixin {
  /// Position continue dans la galerie (0 = première carte).
  late final _pos = AnimationController.unbounded(vsync: this, value: 0);
  final _focus = FocusNode(debugLabel: 'ArenaPerspectiveGallery');
  int _active = 0;

  int get _last => widget.ids.length - 1;

  @override
  void didUpdateWidget(ArenaPerspectiveGallery old) {
    super.didUpdateWidget(old);
    final id = _active < old.ids.length ? old.ids[_active] : null;
    final moved = id == null ? -1 : widget.ids.indexOf(id);
    final next = moved >= 0 ? moved : math.min<int>(_active, math.max<int>(0, _last));
    if (next != _active) {
      _active = next;
      _pos.value = next.toDouble();
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Flèches du clavier (console Windows), une fois la galerie touchée.
  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _go(_active - 1);
    } else if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _go(_active + 1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _go(int index) {
    final i = math.max<int>(0, math.min<int>(index, _last));
    if (i != _active) setState(() => _active = i);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pos.value = i.toDouble();
    } else {
      _pos.animateTo(
        i.toDouble(),
        duration: const Duration(milliseconds: 620),
        curve: Curves.easeOutQuart,
      );
    }
  }

  void _drag(double delta) {
    final out = _pos.value < 0 || _pos.value > _last;
    // Résistance aux deux bouts.
    _pos.value += out ? delta * 0.3 : delta;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      child: Listener(
        // Ne prend pas part aux gestes : donne seulement le focus clavier.
        onPointerDown: (_) => _focus.requestFocus(),
        child: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final width = math.min<double>(box.maxWidth * 0.78, 420);
              final step = width * 0.74;
              // Cartes construites une fois ; le mouvement ne refait que les
              // transformations.
              final built = <int, Widget>{};
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _pos.stop(),
                onHorizontalDragUpdate: (d) => _drag(-d.delta.dx / step),
                onHorizontalDragCancel: () => _go(_active),
                onHorizontalDragEnd: (d) {
                  final push = -(d.primaryVelocity ?? 0) / step * 0.16;
                  _go((_pos.value + push).round());
                },
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _pos,
                    builder: (context, _) {
                      final near = [
                        for (var i = 0; i <= _last; i++)
                          if ((i - _pos.value).abs() < 2.2) i,
                      ]..sort(
                          (a, b) => (b - _pos.value)
                              .abs()
                              .compareTo((a - _pos.value).abs()),
                        );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          for (final i in near)
                            _Placed(
                              key: ValueKey(widget.ids[i]),
                              offset: i - _pos.value,
                              width: width,
                              step: step,
                              active: i == _active,
                              onFocus: () => _go(i),
                              child: built[i] ??= _Page(
                                minHeight: box.maxHeight,
                                child: widget.itemBuilder(context, i),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
        if (_last > 0) _controls(context),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    // La console Windows (Fluent) n'a pas les traductions Material.
    final m = Localizations.of<MaterialLocalizations>(
      context,
      MaterialLocalizations,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _Arrow(
            icon: Icons.chevron_left,
            tooltip: m?.previousPageTooltip ?? 'Précédente',
            onTap: _active > 0 ? () => _go(_active - 1) : null,
          ),
          SizedBox(
            width: 88,
            child: Semantics(
              liveRegion: true,
              child: Text(
                '${_active + 1} / ${_last + 1}',
                textAlign: TextAlign.center,
                style: ArenaText.button.copyWith(color: ArenaColors.silver),
              ),
            ),
          ),
          _Arrow(
            icon: Icons.chevron_right,
            tooltip: m?.nextPageTooltip ?? 'Suivante',
            onTap: _active < _last ? () => _go(_active + 1) : null,
          ),
        ],
      ),
    );
  }
}

/// Une carte à `offset` places du centre : décalage, recul, rotation, fondu.
class _Placed extends StatelessWidget {
  const _Placed({
    required this.offset,
    required this.width,
    required this.step,
    required this.active,
    required this.onFocus,
    required this.child,
    super.key,
  });

  final double offset;
  final double width;
  final double step;
  final bool active;
  final VoidCallback onFocus;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final a = math.min<double>(offset.abs(), 3);
    final angle = offset.clamp(-1.0, 1.0) *
        math.min<double>(a, 1.4) *
        -38 *
        math.pi /
        180;
    final s = 1 - a * 0.04;
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, -1 / 1400)
      ..multiply(Matrix4.translationValues(offset * step, 0, -a * 110))
      ..rotateY(angle)
      ..multiply(Matrix4.diagonal3Values(s, s, 1));
    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: Center(
        child: SizedBox(
          width: width,
          child: GestureDetector(
            onTap: active ? null : onFocus,
            child: ExcludeSemantics(
              excluding: !active,
              child: AbsorbPointer(
                absorbing: !active,
                child: Opacity(
                  // Pleine tant qu’elle est devant : rien ne transparaît.
                  opacity: 1 - math.max<double>(0, a - 0.5) / 3,
                  child: RepaintBoundary(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte centrée ; défile en hauteur si l'écran est trop court (et permet de
/// tirer pour rafraîchir).
class _Page extends StatelessWidget {
  const _Page({required this.minHeight, required this.child});
  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        primary: false,
        clipBehavior: Clip.none,
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.md),
              child: child,
            ),
          ),
        ),
      );
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.tooltip, this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  // Sans Material : la même galerie sert aussi dans la console Windows.
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: tooltip,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Opacity(
              opacity: onTap == null ? 0.3 : 1,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: ArenaUltra.glass,
                  border: Border.all(color: ArenaColors.borderHi),
                ),
                child: Icon(icon, color: ArenaColors.bone),
              ),
            ),
          ),
        ),
      );
}
