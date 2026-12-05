import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/repositories/gift_claim_repository.dart';
import 'package:arena/data/repositories/payout_repository.dart';
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/competitions/widgets/gift_prize_widgets.dart';
import 'package:arena/features_user/payments/payment_ultra_widgets.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

String _money(double v) =>
    NumberFormat('#,##0', 'fr_FR').format(v).replaceAll(',', ' ');

/// Libellé + couleur du badge d'un statut de lot (partagé avec l'admin).
(String, ArenaBadgeVariant) giftClaimStatusBadge(
  AppLocalizations l10n,
  GiftClaimStatus status,
) =>
    switch (status) {
      GiftClaimStatus.awaitingWinner =>
        (l10n.giftClaimStatusAwaiting, ArenaBadgeVariant.danger),
      GiftClaimStatus.deliveryRequested =>
        (l10n.giftClaimStatusRequested, ArenaBadgeVariant.warn),
      GiftClaimStatus.shipped =>
        (l10n.giftClaimStatusShipped, ArenaBadgeVariant.info),
      GiftClaimStatus.delivered =>
        (l10n.giftClaimStatusDelivered, ArenaBadgeVariant.success),
      GiftClaimStatus.cashChosen =>
        (l10n.giftClaimStatusCash, ArenaBadgeVariant.success),
      GiftClaimStatus.expired =>
        (l10n.giftClaimStatusExpired, ArenaBadgeVariant.neutral),
      GiftClaimStatus.cancelled =>
        (l10n.giftClaimStatusCancelled, ArenaBadgeVariant.neutral),
    };

/// Carte d'un lot gagné (onglet « Mes gains ») : photo, statut, échéance et
/// choix du gagnant — se faire livrer (adresse) ou prendre l'argent si
/// l'admin l'a permis.
class GiftClaimCard extends ConsumerWidget {
  const GiftClaimCard({required this.claim, super.key});

  final GiftClaim claim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final open = claim.isOpenAt(DateTime.now());
    final (badge, variant) = giftClaimStatusBadge(l10n, claim.status);
    final gift = claim.gift;
    final cash = gift.allowsCashAlternative ? gift.cashAlternative! : null;

    return ArenaSurface(
      accent: open ? kMoneyGold : null,
      edgeWidth: open ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GiftPhoto(url: gift.photoUrl, size: 84, rank: claim.rank),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(gift.title, style: ArenaText.h3),
                    const SizedBox(height: 2),
                    Text(
                      [
                        l10n.giftClaimRank('${claim.rank}'),
                        if (claim.competitionName != null)
                          claim.competitionName!,
                      ].join(' · '),
                      style: ArenaText.bodyMuted,
                    ),
                    const SizedBox(height: ArenaSpacing.xs),
                    ArenaBadge(label: badge, variant: variant),
                  ],
                ),
              ),
            ],
          ),
          if (open) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              l10n.giftClaimDeadline(
                DateFormat('dd/MM/yyyy').format(claim.deadlineAt.toLocal()),
              ),
              style: ArenaText.body.copyWith(color: kMoneyGold),
            ),
            Text(l10n.giftClaimDeliveryInfo, style: ArenaText.bodyMuted),
            const SizedBox(height: ArenaSpacing.md),
            ArenaButton(
              label: l10n.giftClaimDeliveryButton,
              fullWidth: true,
              size: ArenaButtonSize.large,
              onPressed: () => _editAddress(context, ref),
            ),
            if (cash != null) ...[
              const SizedBox(height: ArenaSpacing.sm),
              ArenaButton(
                label: l10n.giftClaimCashButton(_money(cash), claim.currency),
                fullWidth: true,
                variant: ArenaButtonVariant.secondary,
                onPressed: () => _chooseCash(context, ref, cash),
              ),
            ],
          ],
          if (claim.hasAddress && !open) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              l10n.giftClaimDeliverTo(
                '${claim.deliveryCity}, ${claim.deliveryAddress}',
              ),
              style: ArenaText.bodyMuted,
            ),
          ],
          if (claim.adminNote != null) ...[
            const SizedBox(height: ArenaSpacing.xs),
            Text(
              l10n.giftClaimAdminNote(claim.adminNote!),
              style: ArenaText.bodyMuted,
            ),
          ],
          if (claim.canEditAddress) ...[
            const SizedBox(height: ArenaSpacing.sm),
            ArenaButton(
              label: l10n.giftClaimEditAddress,
              fullWidth: true,
              variant: ArenaButtonVariant.secondary,
              onPressed: () => _editAddress(context, ref),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _editAddress(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final result = await showModalBottomSheet<GiftAddressInput>(
      context: context,
      backgroundColor: ArenaColors.carbon,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        side: BorderSide(color: kMoneyGold),
      ),
      builder: (c) => GiftAddressSheet(claim: claim),
    );
    if (result == null) return;
    try {
      await ref.read(giftClaimRepositoryProvider).submitAddress(
            claimId: claim.id,
            name: result.name,
            phone: result.phone,
            city: result.city,
            address: result.address,
            notes: result.notes,
          );
      ref.invalidate(myGiftClaimsProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.giftClaimAddressSaved)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.giftClaimFailPrefix}$e')),
      );
    }
  }

  Future<void> _chooseCash(
    BuildContext context,
    WidgetRef ref,
    double cash,
  ) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.giftClaimCashConfirmTitle),
        content: Text(
          l10n.giftClaimCashConfirmBody(_money(cash), claim.currency),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(giftClaimRepositoryProvider).chooseCash(claim.id);
      ref
        ..invalidate(myGiftClaimsProvider)
        ..invalidate(myPayoutsProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.giftClaimCashDone)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.giftClaimFailPrefix}$e')),
      );
    }
  }
}

/// Adresse saisie dans [GiftAddressSheet].
typedef GiftAddressInput = ({
  String name,
  String phone,
  String city,
  String address,
  String? notes,
});

/// Feuille de saisie de l'adresse de livraison (pré-remplie si déjà donnée).
class GiftAddressSheet extends StatefulWidget {
  const GiftAddressSheet({required this.claim, super.key});

  final GiftClaim claim;

  @override
  State<GiftAddressSheet> createState() => _GiftAddressSheetState();
}

class _GiftAddressSheetState extends State<GiftAddressSheet> {
  late final _name = TextEditingController(text: widget.claim.recipientName);
  late final _phone = TextEditingController(text: widget.claim.recipientPhone);
  late final _city = TextEditingController(text: widget.claim.deliveryCity);
  late final _address =
      TextEditingController(text: widget.claim.deliveryAddress);
  late final _notes = TextEditingController(text: widget.claim.deliveryNotes);

  static final _phoneRe = RegExp(r'^\+?[0-9 ]{6,20}$');

  @override
  void dispose() {
    for (final c in [_name, _phone, _city, _address, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(
    TextEditingController c,
    String hint,
    IconData icon, {
    TextInputType? keyboard,
    int maxLength = 80,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          maxLength: maxLength,
          textCapitalization: keyboard == null
              ? TextCapitalization.sentences
              : TextCapitalization.none,
          style: ArenaText.body.copyWith(fontSize: 14),
          decoration: InputDecoration(
            prefixIcon: Icon(icon),
            hintText: hint,
            counterText: '',
          ),
        ),
      );

  void _submit() {
    final l10n = AppLocalizations.of(context);
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final city = _city.text.trim();
    final address = _address.text.trim();
    final notes = _notes.text.trim();
    if (name.length < 2 ||
        !_phoneRe.hasMatch(phone) ||
        city.length < 2 ||
        address.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.giftClaimAddressInvalid)),
      );
      return;
    }
    Navigator.of(context).pop<GiftAddressInput>((
      name: name,
      phone: phone,
      city: city,
      address: address,
      notes: notes.isEmpty ? null : notes,
    ),);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: ArenaSpacing.lg,
          right: ArenaSpacing.lg,
          top: ArenaSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + ArenaSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ArenaChromeText(
              l10n.giftClaimAddressTitle.toUpperCase(),
              style: ArenaText.display.copyWith(fontSize: 34),
              fit: true,
            ),
            const SizedBox(height: ArenaSpacing.xs),
            Text(
              '${widget.claim.gift.title} · ${l10n.giftClaimDeliveryInfo}',
              style: ArenaText.bodyMuted.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ArenaSpacing.lg),
            _field(_name, l10n.giftClaimNameHint, Icons.person),
            _field(
              _phone,
              l10n.giftClaimPhoneHint,
              Icons.phone,
              keyboard: TextInputType.phone,
              maxLength: 20,
            ),
            _field(_city, l10n.giftClaimCityHint, Icons.location_city,
                maxLength: 60,),
            _field(_address, l10n.giftClaimAddressHint, Icons.home,
                maxLength: 200,),
            _field(_notes, l10n.giftClaimNotesHint, Icons.notes,
                maxLength: 200,),
            const SizedBox(height: ArenaSpacing.md),
            ArenaButton(
              label: l10n.giftClaimAddressConfirm,
              fullWidth: true,
              size: ArenaButtonSize.large,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
