import 'package:flutter/material.dart';

/// Forms, receipts and lists read as one centered column on wide screens.
class PageColumn extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const PageColumn({super.key, required this.child, this.maxWidth = 720});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
}
