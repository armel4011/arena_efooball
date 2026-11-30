import 'package:arena/core/router/user_router.dart';
import 'package:go_router/go_router.dart';

/// Quitte le splash s'il est encore affiché ; `true` s'il a fallu le faire.
///
/// Le splash appelle `go('/')` après 2,5 à 5,3 s, ce qui remplace toute la
/// pile : un écran empilé par-dessus lui disparaîtrait avec. Le démonter
/// d'abord rend ce `go` différé sans effet (il vérifie être encore affiché).
bool leaveIntroIfNeeded(GoRouter router) {
  final current = router.routerDelegate.currentConfiguration;
  if (current.isNotEmpty && current.uri.path != UserRoutes.intro) return false;
  router.go(UserRoutes.home);
  return true;
}

/// Empile [location] sans risque d'être effacé par la fin du splash.
void pushAboveHome(GoRouter router, String location) {
  leaveIntroIfNeeded(router);
  router.push<void>(location);
}
