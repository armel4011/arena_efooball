import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/repositories/competition_media_repository.dart';
import 'package:arena/features_admin/competitions_admin/widgets/competition_form_widgets.dart';
import 'package:arena/features_shared/admin/competition_media_picker.dart';
import 'package:arena/features_shared/admin/gift_prize_draft.dart';
import 'package:arena/features_shared/prize_ranks.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Une place du top 4 : choix « Argent » / « Lot », puis soit le montant
/// ([ShareRow]), soit la fiche du lot (nom, photo, description, valeur,
/// équivalent argent).
class GiftableRankRow extends StatelessWidget {
  const GiftableRankRow({
    required this.position,
    required this.shareCtrl,
    required this.gift,
    required this.currency,
    required this.onChanged,
    super.key,
  });

  /// Index 0-based (0 = 1re place).
  final int position;
  final TextEditingController shareCtrl;
  final GiftRankDraft gift;
  final String currency;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${prizeRankEmoji(position)} ${prizeRankLabel(position)} place',
                style: ArenaTypography.labelMedium,
              ),
            ),
            AdminOptionChip(
              label: 'Argent',
              active: !gift.isGift,
              onTap: () {
                gift.isGift = false;
                onChanged();
              },
            ),
            const SizedBox(width: ArenaSpacing.xs),
            AdminOptionChip(
              label: '🎁 Lot',
              active: gift.isGift,
              color: ArenaColors.tierGoldDeep,
              onTap: () {
                gift.isGift = true;
                onChanged();
              },
            ),
          ],
        ),
        const SizedBox(height: ArenaSpacing.xs),
        if (!gift.isGift)
          ArenaTextField(
            controller: shareCtrl,
            hint: 'Montant',
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9]')),
              LengthLimitingTextInputFormatter(9),
            ],
            onChanged: (_) => onChanged(),
          )
        else
          GiftRankEditor(gift: gift, currency: currency, onChanged: onChanged),
      ],
    );
  }
}

/// Fiche d'un lot physique.
class GiftRankEditor extends ConsumerStatefulWidget {
  const GiftRankEditor({
    required this.gift,
    required this.currency,
    required this.onChanged,
    super.key,
  });

  final GiftRankDraft gift;
  final String currency;
  final VoidCallback onChanged;

  @override
  ConsumerState<GiftRankEditor> createState() => _GiftRankEditorState();
}

class _GiftRankEditorState extends ConsumerState<GiftRankEditor> {
  bool _uploading = false;

  Future<void> _pickPhoto() async {
    setState(() => _uploading = true);
    try {
      final url = await pickAndUploadCompetitionImage(
        ref.read(competitionMediaRepositoryProvider),
        kind: 'gift',
      );
      if (url != null) {
        widget.gift.photoUrl = url;
        widget.onChanged();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is FormatException ? e.message : 'Envoi impossible : $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.gift;
    final isMain = g.rank == 1;
    return ArenaSurface(
      accent: ArenaColors.tierGoldWarm,
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ArenaTextField(
            controller: g.titleCtrl,
            label: 'Nom du lot',
            hint: 'Ex. Console de jeu, maillot officiel…',
            maxLength: 80,
            onChanged: (_) => widget.onChanged(),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          GiftImageField(
            url: g.photoUrl,
            uploading: _uploading,
            label: isMain ? 'Photo du lot principal' : 'Photo du lot',
            helper: isMain
                ? 'Mise en avant sur la carte de la compétition.'
                : 'Facultative.',
            onPick: _pickPhoto,
            onRemove: () {
              g.photoUrl = null;
              widget.onChanged();
            },
          ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaTextField(
            controller: g.descriptionCtrl,
            label: 'Description (facultative)',
            hint: 'Modèle, couleur, état neuf…',
            maxLength: 280,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => widget.onChanged(),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaTextField(
            controller: g.valueCtrl,
            label: 'Valeur estimée en ${widget.currency} (facultative)',
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9]')),
              LengthLimitingTextInputFormatter(9),
            ],
            onChanged: (_) => widget.onChanged(),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: g.cashAlternativeAllowed,
            onChanged: (v) {
              g.cashAlternativeAllowed = v;
              widget.onChanged();
            },
            title: Text(
              'Équivalent en argent possible',
              style: ArenaTypography.labelMedium,
            ),
            subtitle: Text(
              'Le gagnant pourra choisir ce montant à la place du lot.',
              style: ArenaTypography.bodySmall,
            ),
          ),
          if (g.cashAlternativeAllowed)
            ArenaTextField(
              controller: g.cashAlternativeCtrl,
              label: "Montant de l'équivalent (${widget.currency})",
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9]')),
                LengthLimitingTextInputFormatter(9),
              ],
              onChanged: (_) => widget.onChanged(),
            ),
        ],
      ),
    );
  }
}

/// Aperçu + boutons d'une image envoyée (photo de lot ou logo de sponsor).
class GiftImageField extends StatelessWidget {
  const GiftImageField({
    required this.url,
    required this.uploading,
    required this.label,
    required this.onPick,
    required this.onRemove,
    this.helper,
    super.key,
  });

  final String? url;
  final bool uploading;
  final String label;
  final String? helper;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: ArenaRadius.button,
          child: Container(
            width: 64,
            height: 64,
            color: ArenaColors.graphite,
            child: uploading
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : url == null
                    ? const Icon(
                        Icons.image_outlined,
                        color: ArenaColors.silverDim,
                      )
                    : CachedNetworkImage(imageUrl: url!, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: ArenaSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: ArenaTypography.labelMedium),
              if (helper != null)
                Text(helper!, style: ArenaTypography.bodySmall),
              const SizedBox(height: ArenaSpacing.xs),
              Wrap(
                spacing: ArenaSpacing.xs,
                children: [
                  ArenaButton(
                    label: url == null ? 'Ajouter' : 'Changer',
                    icon: Icons.upload_outlined,
                    variant: ArenaButtonVariant.secondary,
                    onPressed: uploading ? null : onPick,
                  ),
                  if (url != null)
                    ArenaButton(
                      label: 'Retirer',
                      variant: ArenaButtonVariant.secondary,
                      onPressed: uploading ? null : onRemove,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Sponsor facultatif : nom + logo (« offert par »).
class SponsorEditor extends ConsumerStatefulWidget {
  const SponsorEditor({
    required this.draft,
    required this.onChanged,
    super.key,
  });

  final GiftPrizesDraft draft;
  final VoidCallback onChanged;

  @override
  ConsumerState<SponsorEditor> createState() => _SponsorEditorState();
}

class _SponsorEditorState extends ConsumerState<SponsorEditor> {
  bool _uploading = false;

  Future<void> _pickLogo() async {
    setState(() => _uploading = true);
    try {
      final url = await pickAndUploadCompetitionImage(
        ref.read(competitionMediaRepositoryProvider),
        kind: 'sponsor',
      );
      if (url != null) {
        widget.draft.sponsorLogoUrl = url;
        widget.onChanged();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is FormatException ? e.message : 'Envoi impossible : $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Sponsor (facultatif)', style: ArenaText.h3),
          Text(
            'Affiché « Offert par » sur la carte de la compétition.',
            style: ArenaTypography.bodySmall,
          ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaTextField(
            controller: widget.draft.sponsorNameCtrl,
            label: 'Nom du sponsor',
            maxLength: 60,
            onChanged: (_) => widget.onChanged(),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          GiftImageField(
            url: widget.draft.sponsorLogoUrl,
            uploading: _uploading,
            label: 'Logo du sponsor',
            helper: 'PNG transparent de préférence.',
            onPick: _pickLogo,
            onRemove: () {
              widget.draft.sponsorLogoUrl = null;
              widget.onChanged();
            },
          ),
        ],
      ),
    );
  }
}
