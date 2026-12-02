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
