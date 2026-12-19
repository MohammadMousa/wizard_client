import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// One of the shop's own pages (terms, privacy, common questions) inside the
/// app. Scripts stay off: these are texts the company uploads.
class ShopPageScreen extends StatefulWidget {
  final String title;
  final Uri url;
  const ShopPageScreen({super.key, required this.title, required this.url});

  @override
  State<ShopPageScreen> createState() => _ShopPageScreenState();
}

class _ShopPageScreenState extends State<ShopPageScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
      ))
      ..loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          child: Column(children: [
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(child: WebViewWidget(controller: _controller)),
          ]),
        ),
      );
}
