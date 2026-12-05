import 'package:arena/core/router/admin_desktop_router.dart';
import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/core/utils/supported_countries.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_competitions_repository.dart';
import 'package:arena/data/repositories/admin/payment_collectors_repository.dart'
    show PaymentCollector, collectorsListProvider;
import 'package:arena/data/repositories/game_settings_repository.dart';
import 'package:arena/features_admin_desktop/competitions/desktop_competition_visuals.dart';
import 'package:arena/features_admin_desktop/competitions/desktop_gift_prizes_section.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_shared/admin/competition_draft.dart';
import 'package:arena/features_shared/admin/gift_prize_draft.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/competition_description_templates.dart';
import 'package:arena/features_shared/payment_operator_templates.dart';
import 'package:arena/features_shared/payment_option_draft.dart';
import 'package:arena/features_shared/prize_ranks.dart';
import 'package:arena/features_shared/prize_templates.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

part 'desktop_create_competition_widgets.dart';
part 'desktop_create_competition_steps.dart';
part 'desktop_create_competition_steps_b.dart';
part 'desktop_create_competition_logic.dart';

// `prizeBlocks` (blocs de récompenses) est partagé avec le wizard mobile via
// `features_shared/admin/competition_draft.dart` (source unique).

// V1.0 : paiement d'inscription disponible UNIQUEMENT au Cameroun (XAF).
// XOF / USD (autres pays) reviendront dans une version ultérieure.
const List<String> _currencies = ['XAF'];
const List<int> _maxPlayersOptions = [2, 4, 8, 16, 32, 64, 128, 256, 512];
const List<int> _intervalOptions = [30, 60, 120, 240, 1440];

/// Wizard desktop de création / édition de compétition : fil d'étapes
/// cliquables en haut, formulaire de l'étape courante dessous.
///
/// Réutilise [AdminCompetitionsRepository] (create / update) et
/// [adminAuditLogRepositoryProvider]. Même logique de soumission que le
/// wizard mobile (`CreateCompetitionPage`).
class DesktopCreateCompetitionPage extends ConsumerStatefulWidget {
  const DesktopCreateCompetitionPage({this.editing, super.key});

  /// Compétition à modifier — `null` en mode création.
  final Competition? editing;

  @override
  ConsumerState<DesktopCreateCompetitionPage> createState() =>
      _DesktopCreateCompetitionPageState();
}

class _DesktopCreateCompetitionPageState
    extends ConsumerState<DesktopCreateCompetitionPage>
    with _SubmitAndCompute, _StepBuilders, _StepBuildersB {
  static const _stepCount = 6;
  int _step = 0;
  @override
  bool _submitting = false;
  @override
  String? _error;

  /// Id de la compétition créée (mode création) — mémorisé après un `create()`
  /// réussi pour que le retry après un échec partiel (options) NE recrée PAS la
  /// compétition (anti-duplication / orpheline).
  @override
  String? _createdId;

  /// Compétition « amicale » (sans cagnotte) — parité avec le toggle mobile.
  @override
  bool _noReward = false;

  // Étape « Pays » ───────────────────────────────────────────────────
  @override
  String _countryCode = 'CM';
  @override
  final List<PaymentDraftCountry> _paymentCountries = [];
  @override
  bool _paymentOptionsLoading = false;

  // Form state ──────────────────────────────────────────────────────
  @override
  final _nameCtrl = TextEditingController();
  @override
  final _descCtrl = TextEditingController();
  @override
  GameType _game = GameType.efootball;
  @override
  TournamentFormat _format = TournamentFormat.singleElimination;
  @override
  int _maxPlayers = 16;
  @override
  DateTime? _startDate;
  @override
  final _entryFeeCtrl = TextEditingController(text: '0');
  @override
  String _currency = 'XAF';
  @override
  final _commissionXafCtrl = TextEditingController(text: '0');
  @override
  final List<TextEditingController> _topShareCtrls = [
    TextEditingController(text: '50'),
    TextEditingController(text: '25'),
    TextEditingController(text: '15'),
    TextEditingController(text: '10'),
  ];
  // Dimensionné sur `prizeBlocks` pour suivre l'ajout d'un palier (65-128).
  @override
  final List<TextEditingController> _blockShareCtrls = List.generate(
    prizeBlocks.length,
    (_) => TextEditingController(text: '0'),
  );
  @override
  int _rewardedCount = 4;

  /// Lots physiques du top 4 + sponsor (brouillon partagé avec le mobile).
  @override
  final GiftPrizesDraft _gifts = GiftPrizesDraft();
  @override
  bool _publishNow = true;
  @override
  bool _autoGenerateBracket = true;
  @override
  int _matchIntervalMinutes = 60;
  @override
  bool _customIntervalMode = false;
  @override
  final _customIntervalCtrl = TextEditingController();
  @override
  bool _thirdPlaceMatch = false;
  @override
  final _referralQuotaCtrl = TextEditingController(text: '0');
  @override
  final _roundIntervalsCtrl = TextEditingController();
  @override
  final _groupCountCtrl = TextEditingController(text: '4');
  @override
  final _qualifiersPerGroupCtrl = TextEditingController(text: '2');
  @override
  final _androidStoreUrlCtrl = TextEditingController();
  @override
  final _iosStoreUrlCtrl = TextEditingController();

  @override
  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final c = widget.editing;
    if (c == null) {
      // Création : pré-remplit la description avec le pitch standard du jeu
      // par défaut (modifiable). Parité avec le wizard mobile.
      _descCtrl.text = kDefaultDescriptionTemplates[_game] ?? '';
      return;
    }
    _nameCtrl.text = c.name;
    _descCtrl.text = c.description ?? '';
    _game = c.game;
    _format = c.format;
    _maxPlayers = c.maxPlayers;
    // Le serveur renvoie de l'UTC : sans toLocal(), le formulaire affichait
    // et réenregistrait l'heure UTC comme heure locale (décalage d'1 h à
    // Douala à chaque modification).
    _startDate = c.startDate.toLocal();
    _countryCode = c.countryCode;
    _entryFeeCtrl.text = c.registrationFee == c.registrationFee.roundToDouble()
        ? c.registrationFee.round().toString()
        : c.registrationFee.toString();
    _currency = c.registrationCurrency;
    _loadPaymentOptions(c.id);
    final commissionXaf = c.commissionXaf;
    _commissionXafCtrl.text = commissionXaf == commissionXaf.roundToDouble()
        ? commissionXaf.round().toString()
        : commissionXaf.toString();
    _autoGenerateBracket = c.autoGenerateBracket;
    _matchIntervalMinutes = c.matchIntervalMinutes;
    _customIntervalMode = !_intervalOptions.contains(c.matchIntervalMinutes);
    if (_customIntervalMode) {
      _customIntervalCtrl.text = c.matchIntervalMinutes.toString();
    }
    _thirdPlaceMatch = c.thirdPlaceMatch;
    _referralQuotaCtrl.text = c.referralQuota.toString();
    if (c.roundIntervals != null && c.roundIntervals!.isNotEmpty) {
      _roundIntervalsCtrl.text = c.roundIntervals!.join(',');
    }
    _groupCountCtrl.text =
        (c.formatConfig['group_count'] as num?)?.toInt().toString() ?? '4';
    _qualifiersPerGroupCtrl.text =
        (c.formatConfig['qualifiers_per_group'] as num?)?.toInt().toString() ??
            '2';
    _androidStoreUrlCtrl.text = c.androidStoreUrl ?? '';
    _iosStoreUrlCtrl.text = c.iosStoreUrl ?? '';
    final dist = c.prizeDistribution;
    // Compétition amicale (aucune part de cagnotte) → coche « sans récompense »
    // pour ne PAS la transformer en récompensée au save.
    _noReward = dist.isEmpty && !c.hasGifts;
    _rewardedCount = _snapRewardedCount(dist.length);
    _gifts.loadFrom(c);
    final topCount = _rewardedCount < 4 ? _rewardedCount : 4;
    for (var i = 0; i < topCount && i < dist.length; i++) {
      _topShareCtrls[i].text = dist[i].toString();
    }
    for (var b = 0; b < prizeBlocks.length; b++) {
      final block = prizeBlocks[b];
      if (_rewardedCount < block.lastRank) break;
      final firstIndex = block.lastRank - block.size;
      if (firstIndex < dist.length) {
        _blockShareCtrls[b].text = dist[firstIndex].toString();
      }
    }
  }

  static int _snapRewardedCount(int length) {
    var snapped = kRewardedRankOptions.first;
    for (final opt in kRewardedRankOptions) {
      if (opt <= length) snapped = opt;
    }
    return snapped;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _entryFeeCtrl.dispose();
    _commissionXafCtrl.dispose();
    _referralQuotaCtrl.dispose();
    _customIntervalCtrl.dispose();
    _roundIntervalsCtrl.dispose();
    _groupCountCtrl.dispose();
    _qualifiersPerGroupCtrl.dispose();
    _androidStoreUrlCtrl.dispose();
    _iosStoreUrlCtrl.dispose();
    _gifts.dispose();
    for (final c in _topShareCtrls) {
      c.dispose();
    }
    for (final c in _blockShareCtrls) {
      c.dispose();
    }
    for (final country in _paymentCountries) {
      country.dispose();
    }
    super.dispose();
  }

  /// Charge les options de paiement existantes (mode édition) et reconstruit
  /// les brouillons groupés par pays. Best-effort.
  Future<void> _loadPaymentOptions(String competitionId) async {
    setState(() => _paymentOptionsLoading = true);
    try {
      final options = await ref
          .read(adminCompetitionsRepositoryProvider)
          .fetchPaymentOptions(competitionId);
      if (!mounted) return;
      final drafts = paymentDraftsFromOptions(options);
      setState(() {
        _paymentCountries
          ..clear()
          ..addAll(drafts);
        _paymentOptionsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _paymentOptionsLoading = false);
    }
  }

  bool _stepValid(int step) =>
      canAdvanceCompetitionStep(
        step: step,
        name: _nameCtrl.text,
        startDate: _startDate,
        maxPlayers: _maxPlayers,
        entryFeeText: _entryFeeCtrl.text,
        paymentCountries: _paymentCountries,
      ) &&
      (step != 2 || _noReward || _gifts.error(_rewardedCount) == null);

  bool get _canAdvance => _stepValid(_step);

  /// Rail borné : on peut TOUJOURS revenir en arrière ; on ne peut sauter en
  /// AVANT que si toutes les étapes intermédiaires sont valides (sinon on
  /// pourrait atteindre le Récap et « Créer » une compétition incomplète).
  bool _canJumpTo(int target) {
    if (target <= _step) return true;
    for (var s = 0; s < target; s++) {
      if (!_stepValid(s)) return false;
    }
    return true;
  }

  static const _stepTitles = [
    'Infos',
    'Format',
    'Récompenses',
    'Frais',
    'Pays',
    'Récap',
  ];

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: DesktopPageTitle(
        _isEditing ? 'MODIFIER LA COMPÉTITION' : 'NOUVELLE COMPÉTITION',
        padding: kDesktopPageInsets.copyWith(bottom: ArenaSpacing.md),
      ),
      content: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ArenaDesktop.pagePadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StepsRail(
              steps: _stepTitles,
              current: _step,
              canTap: _canJumpTo,
              onTap: (i) {
                if (_canJumpTo(i)) setState(() => _step = i);
              },
            ),
            const SizedBox(height: ArenaSpacing.md),
            Expanded(child: _buildRightPanel()),
          ],
        ),
      ),
    );
  }

  Widget _buildRightPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: 8, bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  InfoBar(
                    title: const Text('Échec de la soumission'),
                    content: Text(_error!),
                    severity: InfoBarSeverity.error,
                    onClose: () => setState(() => _error = null),
                  ),
                  const SizedBox(height: 16),
                ],
                _stepContent(),
              ],
            ),
          ),
        ),
        const Divider(),
        const SizedBox(height: 12),
        Row(
          children: [
            DesktopGhostButton(
              label: '← Retour',
              large: true,
              onPressed: _step > 0 ? () => setState(() => _step--) : null,
            ),
            const Spacer(),
            if (_submitting)
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: ProgressRing(strokeWidth: 2.5),
                ),
              ),
            DesktopCta(
              label: _nextLabel(),
              large: true,
              onPressed: !_canAdvance || _submitting
                  ? null
                  : (_step < _stepCount - 1
                      ? () => setState(() => _step++)
                      : _submit),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  String _nextLabel() {
    if (_step < _stepCount - 1) return 'Suivant →';
    if (_isEditing) return 'Enregistrer';
    return _publishNow ? 'Créer et publier' : 'Sauver en brouillon';
  }

  Widget _stepContent() {
    switch (_step) {
      case 0:
        return _buildInfosStep();
      case 1:
        return _buildFormatStep();
      case 2:
        return _buildPrizesStep();
      case 3:
        return _buildFeesStep();
      case 4:
        return _buildCountryStep();
      default:
        return _buildReviewStep();
    }
  }
}
