import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';

/// "Not available yet", for rows whose feature does not exist so far.
void showNotImplemented(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(AppLocalizations.of(context)!.notImplemented),
      duration: const Duration(seconds: 2),
    ));
}

/// A heading and a card of rows.
class SettingsGroup extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  const SettingsGroup({super.key, this.title, required this.children});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 6),
              child: Text(title!,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      );
}

/// One row: icon, label, and either a chevron or a [control]. A wide control
/// drops under the label on a narrow card.
class SettingsRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Widget? control;
  final bool destructive;

  const SettingsRow({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.control,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : null;
    final head = Row(children: [
      Icon(icon, size: 22, color: color ?? scheme.primary),
      const SizedBox(width: 14),
      Expanded(child: Text(label, style: TextStyle(color: color))),
    ]);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: LayoutBuilder(builder: (context, box) {
            final control = this.control;
            if (control == null) {
              return Row(children: [
                Expanded(child: head),
                if (onTap != null && !destructive)
                  Icon(Icons.chevron_right, color: scheme.outline),
              ]);
            }
            if (box.maxWidth < 420 && control is! Switch) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  head,
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.only(start: 36, top: 8),
                    child: control,
                  ),
                ],
              );
            }
            return Row(children: [Expanded(child: head), control]);
          }),
        ),
      ),
    );
  }
}
