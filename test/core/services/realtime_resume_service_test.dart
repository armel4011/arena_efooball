import 'dart:math';

import 'package:arena/core/services/realtime_resume_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Random déterministe : renvoie toujours la valeur max demandée.
class _MaxRandom implements Random {
  @override
  int nextInt(int max) => max - 1;
  @override
  double nextDouble() => 0;
  @override
  bool nextBool() => false;
}

void main() {
  late bool healthy;
  late int repairs;
  late ProviderContainer container;
  late RealtimeResumeService svc;

  setUp(() {
    healthy = true;
    repairs = 0;
    container = ProviderContainer();
    final provider = Provider<RealtimeResumeService>(
      (ref) => RealtimeResumeService(
        ref,
        isRealtimeHealthy: () => healthy,
        repair: () => repairs++,
        random: _MaxRandom(),
        baseDelay: const Duration(seconds: 4),
        maxJitter: const Duration(seconds: 3),
      ),
    );
    svc = container.read(provider);
  });

  tearDown(() {
    svc.detach();
    container.dispose();
  });

  test('retour au premier plan, temps réel sain : aucune re-souscription', () {
    fakeAsync((async) {
      svc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.elapse(const Duration(seconds: 10));
      expect(repairs, 0);
    });
  });

  test('temps réel toujours coupé après le délai : flux recréés une fois', () {
    fakeAsync((async) {
      healthy = false;
      svc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.elapse(const Duration(seconds: 10));
      expect(repairs, 1);
    });
  });

  test("le contrôle attend le délai de base plus l'étalement", () {
    fakeAsync((async) {
      healthy = false;
      svc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      // 4 s + 3 s d'étalement (max) : pas encore à 6,998 s.
      async.elapse(const Duration(milliseconds: 6998));
      expect(repairs, 0);
      async.elapse(const Duration(milliseconds: 2));
      expect(repairs, 1);
    });
  });

  test('le SDK a eu le temps de reprendre : rien à réparer', () {
    fakeAsync((async) {
      healthy = false;
      svc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.elapse(const Duration(seconds: 2));
      healthy = true; // reconnexion + jointures faites par le SDK
      async.elapse(const Duration(seconds: 10));
      expect(repairs, 0);
    });
  });

  test('reparti en arrière-plan avant le contrôle : contrôle annulé', () {
    fakeAsync((async) {
      healthy = false;
      svc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.elapse(const Duration(seconds: 1));
      svc.didChangeAppLifecycleState(AppLifecycleState.paused);
      async.elapse(const Duration(seconds: 30));
      expect(repairs, 0);
    });
  });

  test('retours rapprochés : un seul contrôle', () {
    fakeAsync((async) {
      healthy = false;
      svc
        ..didChangeAppLifecycleState(AppLifecycleState.resumed)
        ..didChangeAppLifecycleState(AppLifecycleState.inactive)
        ..didChangeAppLifecycleState(AppLifecycleState.resumed);
      async.elapse(const Duration(seconds: 30));
      expect(repairs, 1);
    });
  });
}
