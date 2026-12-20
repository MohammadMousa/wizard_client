import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/generated/app_localizations.dart';
import '../services/app_info.dart';

/// Only Android has a store page so far.
bool get canRateApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Opens the app's page in Google Play, where it can be rated.
Future<void> rateApp(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = AppLocalizations.of(context)!.couldNotOpen;
  var opened = false;
  try {
    opened = await launchUrl(
        Uri.https('play.google.com', '/store/apps/details',
            {'id': AppInfo.packageName}),
        mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
}
