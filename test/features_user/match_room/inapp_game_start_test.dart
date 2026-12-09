// Démarrage d'une partie de dames / échecs : plus de boucle de requêtes et
// un motif lisible quand le serveur refuse (incident du 2026-12-08).
import 'package:arena/features_user/match_room/inapp_game_start.dart';
import 'package:flutter_test/flutter_test.dart';

class _Refused implements Exception {
  const _Refused(this.code);
  final String code;
}

void main() {
  group('inAppStartErrorMessage', () {
    test("heure pas atteinte : annonce l'heure locale de la partie", () {
      final at = DateTime(2026, 12, 8, 20, 48);
      expect(
        inAppStartErrorMessage('match_not_started_yet', at),
        'La partie commence à 20:48',
      );
    });

    test('heure inconnue, match clos, erreur réseau', () {
      expect(
        inAppStartErrorMessage('match_not_started_yet', null),
        "La partie n'est pas encore ouverte",
      );
      expect(
        inAppStartErrorMessage('match_not_in_progress', null),
        "Le match n'est plus en cours",
      );
      expect(
        inAppStartErrorMessage(null, null),
        'Démarrage impossible pour le moment, nouvel essai…',
      );
    });
  });

  group('InAppStartController', () {
    late DateTime now;
    late InAppStartController ctl;
    late int calls;

    setUp(() {
      now = DateTime(2026, 12, 8, 20, 44);
      ctl = InAppStartController(clock: () => now);
      calls = 0;
    });

    Future<void> refuse() async {
      calls++;
      throw const _Refused('match_not_started_yet');
    }

    Future<void> attempt(Future<void> Function() start) => ctl.attempt(
          start,
          codeOf: (e) => e is _Refused ? e.code : null,
          scheduledAt: DateTime(2026, 12, 8, 20, 48),
        );

    test('après un refus, pas de nouvel essai avant 5 s (plus de boucle)',
        () async {
      await attempt(refuse);
      expect(calls, 1);
      expect(ctl.lastError, 'La partie commence à 20:48');

      // L'écran se reconstruit toutes les 500 ms : aucune requête de plus.
      for (var i = 0; i < 9; i++) {
        now = now.add(const Duration(milliseconds: 500));
        await attempt(refuse);
      }
      expect(calls, 1);

      now = now.add(const Duration(milliseconds: 500));
      await attempt(refuse);
      expect(calls, 2);
    });

    test('un essai réussi efface le motif', () async {
      await attempt(refuse);
      now = now.add(kInAppStartRetryDelay);
      await attempt(() async => calls++);
      expect(calls, 2);
      expect(ctl.lastError, isNull);
      // Pas de rappel immédiat en attendant que la partie arrive.
      expect(ctl.canAttempt, isFalse);
      now = now.add(kInAppStartRetryDelay);
      expect(ctl.canAttempt, isTrue);
    });

    test("pas d'essai concurrent pendant qu'une requête est en vol", () async {
      final first = attempt(() async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      expect(ctl.canAttempt, isFalse);
      await attempt(() async => calls++);
      await first;
      expect(calls, 1);
    });
  });
}
