import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Crédits « compétitions gratuites avec récompense ».
///
/// Le serveur est seul maître du solde (`profiles.free_reward_credits`,
/// migration 20261202180000) : il le consomme à l'inscription à une
/// compétition gratuite avec récompense, le refuse à 0, et le recrédite quand
/// une inscription payante est validée. Le client ne fait qu'AFFICHER.
///
/// Le solde est lu à part (et non dans `ProfileRepository._columns`) : une
/// app publiée avant la migration ne doit pas voir son profil casser sur une
/// colonne inconnue ; ici une erreur donne simplement `null` (rien affiché).
class FreeRewardCreditsRepository {
  FreeRewardCreditsRepository(this._client);

  final SupabaseClient _client;

  /// Solde du joueur [userId], ou `null` si indisponible.
  Future<int?> fetchBalance(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('free_reward_credits')
          .eq('id', userId)
          .maybeSingle();
      return (row?['free_reward_credits'] as num?)?.toInt();
    } on PostgrestException {
      return null;
    }
  }

  /// Soldes de plusieurs joueurs (exports admin ; RLS : admin), par lots
  /// pour garder des URL courtes. En cas d'erreur (serveur pas encore migré,
  /// droits), renvoie une map vide : l'export reste possible sans la colonne.
  Future<Map<String, int>> fetchBalances(Iterable<String> ids) async {
    final list = ids.toSet().toList();
    final out = <String, int>{};
    try {
      for (var i = 0; i < list.length; i += 200) {
        final chunk =
            list.sublist(i, i + 200 > list.length ? list.length : i + 200);
        final rows = await _client
            .from('profiles')
            .select('id, free_reward_credits')
            .inFilter('id', chunk);
        for (final r in rows as List<dynamic>) {
          final m = r as Map<String, dynamic>;
          final v = m['free_reward_credits'] as num?;
          if (v != null) out[m['id'] as String] = v.toInt();
        }
      }
    } on PostgrestException {
      return const {};
    }
    return out;
  }

  /// Historique des mouvements du joueur [userId] (plus récents d'abord),
  /// enrichi du nom de la compétition et du pseudo du joueur lié.
  Future<List<FreeRewardCreditMove>> fetchMoves(
    String userId, {
    int limit = 100,
  }) async {
    final rows = await _client
        .from('free_reward_credit_moves')
        .select(
          'id, kind, delta, balance_after, competition_id, '
          'related_player_id, created_at',
        )
        .eq('player_id', userId)
        .order('created_at', ascending: false)
        .limit(limit);
    final moves = [
      for (final r in rows as List<dynamic>)
        FreeRewardCreditMove.fromJson(r as Map<String, dynamic>),
    ];

    final compIds = {
      for (final m in moves)
        if (m.competitionId != null) m.competitionId!,
    };
    final comps = <String, String>{};
    if (compIds.isNotEmpty) {
      final c = await _client
          .from('competitions')
          .select('id, name')
          .inFilter('id', compIds.toList());
      for (final r in c as List<dynamic>) {
        final m = r as Map<String, dynamic>;
        comps[m['id'] as String] = m['name'] as String? ?? '';
      }
    }

    final playerIds = {
      for (final m in moves)
        if (m.relatedPlayerId != null) m.relatedPlayerId!,
    };
    final names = playerIds.isEmpty
        ? const <String, Profile>{}
        : await ProfileRepository(_client).getByIds(playerIds);

    return [
      for (final m in moves)
        m.copyWith(
          competitionName: comps[m.competitionId],
          relatedUsername: names[m.relatedPlayerId]?.username,
        ),
    ];
  }

  /// Super-admin : statistiques globales (tableau de bord).
  Future<FreeRewardCreditStats> fetchStats() async {
    final res = await _client.rpc<dynamic>('free_reward_credits_stats');
    return FreeRewardCreditStats.fromJson(
      Map<String, dynamic>.from(res as Map),
    );
  }

  /// Réglages globaux : solde de départ et plafond (0 = sans plafond).
  Future<FreeRewardCreditSettings> fetchSettings() async {
    final res = await _client.rpc<dynamic>('get_free_reward_credit_settings');
    return FreeRewardCreditSettings.fromJson(
      Map<String, dynamic>.from(res as Map),
    );
  }

  /// Super-admin : modifie les réglages.
  Future<void> saveSettings({required int initial, required int cap}) =>
      _client.rpc<dynamic>(
        'set_free_reward_credit_settings',
        params: {'p_initial': initial, 'p_cap': cap},
      );

  /// Offre [amount] crédits à l'ami [friendId]. Le serveur vérifie l'amitié,
  /// le solde et le plafond du destinataire. Renvoie le solde restant.
  Future<int?> transfer({required String friendId, required int amount}) async {
    final res = await _client.rpc<dynamic>(
      'transfer_free_reward_credits',
      params: {'p_to': friendId, 'p_amount': amount},
    );
    return (res as num?)?.toInt();
  }

  /// Super-admin : corrige le solde d'un joueur (delta signé). Renvoie le
  /// nouveau solde.
  Future<int?> adjust({
    required String playerId,
    required int delta,
    String? note,
  }) async {
    final res = await _client.rpc<dynamic>(
      'admin_adjust_free_reward_credits',
      params: {'p_player': playerId, 'p_delta': delta, 'p_note': note},
    );
    return (res as num?)?.toInt();
  }
}

/// Un mouvement de l'historique (`free_reward_credit_moves`).
class FreeRewardCreditMove {
  const FreeRewardCreditMove({
    required this.id,
    required this.kind,
    required this.delta,
    required this.balanceAfter,
    required this.createdAt,
    this.competitionId,
    this.relatedPlayerId,
    this.competitionName,
    this.relatedUsername,
  });

  factory FreeRewardCreditMove.fromJson(Map<String, dynamic> json) =>
      FreeRewardCreditMove(
        id: json['id'] as String,
        kind: json['kind'] as String,
        delta: (json['delta'] as num).toInt(),
        balanceAfter: (json['balance_after'] as num).toInt(),
        createdAt: DateTime.parse(json['created_at'] as String),
        competitionId: json['competition_id'] as String?,
        relatedPlayerId: json['related_player_id'] as String?,
      );

  final String id;

  /// initial_grant, free_consume, free_refund, paid_earn, paid_reverse,
  /// admin_adjust, referral_reward, transfer_out, transfer_in.
  final String kind;
  final int delta;
  final int balanceAfter;
  final DateTime createdAt;
  final String? competitionId;
  final String? relatedPlayerId;
  final String? competitionName;
  final String? relatedUsername;

  FreeRewardCreditMove copyWith({
    String? competitionName,
    String? relatedUsername,
  }) =>
      FreeRewardCreditMove(
        id: id,
        kind: kind,
        delta: delta,
        balanceAfter: balanceAfter,
        createdAt: createdAt,
        competitionId: competitionId,
        relatedPlayerId: relatedPlayerId,
        competitionName: competitionName ?? this.competitionName,
        relatedUsername: relatedUsername ?? this.relatedUsername,
      );
}

/// Vue d'ensemble super-admin (RPC `free_reward_credits_stats`).
class FreeRewardCreditStats {
  const FreeRewardCreditStats({
    required this.players,
    required this.totalBalance,
    required this.playersWith,
    required this.playersAtZero,
    required this.consumed30d,
    required this.earnedPaid30d,
    required this.referral30d,
    required this.transferred30d,
    required this.admin30d,
  });

  factory FreeRewardCreditStats.fromJson(Map<String, dynamic> j) {
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return FreeRewardCreditStats(
      players: n('players'),
      totalBalance: n('total_balance'),
      playersWith: n('players_with'),
      playersAtZero: n('players_at_zero'),
      consumed30d: n('consumed_30d'),
      earnedPaid30d: n('earned_paid_30d'),
      referral30d: n('referral_30d'),
      transferred30d: n('transferred_30d'),
      admin30d: n('admin_30d'),
    );
  }

  final int players;
  final int totalBalance;
  final int playersWith;
  final int playersAtZero;
  final int consumed30d;
  final int earnedPaid30d;
  final int referral30d;
  final int transferred30d;
  final int admin30d;

  /// Part des joueurs à 0 (0..1).
  double get zeroRatio => players == 0 ? 0 : playersAtZero / players;
}

class FreeRewardCreditSettings {
  const FreeRewardCreditSettings({required this.initial, required this.cap});

  factory FreeRewardCreditSettings.fromJson(Map<String, dynamic> json) =>
      FreeRewardCreditSettings(
        initial: (json['initial'] as num?)?.toInt() ?? 5,
        cap: (json['cap'] as num?)?.toInt() ?? 0,
      );

  final int initial;

  /// 0 = sans plafond.
  final int cap;
}

/// Barème : crédits gagnés pour une inscription payante de [feeXaf] F CFA.
/// 1 à 500 → 1 ; 501 à 1000 → 2 ; 1001 à 1500 → 3 ; … (miroir de la fonction
/// SQL `free_credits_for_fee`). Compétition gratuite → 0.
int freeCreditsForFee(int feeXaf) {
  if (feeXaf <= 0) return 0;
  return (feeXaf + 499) ~/ 500;
}

final freeRewardCreditsRepositoryProvider =
    Provider<FreeRewardCreditsRepository>((ref) {
  return FreeRewardCreditsRepository(ref.watch(supabaseClientProvider));
});

/// Solde du joueur connecté (`null` = inconnu → rien n'est affiché).
final myFreeRewardCreditsProvider = FutureProvider.autoDispose<int?>((ref) {
  final userId = ref.watch(currentSessionProvider)?.user.id;
  if (userId == null) return Future.value();
  return ref.watch(freeRewardCreditsRepositoryProvider).fetchBalance(userId);
});

/// Solde d'un joueur quelconque (écrans admin ; la RLS limite à self + admin).
final playerFreeRewardCreditsProvider =
    FutureProvider.autoDispose.family<int?, String>((ref, userId) {
  return ref.watch(freeRewardCreditsRepositoryProvider).fetchBalance(userId);
});

/// Historique des mouvements du joueur connecté.
final myFreeRewardCreditMovesProvider =
    FutureProvider.autoDispose<List<FreeRewardCreditMove>>((ref) {
  final userId = ref.watch(currentSessionProvider)?.user.id;
  if (userId == null) return Future.value(const []);
  return ref.watch(freeRewardCreditsRepositoryProvider).fetchMoves(userId);
});

/// Historique d'un joueur quelconque (écrans super-admin ; RLS : admin).
final playerFreeRewardCreditMovesProvider = FutureProvider.autoDispose
    .family<List<FreeRewardCreditMove>, String>((ref, userId) {
  return ref.watch(freeRewardCreditsRepositoryProvider).fetchMoves(userId);
});

/// Statistiques super-admin (tableau de bord).
final freeRewardCreditStatsProvider =
    FutureProvider.autoDispose<FreeRewardCreditStats>((ref) {
  return ref.watch(freeRewardCreditsRepositoryProvider).fetchStats();
});
