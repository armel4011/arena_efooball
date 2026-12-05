import 'package:arena/data/models/competition_gift.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Statuts d'une réclamation de lot (table `gift_claims`).
enum GiftClaimStatus {
  awaitingWinner('awaiting_winner'),
  deliveryRequested('delivery_requested'),
  shipped('shipped'),
  delivered('delivered'),
  cashChosen('cash_chosen'),
  expired('expired'),
  cancelled('cancelled');

  const GiftClaimStatus(this.dbValue);

  final String dbValue;

  static GiftClaimStatus fromDb(String? v) => values.firstWhere(
        (s) => s.dbValue == v,
        orElse: () => GiftClaimStatus.awaitingWinner,
      );

  /// Encore à traiter côté admin (adresse reçue, pas encore livré).
  bool get needsAdmin => this == deliveryRequested || this == shipped;

  /// Terminé : plus aucune action possible.
  bool get isFinal =>
      this == delivered ||
      this == cashChosen ||
      this == cancelled;
}

/// Lot physique gagné par un joueur : son choix (livraison ou argent),
/// l'adresse de livraison et le suivi admin. La valeur estimée du lot n'est
/// jamais copiée ici (interne aux admins).
@immutable
class GiftClaim {
  const GiftClaim({
    required this.id,
    required this.competitionId,
    required this.userId,
    required this.rank,
    required this.gift,
    required this.currency,
    required this.countryCode,
    required this.status,
    required this.deadlineAt,
    required this.createdAt,
    this.recipientName,
    this.recipientPhone,
    this.deliveryCity,
    this.deliveryAddress,
    this.deliveryNotes,
    this.shippedAt,
    this.deliveredAt,
    this.adminNote,
    this.competitionName,
    this.winnerUsername,
  });

  factory GiftClaim.fromJson(Map<String, dynamic> row) {
    DateTime? date(String key) =>
        row[key] == null ? null : DateTime.parse(row[key] as String);
    final giftJson = Map<String, dynamic>.from(row['gift'] as Map? ?? const {});
    giftJson['rank'] ??= row['rank'];
    giftJson['title'] ??= '—';
    return GiftClaim(
      id: row['id'] as String,
      competitionId: row['competition_id'] as String,
      userId: row['user_id'] as String,
      rank: (row['rank'] as num).toInt(),
      gift: CompetitionGift.fromJson(giftJson),
      currency: row['currency'] as String? ?? 'XAF',
      countryCode: row['country_code'] as String? ?? '',
      status: GiftClaimStatus.fromDb(row['status'] as String?),
      deadlineAt: DateTime.parse(row['deadline_at'] as String),
      createdAt: DateTime.parse(row['created_at'] as String),
      recipientName: row['recipient_name'] as String?,
      recipientPhone: row['recipient_phone'] as String?,
      deliveryCity: row['delivery_city'] as String?,
      deliveryAddress: row['delivery_address'] as String?,
      deliveryNotes: row['delivery_notes'] as String?,
      shippedAt: date('shipped_at'),
      deliveredAt: date('delivered_at'),
      adminNote: row['admin_note'] as String?,
      competitionName:
          (row['competitions'] as Map<String, dynamic>?)?['name'] as String?,
      winnerUsername:
          (row['profiles'] as Map<String, dynamic>?)?['username'] as String?,
    );
  }

  final String id;
  final String competitionId;
  final String userId;
  final int rank;
  final CompetitionGift gift;
  final String currency;
  final String countryCode;
  final GiftClaimStatus status;
  final DateTime deadlineAt;
  final DateTime createdAt;
  final String? recipientName;
  final String? recipientPhone;
  final String? deliveryCity;
  final String? deliveryAddress;
  final String? deliveryNotes;
  final DateTime? shippedAt;
  final DateTime? deliveredAt;
  final String? adminNote;
  final String? competitionName;
  final String? winnerUsername;

  /// Le gagnant doit encore choisir (et le délai court toujours).
  bool isOpenAt(DateTime now) =>
      status == GiftClaimStatus.awaitingWinner && deadlineAt.isAfter(now);

  /// L'adresse reste modifiable tant que le lot n'est pas parti.
  bool get canEditAddress => status == GiftClaimStatus.deliveryRequested;

  bool get hasAddress => deliveryAddress != null && deliveryAddress!.isNotEmpty;
}

/// Actions admin sur un lot (RPC `admin_update_gift_claim`).
enum GiftClaimAdminAction {
  ship('ship'),
  deliver('deliver'),
  extend('extend'),
  cancel('cancel');

  const GiftClaimAdminAction(this.dbValue);

  final String dbValue;
}

class GiftClaimRepository {
  GiftClaimRepository(this._client);

  static const _table = 'gift_claims';

  final SupabaseClient _client;

  /// Lots gagnés par le joueur courant (onglet « Mes gains »).
  Future<List<GiftClaim>> listMine() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _client
        .from(_table)
        .select('*, competitions(name)')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50);
    return [for (final row in rows) GiftClaim.fromJson(row)];
  }

  /// Le gagnant prend l'équivalent en argent : crée un versement à réclamer.
  Future<void> chooseCash(String claimId) async {
    await _client.rpc<dynamic>(
      'gift_claim_choose_cash',
      params: {'p_claim_id': claimId},
    );
  }

  /// Le gagnant donne (ou corrige) son adresse de livraison.
  Future<void> submitAddress({
    required String claimId,
    required String name,
    required String phone,
    required String city,
    required String address,
    String? notes,
  }) async {
    await _client.rpc<void>(
      'gift_claim_submit_address',
      params: {
        'p_claim_id': claimId,
        'p_name': name,
        'p_phone': phone,
        'p_city': city,
        'p_address': address,
        'p_notes': notes,
      },
    );
  }

  /// File admin : tous les lots visibles (RLS = pays + section versements),
  /// les plus récents d'abord.
  Future<List<GiftClaim>> listForAdmin({int limit = 200}) async {
    final rows = await _client
        .from(_table)
        .select('*, competitions(name), profiles!gift_claims_user_id_fkey(username)')
        .order('created_at', ascending: false)
        .limit(limit);
    return [for (final row in rows) GiftClaim.fromJson(row)];
  }

  Future<void> adminUpdate({
    required String claimId,
    required GiftClaimAdminAction action,
    String? note,
    int? extraDays,
  }) async {
    await _client.rpc<void>(
      'admin_update_gift_claim',
      params: {
        'p_claim_id': claimId,
        'p_action': action.dbValue,
        'p_note': note,
        'p_extra_days': extraDays,
      },
    );
  }
}

final giftClaimRepositoryProvider = Provider<GiftClaimRepository>((ref) {
  return GiftClaimRepository(ref.watch(supabaseClientProvider));
});

/// Lots gagnés par le joueur courant.
final myGiftClaimsProvider =
    FutureProvider.autoDispose<List<GiftClaim>>((ref) {
  final session = ref.watch(currentSessionProvider);
  if (session == null) return Future.value(const <GiftClaim>[]);
  return ref.watch(giftClaimRepositoryProvider).listMine();
});

/// File admin des lots (mobile + console).
final adminGiftClaimsProvider =
    FutureProvider.autoDispose<List<GiftClaim>>((ref) {
  return ref.watch(giftClaimRepositoryProvider).listForAdmin();
});
