import 'dart:async';

import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/friends_repository.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/avatar_palette.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/features_user/profile/country_line.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Phase 13 — `/friends/search`. Recherche par username avec debounce.
///
/// `searchByUsername` côté repo filtre déjà `is_active=true`,
/// `permanent_ban=false`, `deleted_at IS NULL` et exclut `me`. Tap sur un
/// résultat → ouvre `/profile/u/<username>` où l'utilisateur peut envoyer
/// une demande d'ami.
class FriendsSearchPage extends ConsumerStatefulWidget {
  const FriendsSearchPage({super.key});

  @override
  ConsumerState<FriendsSearchPage> createState() => _FriendsSearchPageState();
}

class _FriendsSearchPageState extends ConsumerState<FriendsSearchPage> {
  final _controller = TextEditingController();
  Timer? _debounce;
  AsyncValue<List<Profile>> _results = const AsyncValue.data([]);

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() => _results = const AsyncValue.data([]));
      return;
    }
    setState(() => _results = const AsyncValue.loading());
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(trimmed));
  }

  Future<void> _run(String query) async {
    final me = ref.read(currentSessionProvider)?.user.id;
    if (me == null) {
      setState(() => _results = const AsyncValue.data([]));
      return;
    }
    try {
      final profiles = await ref
          .read(friendsRepositoryProvider)
          .searchByUsername(query: query, me: me);
      if (!mounted) return;
      setState(() => _results = AsyncValue.data(profiles));
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _results = AsyncValue.error(e, st));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: ArenaColors.void_,
      appBar: ArenaAppBar(title: l10n.friendsSearchAppBarTitle),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: Padding(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Column(
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              onChanged: _onChanged,
              style: ArenaTypography.bodyLarge,
              decoration: InputDecoration(
                hintText: l10n.friendsSearchHint,
                prefixIcon: Icon(
                  Icons.search,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: ArenaSpacing.lg),
            Expanded(
              child: _ResultList(
                results: _results,
                query: _controller.text.trim(),
              ),
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }
}

class _ResultList extends StatelessWidget {
  const _ResultList({required this.results, required this.query});
  final String query;
  final AsyncValue<List<Profile>> results;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return results.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Text(
          l10n.friendsSearchErrorMessage(e),
          style: ArenaText.body.copyWith(color: ArenaColors.danger),
        ),
      ),
      data: (profiles) {
        if (profiles.isEmpty) {
          return SingleChildScrollView(
            child: EmptyState(
              title: l10n.friendsSearchPrompt,
              icon: Icons.person_search_outlined,
            ),
          );
        }
        return ListView.builder(
          itemCount: profiles.length,
          itemBuilder: (ctx, i) {
            final p = profiles[i];
            return Padding(
              padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
              child: _SearchRow(profile: p, query: query),
            );
          },
        );
      },
    );
  }
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({required this.profile, required this.query});
  final Profile profile;

  /// Texte cherché, mis en évidence dans le pseudo.
  final String query;

  TextSpan _highlighted(Color color) {
    final name = profile.username;
    final at = name.toLowerCase().indexOf(query.toLowerCase());
    if (query.isEmpty || at < 0 || at + query.length > name.length) {
      return TextSpan(text: name);
    }
    final end = at + query.length;
    return TextSpan(
      children: [
        TextSpan(text: name.substring(0, at)),
        TextSpan(
          text: name.substring(at, end),
          style: TextStyle(color: color),
        ),
        TextSpan(text: name.substring(end)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = AvatarPalette.colorFromHex(profile.avatarColor);
    return UltraEdgeCard(
      accent: color,
      onTap: () => context.push(UserRoutes.publicProfilePath(profile.username)),
      child: Row(
        children: [
          UltraDisc(
            color: color,
            name: profile.username,
            photoUrl: profile.avatarUrl,
          ),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  _highlighted(Theme.of(context).colorScheme.primary),
                  style: ArenaText.h1.copyWith(fontSize: 26),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                CountryLine(profile.countryCode),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
