import 'package:arena/core/legal/legal_docs.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/features_user/profile/support_options_sheet.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

/// PHASE 9.5 — "About" screen with version + legal links.
///
/// Mirrors `arena_v2.html` #28 — branded ARENA wordmark, mission card,
/// link list. Les pages légales/site sont hébergées sur `arena237.com`
/// (ouvertes via `url_launcher`) ; le lien Support ouvre le fil de support
/// in-app (« Contact / Aide »). Reachable from `SettingsPage`.
///
/// Maps to screen #28 of `arena_v2.html`.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  // Tenu à jour avec `pubspec.yaml` (version: x.y.z+build) à chaque release.
  static const _version = '1.0.12';
  static const _build = '13';

  /// Base du site vitrine déployé (cf. landing/upload-site.ps1).
  static const _siteBase = 'https://arena237.com';

  static const _links = <_AboutLink>[
    _AboutLink(
      icon: Icons.description_outlined,
      id: _AboutLinkId.cgu,
      url: LegalUrls.terms,
      external: true,
    ),
    _AboutLink(
      icon: Icons.lock_outline,
      id: _AboutLinkId.privacy,
      url: LegalUrls.privacy,
      external: true,
    ),
    _AboutLink(
      icon: Icons.gavel_outlined,
      id: _AboutLinkId.rules,
      url: LegalUrls.rules,
      external: true,
    ),
    _AboutLink(
      icon: Icons.currency_exchange,
      id: _AboutLinkId.refunds,
      url: LegalUrls.refunds,
      external: true,
    ),
    _AboutLink(
      icon: Icons.info_outline,
      id: _AboutLinkId.legalNotice,
      url: LegalUrls.legalNotice,
      external: true,
    ),
    _AboutLink(icon: Icons.support_agent, id: _AboutLinkId.support),
    _AboutLink(
      icon: Icons.public,
      id: _AboutLinkId.site,
      url: _siteBase,
      external: true,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: ArenaAppBar(title: l10n.aboutAppBarTitle),
      body: ArenaScreenBackground(
        image: ArenaVisuals.hero,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              const SizedBox(height: ArenaSpacing.xxxl * 5),
              const Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ArenaLogo(fontSize: 104, letterSpacing: 2),
                ),
              ).animate().fadeIn(duration: ArenaDurations.long).slideY(
                    begin: -0.1,
                    end: 0,
                    curve: Curves.easeOutCubic,
                  ),
              const SizedBox(height: 6),
              Text(
                l10n.aboutMadeInCameroon,
                style: ArenaText.h3.copyWith(
                  color: ArenaColors.signalBlue,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'v$_version · build $_build',
                style: ArenaText.mono.copyWith(color: ArenaColors.silver),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: ArenaSpacing.lg),
              const _MissionCard()
                  .animate(delay: 150.ms)
                  .fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.lg),
              ArenaSectionTitle(l10n.aboutLinksLabel),
              const SizedBox(height: ArenaSpacing.sm),
              const _LinksCard(links: _links)
                  .animate(delay: 250.ms)
                  .fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.xl),
              Text(
                l10n.aboutBuiltWith,
                style: ArenaText.bodyMuted,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 2),
              Text(
                'FLUTTER · SUPABASE · AGORA',
                style: ArenaText.mono.copyWith(color: ArenaColors.pearl),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                '© 2026 ARENA',
                style: ArenaText.bodyMuted,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _AboutLinkId { cgu, privacy, rules, refunds, legalNotice, support, site }

class _AboutLink {
  const _AboutLink({
    required this.icon,
    required this.id,
    this.url,
    this.external = false,
  });

  final IconData icon;
  final _AboutLinkId id;

  /// URL externe à ouvrir (null pour le Support → navigation in-app).
  final String? url;
  final bool external;

  /// Localized label for the link row.
  String labelOf(AppLocalizations l10n) {
    switch (id) {
      case _AboutLinkId.cgu:
        return l10n.aboutLinkCgu;
      case _AboutLinkId.privacy:
        return l10n.aboutLinkPrivacy;
      case _AboutLinkId.rules:
        return l10n.aboutLinkRules;
      case _AboutLinkId.refunds:
        return l10n.aboutLinkRefunds;
      case _AboutLinkId.legalNotice:
        return l10n.aboutLinkLegalNotice;
      case _AboutLinkId.support:
        return l10n.aboutLinkSupport;
      case _AboutLinkId.site:
        return l10n.aboutLinkSite;
    }
  }
}

class _MissionCard extends StatelessWidget {
  const _MissionCard();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        UltraTitle(
          l10n.aboutMissionTitle,
          size: 28,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: ArenaSpacing.sm),
        Text(
          l10n.aboutMissionBody,
          style: ArenaText.body.copyWith(fontSize: 13),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _LinksCard extends StatelessWidget {
  const _LinksCard({required this.links});
  final List<_AboutLink> links;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaRowGroup(
      indent: 48,
      children: [
        for (final link in links)
          ArenaListRow(
            icon: link.icon,
            title: link.labelOf(l10n),
            trailing: Icon(
              link.external ? Icons.open_in_new : Icons.chevron_right,
              size: 18,
              color: ArenaColors.silver,
            ),
            onTap: () => _onLinkTap(context, link),
          ),
      ],
    );
  }

  Future<void> _onLinkTap(BuildContext context, _AboutLink link) async {
    // Support → sélecteur de canaux (chat in-app + e-mail).
    if (link.id == _AboutLinkId.support) {
      await showSupportOptionsSheet(context);
      return;
    }
    // Liens légaux / site → ouverture externe (arena237.com).
    final url = link.url;
    if (url == null) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.aboutLinkComingSoon(link.labelOf(l10n)))),
      );
    }
  }
}
