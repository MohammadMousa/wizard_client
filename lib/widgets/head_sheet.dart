import 'package:flutter/material.dart';

import '../theme/brand.dart';

/// The design's page: a plum header with a white sheet sliding over it, one of
/// its top corners large.
class HeadSheet extends StatelessWidget {
  final Widget header;
  final Widget body;
  const HeadSheet({super.key, required this.header, required this.body});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    return ColoredBox(
      color: c.topbar,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: Material(
                color: c.sheet,
                clipBehavior: Clip.antiAlias,
                borderRadius: const BorderRadiusDirectional.only(
                    topStart: Radius.circular(30), topEnd: Radius.circular(12)),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A page title in the plum header.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  const PageHeader(
      {super.key, required this.title, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 12, 18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: Brand.display(context,
                          size: 26, color: Colors.white)),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle!,
                          style: TextStyle(
                              fontSize: 14,
                              color: WizardColors.of(context).headMuted)),
                    ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}
