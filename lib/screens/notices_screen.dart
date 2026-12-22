import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/app_notice.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../state/notice_service.dart';
import '../utils/locale_name.dart';
import '../widgets/page_column.dart';

/// The customer's notifications, newest first. Opening one marks it read
/// and, when it is about an order, opens that order.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => noticeService.refresh(context.read<ApiClient>()));
  }

  void _open(AppNotice notice) {
    final api = context.read<ApiClient>();
    noticeService.markRead(api, notice);
    final order = notice.orderId;
    if (order != null) {
      Navigator.of(context).pushNamed(Routes.invoice, arguments: order);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final service = noticeService;
    final scheme = Theme.of(context).colorScheme;

    Widget body() {
      if (!service.loaded) {
        return Center(
            child: service.failed
                ? Text(l10n.noticesFailed)
                : const CircularProgressIndicator());
      }
      if (service.items.isEmpty) {
        return Center(
            child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l10n.noticesEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.outline))));
      }
      return RefreshIndicator(
        onRefresh: () => service.refresh(context.read<ApiClient>()),
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: service.items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final n = service.items[i];
            final when = n.createdAt?.toLocal();
            return Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                onTap: () => _open(n),
                leading: Icon(
                    n.unread
                        ? Icons.notifications_active
                        : Icons.notifications_none,
                    color: n.unread ? scheme.primary : scheme.outline),
                title: Text(localeName(n.title, lang),
                    style: TextStyle(
                        fontWeight:
                            n.unread ? FontWeight.w700 : FontWeight.w500)),
                subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      Text(localeName(n.body, lang)),
                      if (when != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                              MaterialLocalizations.of(context)
                                  .formatShortDate(when),
                              style: TextStyle(
                                  fontSize: 12, color: scheme.outline)),
                        ),
                    ]),
                isThreeLine: true,
              ),
            );
          },
        ),
      );
    }

    return ListenableBuilder(
      listenable: noticeService,
      builder: (context, _) => _page(context, l10n, lang, scheme, body),
    );
  }

  Widget _page(BuildContext context, AppLocalizations l10n, String lang,
      ColorScheme scheme, Widget Function() body) {
    final service = noticeService;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.noticesTitle),
        actions: [
          if (service.unread > 0)
            TextButton(
                onPressed: () =>
                    service.markAllRead(context.read<ApiClient>()),
                child: Text(l10n.noticesMarkAll,
                    style: const TextStyle(color: Colors.white))),
        ],
      ),
      body: PageColumn(child: body()),
    );
  }
}
