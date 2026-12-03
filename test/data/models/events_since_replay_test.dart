import 'package:arena/data/models/arena_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final events = [
    {'id': 'a', 'created_at': '2026-12-03T09:00:00Z'},
    {'id': 'b', 'created_at': '2026-12-03T11:00:00Z'},
  ];

  test('sans rejeu : tout est gardé', () {
    expect(eventsSinceReplay(events, null), events);
  });

  test('après un rejeu : seule la manche en cours compte', () {
    final kept = eventsSinceReplay(events, DateTime.utc(2026, 12, 3, 10));
    expect(kept.map((e) => e['id']), ['b']);
  });

  test('replayed_at lu depuis la base', () {
    final m = ArenaMatch.fromJson({
      'id': 'm',
      'competition_id': 'c',
      'replayed_at': '2026-12-03T10:00:00Z',
    });
    expect(m.replayedAt, DateTime.utc(2026, 12, 3, 10));
  });
}
