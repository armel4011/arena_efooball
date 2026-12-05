import 'package:arena/data/repositories/gift_claim_repository.dart';
import 'package:intl/intl.dart';

/// Logique partagée (mobile + console Windows) du suivi admin des lots
/// physiques : libellés FR, actions possibles par statut, tri de la file.

String giftClaimStatusLabelFr(GiftClaimStatus s) => switch (s) {
      GiftClaimStatus.awaitingWinner => 'En attente du gagnant',
      GiftClaimStatus.deliveryRequested => 'À expédier',
      GiftClaimStatus.shipped => 'Expédié',
      GiftClaimStatus.delivered => 'Livré',
      GiftClaimStatus.cashChosen => 'Argent choisi',
      GiftClaimStatus.expired => 'Expiré',
      GiftClaimStatus.cancelled => 'Annulé',
    };

String giftClaimActionLabelFr(GiftClaimAdminAction a) => switch (a) {
      GiftClaimAdminAction.ship => 'Marquer expédié',
      GiftClaimAdminAction.deliver => 'Marquer livré',
      GiftClaimAdminAction.extend => 'Prolonger le délai',
      GiftClaimAdminAction.cancel => 'Annuler le lot',
    };

/// Actions que le serveur acceptera pour ce statut
/// (miroir de `admin_update_gift_claim`).
List<GiftClaimAdminAction> giftClaimActionsFor(GiftClaimStatus s) =>
    switch (s) {
      GiftClaimStatus.deliveryRequested => const [
          GiftClaimAdminAction.ship,
          GiftClaimAdminAction.deliver,
          GiftClaimAdminAction.cancel,
        ],
      GiftClaimStatus.shipped => const [GiftClaimAdminAction.deliver],
      GiftClaimStatus.awaitingWinner => const [
          GiftClaimAdminAction.extend,
          GiftClaimAdminAction.cancel,
        ],
      GiftClaimStatus.expired => const [
          GiftClaimAdminAction.extend,
          GiftClaimAdminAction.cancel,
        ],
      _ => const [],
    };

/// Une note est obligatoire pour annuler ; la prolongation demande des jours.
bool giftClaimActionNeedsNote(GiftClaimAdminAction a) =>
    a == GiftClaimAdminAction.cancel;
bool giftClaimActionNeedsDays(GiftClaimAdminAction a) =>
    a == GiftClaimAdminAction.extend;

/// Parse un nombre de jours de prolongation (1 à 60), sinon `null`.
int? parseGiftExtraDays(String raw) {
  final v = int.tryParse(raw.trim());
  if (v == null || v < 1 || v > 60) return null;
  return v;
}

/// File « à traiter » : lots avec adresse (à expédier / à livrer) d'abord,
/// puis en attente du gagnant (échéance la plus proche d'abord), puis
/// expirés ; les lots terminés sont exclus.
List<GiftClaim> giftClaimsTodo(List<GiftClaim> all) {
  int weight(GiftClaim c) => switch (c.status) {
        GiftClaimStatus.deliveryRequested => 0,
        GiftClaimStatus.shipped => 1,
        GiftClaimStatus.awaitingWinner => 2,
        GiftClaimStatus.expired => 3,
        _ => 9,
      };
  final todo = [for (final c in all) if (!c.status.isFinal) c]
    ..sort((a, b) {
      final w = weight(a).compareTo(weight(b));
      return w != 0 ? w : a.deadlineAt.compareTo(b.deadlineAt);
    });
  return todo;
}

String giftClaimDateFr(DateTime d) =>
    DateFormat('dd/MM/yyyy HH:mm').format(d.toLocal());

/// Bloc texte « destinataire » pour copier vers le livreur.
String giftClaimShippingText(GiftClaim c) => [
      c.gift.title,
      if (c.recipientName != null) c.recipientName!,
      if (c.recipientPhone != null) c.recipientPhone!,
      [c.deliveryCity, c.deliveryAddress].whereType<String>().join(', '),
      if (c.deliveryNotes != null) c.deliveryNotes!,
    ].where((l) => l.isNotEmpty).join('\n');
