import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/generated/app_localizations.dart';
import '../screens/shop_page_screen.dart';
import '../services/api_client.dart';
import '../state/store_config_service.dart';
import '../widgets/payment_sheet.dart' show paymentSheetSupported;
import '../widgets/settings_group.dart';
import 'bidi.dart';

/// The pages a company may publish for its customers.
enum ShopPage {
  terms('TERMS_OF_USE'),
  privacy('PRIVACY_POLICY'),
  faq('FAQ');

  final String key;
  const ShopPage(this.key);
}

void _say(ScaffoldMessengerState messenger, String text) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Opens the company's page in the app's language, or says it is not there.
Future<void> openShopPage(
    BuildContext context, ShopPage page, String title) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final url = await context.read<ApiClient>().shopPageUrl(page.key,
        lang: Localizations.localeOf(context).languageCode,
        storeId: storeConfigService.storeId);
    if (!context.mounted) return;
    if (url == null) {
      showNotImplemented(context);
    } else if (paymentSheetSupported) {
      // The same platforms that have a web view; the rest use the browser.
      await navigator.push(MaterialPageRoute(
          builder: (_) => ShopPageScreen(title: title, url: url)));
    } else if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      _say(messenger, l10n.couldNotOpen);
    }
  } catch (_) {
    _say(messenger, l10n.couldNotOpen);
  }
}

/// The ways the company can be reached; only those it has filled in.
Future<void> showSupportContact(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final ({String? phone, String? whatsapp, String? email}) support;
  try {
    support = await context.read<ApiClient>().supportContact();
  } catch (_) {
    _say(messenger, l10n.couldNotOpen);
    return;
  }
  if (!context.mounted) return;
  final (:phone, :whatsapp, :email) = support;
  if (phone == null && whatsapp == null && email == null) {
    showNotImplemented(context);
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    builder: (sheet) {
      Widget way(IconData icon, String label, String value, Uri link) =>
          ListTile(
            leading: Icon(icon),
            title: Text(label),
            subtitle: Text(isolate(value)),
            onTap: () async {
              Navigator.of(sheet).pop();
              var opened = false;
              try {
                opened = await launchUrl(link,
                    mode: LaunchMode.externalApplication);
              } catch (_) {}
              if (!opened) _say(messenger, l10n.couldNotOpen);
            },
          );
      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (phone != null)
            way(Icons.call_outlined, l10n.supportCall, phone,
                Uri(scheme: 'tel', path: phone.replaceAll(' ', ''))),
          if (whatsapp != null)
            way(
                Icons.chat_outlined,
                l10n.supportWhatsapp,
                whatsapp,
                Uri.https(
                    'wa.me', '/${whatsapp.replaceAll(RegExp(r'[^0-9]'), '')}')),
          if (email != null)
            way(Icons.mail_outline, l10n.supportEmail, email,
                Uri(scheme: 'mailto', path: email)),
        ]),
      );
    },
  );
}
