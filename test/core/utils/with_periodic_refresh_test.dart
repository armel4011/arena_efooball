import 'dart:async';

import 'package:arena/core/utils/poll_stream.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('relaie le flux Realtime puis complète par la relecture', () async {
    final live = StreamController<int>();
    var fetches = 0;
    final values = <int>[];
    final sub = withPeriodicRefresh<int>(
      live.stream,
      () async => 100 + ++fetches,
      interval: const Duration(milliseconds: 20),
    ).listen(values.add);

    live.add(1);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();
    await live.close();

    expect(values.first, 1);
    expect(values.skip(1), isNotEmpty);
    expect(values.skip(1).every((v) => v > 100), isTrue);
  });

  test('erreur Realtime après des données : ignorée, la relecture continue',
      () async {
    final live = StreamController<int>();
    final values = <int>[];
    final errors = <Object>[];
    final sub = withPeriodicRefresh<int>(
      live.stream,
      () async => 7,
      interval: const Duration(milliseconds: 20),
    ).listen(values.add, onError: errors.add);

    live
      ..add(1)
      ..addError(StateError('canal figé'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();
    await live.close();

    expect(errors, isEmpty);
    expect(values, contains(7));
  });

  test('erreur avant toute donnée : relayée', () async {
    final live = StreamController<int>();
    final errors = <Object>[];
    final sub = withPeriodicRefresh<int>(
      live.stream,
      () => Future<int>.error(StateError('hors ligne')),
      interval: const Duration(seconds: 1),
    ).listen((_) {}, onError: errors.add);

    live.addError(StateError('refus'));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await sub.cancel();
    await live.close();

    expect(errors, hasLength(1));
  });
}
