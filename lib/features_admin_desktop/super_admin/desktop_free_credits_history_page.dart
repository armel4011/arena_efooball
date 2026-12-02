import 'package:arena/features_admin/super_admin/super_admin_free_credits_history.dart'
    show FreeCreditsHistoryList;
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';

/// Console Windows : historique des compétitions gratuites avec récompense
/// d'un joueur (`/super/free-credits/:userId`).
class DesktopFreeCreditsHistoryPage extends StatelessWidget {
  const DesktopFreeCreditsHistoryPage({
    required this.userId,
    this.username,
    super.key,
  });

  final String userId;
  final String? username;

  @override
  Widget build(BuildContext context) {
    return DeskPage(
      title: username == null ? 'HISTORIQUE' : 'HISTORIQUE · $username',
      child: FreeCreditsHistoryList(userId: userId, padding: kDeskListPadding),
    );
  }
}
