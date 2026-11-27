import 'package:flutter/material.dart';

/// The plum bar of the inner pages (the theme colors it).
class WizardAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  const WizardAppBar({super.key, required this.title});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(title: Text(title));
}
