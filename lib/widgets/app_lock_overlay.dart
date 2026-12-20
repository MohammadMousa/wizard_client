import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../state/app_lock.dart';
import '../state/auth_service.dart';

/// Covers every screen while [appLock] is locked. Sits above the Navigator.
class AppLockOverlay extends StatelessWidget {
  final Widget child;
  const AppLockOverlay({required this.child, super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: appLock,
        builder: (context, _) => Stack(children: [
          // Kept alive underneath, but out of reach.
          ExcludeFocus(excluding: appLock.locked, child: child),
          if (appLock.locked) const Positioned.fill(child: _LockScreen()),
        ]),
      );
}

class _LockScreen extends StatefulWidget {
  const _LockScreen();

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  void _unlock() {
    if (mounted) appLock.unlock(AppLocalizations.of(context)!.biometricReason);
  }

  /// The way out when the check cannot be passed: sign out, then sign in
  /// with the account itself.
  Future<void> _usePassword() async {
    final api = context.read<ApiClient>();
    await authService.logout(api);
    navigatorKey.currentState
        ?.pushNamedAndRemoveUntil(Routes.login, (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.lock_outline, size: 56, color: scheme.primary),
          const SizedBox(height: 16),
          Text(l10n.appLocked, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 24),
          FilledButton.icon(
              onPressed: _unlock,
              icon: const Icon(Icons.fingerprint),
              label: Text(l10n.appUnlock)),
          const SizedBox(height: 8),
          TextButton(onPressed: _usePassword, child: Text(l10n.appUsePassword)),
        ]),
      ),
    );
  }
}
