import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Saisie du code de room par l'HÔTE directement dans la page du match.
///
/// Le bouton flottant reste le chemin principal pendant la capture, mais il
/// peut être absent (overlay refusé, Android 15 restreint, capture arrêtée) :
/// sans ce champ, l'adversaire ne recevait jamais le code.
class HomeRoomCodeForm extends ConsumerStatefulWidget {
  const HomeRoomCodeForm({required this.match, super.key});

  final ArenaMatch match;

  @override
  ConsumerState<HomeRoomCodeForm> createState() => _HomeRoomCodeFormState();
}

class _HomeRoomCodeFormState extends ConsumerState<HomeRoomCodeForm> {
  final _ctrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final code = _ctrl.text.trim();
    if (code.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(matchRepositoryProvider)
          .sendRoomCode(matchId: widget.match.id, code: code);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).homeRoomCodeSendError),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ArenaTextField(
          controller: _ctrl,
          prefixIcon: Icons.vpn_key_outlined,
          hint: l10n.homeRoomCodeHint,
          maxLength: 20,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: ArenaSpacing.sm),
        ArenaButton(
          label: l10n.homeRoomCodeSend,
          icon: Icons.send_rounded,
          fullWidth: true,
          isLoading: _sending,
          onPressed: _ctrl.text.trim().isEmpty ? null : _send,
        ),
      ],
    );
  }
}
