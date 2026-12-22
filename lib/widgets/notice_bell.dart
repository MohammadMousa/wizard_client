import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../state/auth_service.dart';
import '../state/notice_service.dart';

/// A bell with the count of unread notices, for the headers. Nothing when
/// signed out.
class NoticeBell extends StatelessWidget {
  final Color color;
  const NoticeBell({super.key, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    if (!context.watch<AuthService>().isLoggedIn) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: noticeService,
      builder: (context, _) => _bell(context, noticeService.unread),
    );
  }

  Widget _bell(BuildContext context, int unread) {
    return Tooltip(
      message: AppLocalizations.of(context)!.noticesTitle,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => Navigator.of(context).pushNamed(Routes.notices),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Badge(
            isLabelVisible: unread > 0,
            label: Text(unread > 9 ? '9+' : '$unread'),
            child: Icon(Icons.notifications_none, color: color, size: 22),
          ),
        ),
      ),
    );
  }
}
