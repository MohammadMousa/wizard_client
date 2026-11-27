import 'package:flutter/material.dart';

import '../router/app_router.dart';
import '../state/auth_service.dart';
import '../state/store_config_service.dart';

/// Where to go after signing in or registering: back to the screen that asked
/// for it (checkout), else home. The branch picker only when there is no branch,
/// because picking one there empties the cart.
void continueAfterSignIn(BuildContext context) {
  final returnTo = ModalRoute.of(context)?.settings.arguments as String?;
  final storeResolved =
      authService.hasSelectedStore || storeConfigService.storeId != null;
  final nav = Navigator.of(context);
  // Keep the home page underneath, so the next screen has a way back.
  bool isHome(Route<dynamic> r) => r.settings.name == Routes.landing;
  if (!storeResolved) {
    nav.pushNamedAndRemoveUntil(Routes.storePicker, isHome,
        arguments: returnTo);
  } else if (returnTo == null || returnTo == Routes.landing) {
    nav.pushNamedAndRemoveUntil(Routes.landing, (r) => false);
  } else {
    nav.pushNamedAndRemoveUntil(returnTo, isHome);
  }
}
