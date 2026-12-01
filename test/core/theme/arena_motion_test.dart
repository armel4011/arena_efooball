// Horloge de page : tourne, se met en pause, respecte « animations réduites ».
import 'package:arena/core/theme/arena_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ArenaClock? seen;
  Widget probe({bool reduced = false, bool ticking = true, Widget? child}) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: TickerMode(
            enabled: ticking,
            child: ArenaMotion(
              child: Builder(
                builder: (c) {
                  seen = ArenaMotion.of(c);
                  return child ?? const SizedBox();
                },
              ),
            ),
          ),
        ),
      );

  testWidgets('avance avec le temps', (tester) async {
    await tester.pumpWidget(probe());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(seen!.value, greaterThan(0.4));
  });

  testWidgets('s’arrête quand la page est couverte', (tester) async {
    await tester.pumpWidget(probe(ticking: false));
    await tester.pump(const Duration(seconds: 1));
    expect(seen!.value, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('animations réduites : pas d’horloge, pas d’image demandée',
      (tester) async {
    await tester.pumpWidget(
      probe(reduced: true, child: const ArenaReveal(child: Text('x'))),
    );
    await tester.pump();
    expect(seen, isNull);
    expect(find.byType(FadeTransition), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('une carte révélée finit toujours pleinement visible',
      (tester) async {
    await tester.pumpWidget(probe(child: const ArenaReveal(child: Text('x'))));
    FadeTransition fade() =>
        tester.widget<FadeTransition>(find.byType(FadeTransition));
    expect(fade().opacity.value, 0);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(fade().opacity.value, 1);
  });

  testWidgets('une carte imbriquée n’est pas animée deux fois', (tester) async {
    await tester.pumpWidget(
      probe(child: const ArenaReveal(child: ArenaReveal(child: Text('x')))),
    );
    expect(find.byType(FadeTransition), findsOneWidget);
  });

  testWidgets('l’appui n’avale pas le tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      probe(
        child: Center(
          child: ArenaPress(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox(width: 80, height: 40),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(ArenaPress));
    expect(taps, 1);
  });

  testWidgets('sans contact, le rythme est divisé par trois ; un toucher le rétablit',
      (tester) async {
    await tester.pumpWidget(
      probe(child: const SizedBox.expand(child: ColoredBox(color: Color(0xFF000000)))),
    );
    var beats = 0;
    void count() => beats++;
    seen!.addListener(count);
    Future<int> during(Duration d) async {
      beats = 0;
      await tester.pump(d);
      return beats;
    }

    final awake = await during(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 12));
    final idle = await during(const Duration(seconds: 2));
    expect(idle, lessThanOrEqualTo(awake ~/ 3 + 1));
    await tester.tapAt(const Offset(10, 10));
    expect(await during(const Duration(seconds: 2)), greaterThan(idle * 2));
    seen!.removeListener(count);
  });
}
