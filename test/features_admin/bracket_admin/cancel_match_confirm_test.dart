// Annuler un match depuis le bracket exige une confirmation explicite.
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_matches_repository.dart';
import 'package:arena/data/repositories/competition_repository.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_admin/bracket_admin/admin_bracket_management_page.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _Matches extends Fake implements AdminMatchesRepository {
  final cancelled = <String>[];
  @override
  Future<void> cancel(String matchId) async => cancelled.add(matchId);
}

class _Audit extends Fake implements AdminAuditLogRepository {
  final actions = <String>[];
  @override
  dynamic noSuchMethod(Invocation i) {
    actions.add(i.namedArguments[#action] as String);
    return Future<void>.value();
  }
}

void main() {
  Future<(_Matches, _Audit)> open(WidgetTester tester) async {
    final matches = _Matches();
    final audit = _Audit();
    await tester.binding.setSurfaceSize(const Size(600, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminMatchesRepositoryProvider.overrideWithValue(matches),
          adminAuditLogRepositoryProvider.overrideWithValue(audit),
          currentProfileProvider.overrideWith((ref) => Stream.value(null)),
          currentSessionProvider.overrideWithValue(
            sb.Session(
              accessToken: 'x',
              tokenType: 'bearer',
              user: const sb.User(
                id: 'admin',
                appMetadata: {},
                userMetadata: {},
                aud: 'a',
                createdAt: '2026-01-01',
              ),
            ),
          ),
          competitionByIdProvider.overrideWith(
            (ref, _) => Stream<Competition?>.value(
              Competition(
                id: 'c',
                name: 'Coupe',
                game: GameType.efootball,
                format: TournamentFormat.roundRobin,
                startDate: DateTime(2027),
                status: CompetitionStatus.ongoing,
                maxPlayers: 4,
              ),
            ),
          ),
          competitionMatchesProvider.overrideWith(
            (ref, _) => Stream.value([
              const ArenaMatch(
                id: 'match-0001',
                competitionId: 'c',
                player1Id: 'joueur-0001',
                player2Id: 'joueur-0002',
                round: 1,
                matchNumber: 1,
                status: MatchStatus.inProgress,
              ),
            ]),
          ),
          profilesByIdsProvider.overrideWith((ref, _) async => {}),
        ],
        child: const MaterialApp(
          home: AdminBracketManagementPage(competitionId: 'c'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.textContaining('ANNULER').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Annuler ce match ?'), findsOneWidget);
    expect(matches.cancelled, isEmpty);
    return (matches, audit);
  }

  testWidgets('RETOUR : rien n’est annulé', (tester) async {
    final (matches, audit) = await open(tester);
    await tester.tap(find.text('RETOUR'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(matches.cancelled, isEmpty);
    expect(audit.actions, isEmpty);
  });

  testWidgets('confirmation : le match est annulé et journalisé',
      (tester) async {
    final (matches, audit) = await open(tester);
    await tester.tap(find.text('ANNULER LE MATCH'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(matches.cancelled, ['match-0001']);
    expect(audit.actions, ['match_cancelled']);
  });
}
