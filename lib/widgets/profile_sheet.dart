import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../screens/sessions_screen.dart';
import '../services/api_client.dart';
import '../state/auth_service.dart';
import '../state/locale_service.dart';
import '../state/store_config_service.dart';
import '../utils/locale_name.dart';
import 'user_avatar.dart';

/// Profile bottom sheet — shown from the AppBar profile icon in Normal mode.
/// Contains: session info, language switcher, store/orders/logout actions.
class ProfileSheet extends StatefulWidget {
  const ProfileSheet({super.key});

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  bool _loggingOut = false;

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    final api = context.read<ApiClient>();
    await authService.logout(api);
    authService.resolveDefaultStore(api); // fire-and-forget
    if (mounted) {
      Navigator.of(context).pop(); // close sheet
      Navigator.of(context)
          .pushNamedAndRemoveUntil(Routes.landing, (r) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final auth = context.watch<AuthService>();
    auth.loadFirstName(context.read<ApiClient>());
    final loggedIn = authService.isLoggedIn;
    final cfg = context.watch<StoreConfigService>();
    final currentLocale = context.watch<LocaleService>().locale;
    // The branch's name in the app's language, as the home header shows it.
    final branch = localeName(cfg.storeDisplayName, currentLocale.languageCode);
    final storeId = authService.hasSelectedStore
        ? authService.sessionStoreId
        : cfg.storeId;
    final storeLabel = branch.isNotEmpty
        ? branch
        : (cfg.storeName?.isNotEmpty ?? false)
            ? cfg.storeName!
            : storeId != null
                ? l10n.profileStoreSelected
                : l10n.profileNoStoreSelected;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),

            // Avatar
            UserAvatar(
              radius: 32,
              resourceId: auth.avatarResourceId,
              letter: auth.avatarLetter,
              background: scheme.primaryContainer,
              foreground: scheme.onPrimaryContainer,
            ),
            const SizedBox(height: 12),

            // Name / guest label
            if (loggedIn) ...[
              Text(
                // The customer's name, else their phone number. A Telegram
                // account's generated username means nothing to its owner.
                auth.profileTitle ??
                    ((authService.username ?? '').startsWith('tg-')
                        ? l10n.telegramAccount
                        : authService.username ?? ''),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                storeLabel,
                style: TextStyle(color: scheme.outline, fontSize: 13),
              ),
            ] else
              Text(
                l10n.profileGuestMessage,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.outline),
              ),

            const SizedBox(height: 20),

            // Language switcher
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.language_outlined, size: 18, color: scheme.outline),
                const SizedBox(width: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'en', label: Text('EN')),
                    ButtonSegment(value: 'ar', label: Text('AR')),
                  ],
                  selected: {currentLocale.languageCode},
                  onSelectionChanged: (sel) {
                    localeService.setLocale(Locale(sel.first));
                  },
                  style: SegmentedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 8),

            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.settings_outlined, color: scheme.primary),
              title: Text(l10n.navSettings),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                final nav = Navigator.of(context);
                nav.pop();
                nav.pushNamed(Routes.settings);
              },
            ),
            if (loggedIn) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.person_outline, color: scheme.primary),
                title: Text(l10n.profileEditTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  nav.pushNamed(Routes.profile);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.storefront_outlined, color: scheme.primary),
                title: Text(l10n.profileChangeStore),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pushNamed(Routes.storePicker);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.receipt_long_outlined, color: scheme.primary),
                title: Text(l10n.navOrders),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pushNamed(Routes.orders);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.location_on_outlined, color: scheme.primary),
                title: Text(l10n.addressesTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pushNamed(Routes.addresses);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.devices_outlined, color: scheme.primary),
                title: Text(l10n.sessionsTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  nav.push(MaterialPageRoute(
                      builder: (_) => const SessionsScreen()));
                },
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: _loggingOut ? null : _logout,
                  child: _loggingOut
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.profileLogout),
                ),
              ),
            ] else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.storefront_outlined, color: scheme.primary),
                title: Text(storeLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pushNamed(Routes.storePicker);
                },
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).pushNamed(Routes.login);
                  },
                  child: Text(l10n.profileLogin),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
