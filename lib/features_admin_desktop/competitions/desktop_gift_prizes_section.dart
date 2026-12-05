import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/repositories/competition_media_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_shared/admin/competition_media_picker.dart';
import 'package:arena/features_shared/admin/gift_prize_draft.dart';
import 'package:arena/features_shared/prize_ranks.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Console Windows — lots physiques des places 1 à 4 + sponsor facultatif.
/// Même brouillon partagé ([GiftPrizesDraft]) que le wizard mobile.
class DesktopGiftPrizesSection extends ConsumerStatefulWidget {
  const DesktopGiftPrizesSection({
    required this.draft,
    required this.topCount,
    required this.rewardedCount,
    required this.currency,
    required this.onChanged,
    super.key,
  });

  final GiftPrizesDraft draft;
  final int topCount;
  final int rewardedCount;
  final String currency;
  final VoidCallback onChanged;

  @override
  ConsumerState<DesktopGiftPrizesSection> createState() =>
      _DesktopGiftPrizesSectionState();
}

class _DesktopGiftPrizesSectionState
    extends ConsumerState<DesktopGiftPrizesSection> {
  /// Clé de l'image en cours d'envoi (`gift-<rang>` ou `sponsor`).
  String? _uploading;

  Future<void> _upload(String key, void Function(String url) apply) async {
    setState(() => _uploading = key);
    try {
      final url = await pickAndUploadCompetitionImage(
        ref.read(competitionMediaRepositoryProvider),
        kind: key.startsWith('gift') ? 'gift' : 'sponsor',
      );
      if (url != null) {
        apply(url);
        widget.onChanged();
      }
    } catch (e) {
      if (!mounted) return;
      await displayInfoBar(
        context,
        builder: (ctx, close) => InfoBar(
          title: const Text('Envoi impossible'),
          content: Text(e is FormatException ? e.message : '$e'),
          severity: InfoBarSeverity.error,
          onClose: close,
        ),
      );
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final error = d.error(widget.rewardedCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Lots physiques (places 1 à 4)'),
        const SizedBox(height: 8),
        for (var i = 0; i < widget.topCount; i++) ...[
          _rankCard(d.ranks[i]),
          const SizedBox(height: 12),
        ],
        if (error != null) ...[
          InfoBar(
            title: const Text('Lot incomplet'),
            content: Text(error),
            severity: InfoBarSeverity.warning,
            isLong: true,
          ),
          const SizedBox(height: 12),
        ],
        DesktopUltraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Sponsor (facultatif) — affiché « Offert par »'),
              const SizedBox(height: 8),
              TextBox(
                controller: d.sponsorNameCtrl,
                placeholder: 'Nom du sponsor',
                maxLength: 60,
                onChanged: (_) => widget.onChanged(),
              ),
              const SizedBox(height: 8),
              _imageRow(
                url: d.sponsorLogoUrl,
                busy: _uploading == 'sponsor',
                label: 'Logo du sponsor',
                onPick: () => _upload('sponsor', (u) => d.sponsorLogoUrl = u),
                onRemove: () {
                  d.sponsorLogoUrl = null;
                  widget.onChanged();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rankCard(GiftRankDraft g) {
    final i = g.rank - 1;
    return DesktopUltraCard(
      accent: g.isGift ? ArenaColors.tierGoldWarm : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${prizeRankEmoji(i)} ${prizeRankLabel(i)} place : '
                  '${g.isGift ? 'lot physique' : 'argent'}',
                ),
              ),
              const Text('🎁 Lot'),
              const SizedBox(width: 8),
              ToggleSwitch(
                checked: g.isGift,
                onChanged: (v) {
                  g.isGift = v;
                  widget.onChanged();
                },
              ),
            ],
          ),
          if (g.isGift) ...[
            const SizedBox(height: 12),
            TextBox(
              controller: g.titleCtrl,
              placeholder: 'Nom du lot (ex. console de jeu)',
              maxLength: 80,
              onChanged: (_) => widget.onChanged(),
            ),
            const SizedBox(height: 8),
            _imageRow(
              url: g.photoUrl,
              busy: _uploading == 'gift-${g.rank}',
              label: g.rank == 1
                  ? 'Photo du lot principal (mise en avant)'
                  : 'Photo du lot (facultative)',
              onPick: () => _upload('gift-${g.rank}', (u) => g.photoUrl = u),
              onRemove: () {
                g.photoUrl = null;
                widget.onChanged();
              },
            ),
            const SizedBox(height: 8),
            TextBox(
              controller: g.descriptionCtrl,
              placeholder: 'Description (facultative)',
              maxLength: 280,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => widget.onChanged(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _amount(
                    g.valueCtrl,
                    'Valeur estimée (${widget.currency}, facultative)',
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Checkbox(
                    checked: g.cashAlternativeAllowed,
                    content: const Text('Équivalent en argent possible'),
                    onChanged: (v) {
                      g.cashAlternativeAllowed = v ?? false;
                      widget.onChanged();
                    },
                  ),
                ),
              ],
            ),
            if (g.cashAlternativeAllowed) ...[
              const SizedBox(height: 8),
              _amount(
                g.cashAlternativeCtrl,
                "Montant de l'équivalent (${widget.currency})",
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _amount(TextEditingController ctrl, String placeholder) => TextBox(
        controller: ctrl,
        placeholder: placeholder,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(9),
        ],
        onChanged: (_) => widget.onChanged(),
      );

  Widget _imageRow({
    required String? url,
    required bool busy,
    required String label,
    required VoidCallback onPick,
    required VoidCallback onRemove,
  }) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 56,
            height: 56,
            color: ArenaColors.graphite,
            child: busy
                ? const Center(child: ProgressRing(strokeWidth: 2))
                : url == null
                    ? const Icon(
                        FluentIcons.photo2,
                        color: ArenaColors.silverDim,
                      )
                    : CachedNetworkImage(imageUrl: url, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
        DesktopGhostButton(
          label: url == null ? 'Ajouter' : 'Changer',
          onPressed: busy ? null : onPick,
        ),
        if (url != null) ...[
          const SizedBox(width: 8),
          DesktopGhostButton(
            label: 'Retirer',
            onPressed: busy ? null : onRemove,
          ),
        ],
      ],
    );
  }
}
