import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../state/notice_service.dart';
import '../utils/save_file.dart';
import '../state/order_flow_controller.dart';
import '../widgets/delete_account_dialog.dart';
import '../services/app_info.dart';
import '../services/local_prefs.dart';
import '../state/app_lock.dart';
import '../state/auth_service.dart';
import '../state/browsing_mode_service.dart';
import '../state/locale_service.dart';
import '../state/permission_service.dart';
import '../state/store_config_service.dart';
import '../state/theme_service.dart';
import '../utils/shop_info.dart';
import '../utils/store_rating.dart';
import '../widgets/page_column.dart';
import '../widgets/server_connection_panel.dart';
import '../widgets/settings_group.dart';
import '../widgets/user_avatar.dart';
import 'sessions_screen.dart';

/// Version, build and session details as plain text, for the Settings
/// header popup and for pasting into a bug report.
String sessionInfoText() {
  final username = authService.username ?? '—';
  final storeSlug = storeConfigService.storeSlug ?? '—';
  final host = AppConfig.apiBaseUrlLabel;
  final mode = browsingModeService.mode.name;
  final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
  final screen = view == null
      ? '—'
      : '${view.physicalSize.width.round()}x${view.physicalSize.height.round()} px '
          '@ ${view.devicePixelRatio.toStringAsFixed(2)}x = '
          '${(view.physicalSize.width / view.devicePixelRatio).round()}x'
          '${(view.physicalSize.height / view.devicePixelRatio).round()} dp';
  return 'user:    $username\n'
      'store:   $storeSlug\n'
      'host:    $host\n'
      'mode:    $mode\n'
      'screen:  $screen\n'
      'version: ${AppInfo.version}\n'
      'build:   ${AppInfo.buildNumber}\n'
      'built:   ${AppInfo.buildTime}';
}

Future<void> showSessionInfoDialog(BuildContext context) async {
  final text = sessionInfoText();
  var copied = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Session info'),
        content: SingleChildScrollView(
          child: SelectableText(
            text,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              setDialogState(() => copied = true);
            },
            child: Text(copied ? 'Copied' : 'Copy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

/// The customer's settings: account, preferences, notifications, privacy and
/// help, in two columns on a wide screen. Staff also see the developer part.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _loggingOut = false;

  /// The customer's saved choice for order updates; null until it loads, or
  /// when the account has none (staff).
  bool? _orderUpdates;

  /// Saved cards are shown only when the company takes Stripe or the
  /// customer already has some.
  bool _showCards = false;

  @override
  void initState() {
    super.initState();
    final token = authService.token;
    if (token != null) {
      context
          .read<ApiClient>()
          .noticePreferences(token)
          .then((p) {
            if (mounted) setState(() => _orderUpdates = p['orderUpdates']);
          })
          .catchError((_) {});
      _checkCards(token);
    }
  }

  Future<void> _checkCards(String token) async {
    final api = context.read<ApiClient>();
    try {
      final cards = await api.savedCards(token);
      var show = cards.isNotEmpty;
      if (!show) {
        final storeId =
            authService.sessionStoreId ?? storeConfigService.storeId;
        final methods = await api.getPaymentMethods(
            mode: browsingModeService.mode.name.toUpperCase(),
            storeId: storeId);
        show = methods.any((m) => m.key == 'stripe');
      }
      if (mounted) setState(() => _showCards = show);
    } catch (_) {}
  }

  Future<void> _setOrderUpdates(bool value, AppLocalizations l10n) async {
    final token = authService.token;
    if (token == null) return;
    final before = _orderUpdates;
    setState(() => _orderUpdates = value);
    try {
      final saved = await context
          .read<ApiClient>()
          .noticePreferences(token, changes: {'orderUpdates': value});
      if (mounted) setState(() => _orderUpdates = saved['orderUpdates'] ?? value);
    } catch (_) {
      if (!mounted) return;
      setState(() => _orderUpdates = before);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.noticesPrefFailed)));
    }
  }

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    final api = context.read<ApiClient>();
    final navigator = Navigator.of(context);
    await authService.logout(api);
    authService.resolveDefaultStore(api); // fire-and-forget
    navigator.pushNamedAndRemoveUntil(Routes.landing, (r) => false);
  }

  /// Fetches everything the shop holds about the customer and hands it over
  /// as my-data.json (a download on the web, the share sheet on a phone).
  Future<void> _downloadData(AppLocalizations l10n) async {
    final token = authService.token;
    if (token == null) return;
    final api = context.read<ApiClient>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final json = await api.exportMyData(token);
      await saveTextFile('my-data.json', json);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportFailed)));
    }
  }

  Future<void> _toggleLock(AppLocalizations l10n) async {
    await appLock.setEnabled(!appLock.enabled, l10n.biometricReason);
    if (mounted) setState(() {});
  }

  void _open(String route) => Navigator.of(context).pushNamed(route);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthService>();
    auth.loadFirstName(context.read<ApiClient>());
    final locale = context.watch<LocaleService>().locale;
    final themeMode = context.watch<ThemeService>().mode;
    final developer = context.watch<PermissionService>().canOpenDevTools ||
        ModalRoute.of(context)?.settings.arguments == Routes.settingsByScanArg;
    // Shopping mode offers no account screens (see the route guard).
    final account =
        context.watch<BrowsingModeService>().mode != BrowsingMode.shopping;
    final loggedIn = auth.isLoggedIn;
    final shipping = LocalPrefs.defaultShippingMethod ?? 'PICKUP';


    final groups = <Widget>[
      if (account)
        SettingsGroup(title: l10n.settingsAccount, children: [
          if (loggedIn) ...[
            SettingsRow(
                icon: Icons.location_on_outlined,
                label: l10n.addressesTitle,
                onTap: () => _open(Routes.addresses)),
            SettingsRow(
                icon: Icons.receipt_long_outlined,
                label: l10n.navOrders,
                onTap: () => _open(Routes.orders)),
            if (_showCards)
              SettingsRow(
                  icon: Icons.credit_card_outlined,
                  label: l10n.settingsPaymentMethods,
                  onTap: () => _open(Routes.cards)),
            SettingsRow(
                icon: Icons.devices_outlined,
                label: l10n.sessionsTitle,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const SessionsScreen()))),
          ],
          SettingsRow(
              icon: Icons.storefront_outlined,
              label: l10n.profileChangeStore,
              onTap: () => _open(Routes.storePicker)),
        ]),
      SettingsGroup(title: l10n.settingsPreferences, children: [
        SettingsRow(
          icon: Icons.language_outlined,
          label: l10n.settingsLanguage,
          control: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(value: 'ar', label: Text('العربية')),
            ],
            selected: {locale.languageCode},
            onSelectionChanged: (s) => localeService.setLocale(Locale(s.first)),
          ),
        ),
        SettingsRow(
          icon: Icons.contrast,
          label: l10n.settingsAppearance,
          control: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined),
                  tooltip: l10n.themeLight),
              ButtonSegment(
                  value: ThemeMode.system, label: Text(l10n.themeAuto)),
              ButtonSegment(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined),
                  tooltip: l10n.themeDark),
            ],
            selected: {themeMode},
            onSelectionChanged: (s) => themeService.setMode(s.first),
          ),
        ),
        if (account)
          SettingsRow(
            icon: Icons.local_shipping_outlined,
            label: l10n.settingsDefaultMethod,
            control: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'PICKUP', label: Text(l10n.shipPickup)),
                ButtonSegment(
                    value: 'FREE_SHIPPING', label: Text(l10n.settingsDelivery)),
              ],
              selected: {shipping},
              onSelectionChanged: (s) async {
                await LocalPrefs.setDefaultShippingMethod(s.first);
                if (mounted) setState(() {});
              },
            ),
          ),
      ]),
      // Offers and cart reminders have nothing to send yet, so they are not
      // shown.
      if (account && loggedIn)
        SettingsGroup(title: l10n.settingsNotifications, children: [
          SettingsRow(
            icon: Icons.notifications_none,
            label: l10n.noticesTitle,
            onTap: () => _open(Routes.notices),
            control: Row(mainAxisSize: MainAxisSize.min, children: [
              ListenableBuilder(
                listenable: noticeService,
                builder: (_, __) => noticeService.unread > 0
                    ? Badge(label: Text('${noticeService.unread}'))
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right),
            ]),
          ),
          if (_orderUpdates != null)
            SettingsRow(
              icon: Icons.inventory_2_outlined,
              label: l10n.notifyOrders,
              onTap: () => _setOrderUpdates(!_orderUpdates!, l10n),
              control: Switch(
                  value: _orderUpdates!,
                  onChanged: (v) => _setOrderUpdates(v, l10n)),
            ),
        ]),
      if (account && loggedIn)
        SettingsGroup(title: l10n.settingsPrivacy, children: [
          if (appLock.supported)
            SettingsRow(
              icon: Icons.fingerprint,
              label: l10n.settingsBiometric,
              onTap: () => _toggleLock(l10n),
              control: Switch(
                  value: appLock.enabled,
                  onChanged: (_) => _toggleLock(l10n)),
            ),
          SettingsRow(
              icon: Icons.download_outlined,
              label: l10n.settingsDownloadData,
              onTap: () => _downloadData(l10n)),
          SettingsRow(
              icon: Icons.delete_outline,
              label: l10n.settingsDeleteAccount,
              destructive: true,
              onTap: () => showDeleteAccountDialog(
                  context,
                  context.read<ApiClient>(),
                  context.read<OrderFlowController>())),
        ]),
      SettingsGroup(title: l10n.settingsHelp, children: [
        SettingsRow(
            icon: Icons.support_agent_outlined,
            label: l10n.settingsSupport,
            onTap: () => showSupportContact(context)),
        SettingsRow(
            icon: Icons.help_outline,
            label: l10n.settingsFaq,
            onTap: () =>
                openShopPage(context, ShopPage.faq, l10n.settingsFaq)),
        if (canRateApp)
          SettingsRow(
              icon: Icons.star_outline,
              label: l10n.rateApp,
              onTap: () => rateApp(context)),
        if (account)
          SettingsRow(
              icon: Icons.info_outline,
              label: l10n.aboutTitle,
              onTap: () => _open(Routes.about)),
      ]),
    ];

    Widget column(Iterable<Widget> items) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final item in items)
              Padding(
                  padding: const EdgeInsets.only(bottom: 12), child: item),
          ],
        );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navSettings)),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 900;
          return PageColumn(
            maxWidth: wide ? 1040 : 640,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (account) ...[
                  _profileCard(l10n, auth),
                  const SizedBox(height: 12),
                ],
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                          child: column([
                        for (var i = 0; i < groups.length; i += 2) groups[i]
                      ])),
                      const SizedBox(width: 16),
                      Expanded(
                          child: column([
                        for (var i = 1; i < groups.length; i += 2) groups[i]
                      ])),
                    ],
                  )
                else
                  column(groups),
                if (loggedIn && account)
                  Center(
                    child: OutlinedButton(
                      onPressed: _loggingOut ? null : _logout,
                      child: Text(l10n.profileLogout),
                    ),
                  ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    'Wizard ${AppInfo.version} (${AppInfo.buildNumber})',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.outline),
                  ),
                ),
                if (developer) ...[
                  const Divider(height: 40),
                  SettingsGroup(children: [
                    SettingsRow(
                        icon: Icons.error_outline,
                        label: 'Session info',
                        onTap: () => showSessionInfoDialog(context)),
                  ]),
                  const SizedBox(height: 16),
                  const ServerConnectionPanel(),
                ],
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _profileCard(AppLocalizations l10n, AuthService auth) {
    final scheme = Theme.of(context).colorScheme;
    final loggedIn = auth.isLoggedIn;
    // A Telegram account's generated username means nothing to its owner.
    final username = auth.username ?? '';
    final title = !loggedIn
        ? l10n.profileGuestMessage
        : auth.profileTitle ??
            (username.startsWith('tg-') ? l10n.telegramAccount : username);
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: UserAvatar(
          radius: 24,
          resourceId: auth.avatarResourceId,
          letter: auth.avatarLetter,
          background: scheme.primaryContainer,
          foreground: scheme.onPrimaryContainer,
        ),
        title: Text(title,
            style: loggedIn
                ? const TextStyle(fontWeight: FontWeight.w700)
                : const TextStyle(fontSize: 13)),
        subtitle: loggedIn ? Text(l10n.profileEditTitle) : null,
        onTap: loggedIn ? () => _open(Routes.profile) : null,
        trailing: loggedIn
            ? const Icon(Icons.chevron_right)
            : FilledButton(
                onPressed: () => _open(Routes.login),
                child: Text(l10n.profileLogin),
              ),
      ),
    );
  }
}
