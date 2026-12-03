// Inscription payante : le contrôle AVANT l'envoi d'argent dit pourquoi le
// serveur refuserait (complet, fermé, déjà inscrit, paiement en cours).
import 'package:arena/data/repositories/competition_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '_supabase_mocks.dart';

void main() {
  late MockSupabaseClient client;
  late CompetitionRepository repo;

  setUp(() {
    client = MockSupabaseClient();
    repo = CompetitionRepository(client);
    stubAuthUser(client, 'u1');
  });

  void refusal(String? reason) {
    when(
      () => client.rpc<dynamic>(
        '_registration_refusal',
        params: any(named: 'params'),
      ),
    ).thenAnswer((_) => FakeQueryChain<dynamic>(Future<dynamic>.value(reason)));
  }

  test('rien ne bloque : null', () async {
    stubFrom(client, 'competition_registrations', <Map<String, dynamic>>[]);
    stubFrom(client, 'payments', <Map<String, dynamic>>[]);
    refusal(null);
    expect(await repo.paidRegistrationBlock('c1'), isNull);
    verify(
      () => client.rpc<dynamic>(
        '_registration_refusal',
        params: {'p_competition_id': 'c1', 'p_player_id': 'u1'},
      ),
    ).called(1);
  });

  test('déjà inscrit', () async {
    final regs = stubFrom(client, 'competition_registrations', [
      {'id': 'r1'},
    ]);
    expect(
      await repo.paidRegistrationBlock('c1'),
      PaidRegistrationBlock.alreadyRegistered,
    );
    expect(regs.filters, contains('eq:player_id=u1'));
  });

  test('paiement déjà envoyé', () async {
    stubFrom(client, 'competition_registrations', <Map<String, dynamic>>[]);
    stubFrom(client, 'payments', [
      {'id': 'p1'},
    ]);
    expect(
      await repo.paidRegistrationBlock('c1'),
      PaidRegistrationBlock.paymentPending,
    );
  });

  test('refus serveur : complet / fermé / autre', () async {
    stubFrom(client, 'competition_registrations', <Map<String, dynamic>>[]);
    stubFrom(client, 'payments', <Map<String, dynamic>>[]);
    refusal('la competition est complete');
    expect(await repo.paidRegistrationBlock('c1'), PaidRegistrationBlock.full);
    refusal('les inscriptions ne sont pas ouvertes');
    expect(
      await repo.paidRegistrationBlock('c1'),
      PaidRegistrationBlock.closed,
    );
    refusal('compte inactif');
    expect(
      await repo.paidRegistrationBlock('c1'),
      PaidRegistrationBlock.inactive,
    );
  });
}
