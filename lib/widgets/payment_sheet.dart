import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/generated/app_localizations.dart';

/// Whether the payment page can be shown inside the app. Not on the web, where
/// the providers' pages refuse to load in a frame, nor on desktop, which has no
/// web view; both keep opening the page in the browser.
bool get paymentSheetSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// The provider's hosted payment page (Stripe, MyFatoorah, ...) in a sheet over
/// the invoice, so the customer stays in the app.
///
/// The sheet only shows the page and never decides whether it was paid. The
/// invoice keeps asking the server, and closes the sheet once the order is paid.
Future<void> showPaymentSheet(BuildContext context, Uri url) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragging would fight with scrolling the page.
    enableDrag: false,
    isDismissible: false,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: _PaymentSheet(url: url),
    ),
  );
}

class _PaymentSheet extends StatefulWidget {
  final Uri url;
  const _PaymentSheet({required this.url});

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onNavigationRequest: _onNavigation,
      ))
      ..loadRequest(widget.url);
  }

  /// A bank or wallet app link can't load in the web view: hand it to the
  /// device.
  Future<NavigationDecision> _onNavigation(NavigationRequest request) async {
    final uri = Uri.tryParse(request.url);
    if (uri == null || const ['http', 'https', 'about', 'data'].contains(uri.scheme)) {
      return NavigationDecision.navigate;
    }
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No app for it; the page stays as it is.
    }
    return NavigationDecision.prevent;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      // Keeps the field being typed in above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 4),
            child: Row(
              children: [
                const Icon(Icons.lock_outline, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.paymentSheetTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
    );
  }
}
