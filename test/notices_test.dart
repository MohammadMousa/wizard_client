import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/router/app_router.dart';
import 'package:wizard_client/screens/notices_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/notice_service.dart';

final calls = <String>[];
var unread = 2;

ApiClient server() => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.method == 'GET') {
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'unreadCount': unread,
              'items': [
                {
                  'id': 2,
                  'type': 'ORDER_PAID',
                  'title': {'en': 'Payment received', 'ar': 'تم استلام الدفع'},
                  'body': {'en': 'We got 4.60.', 'ar': 'استلمنا 4.60.'},
                  'orderId': 'o-1',
                  'createdAt': '2026-12-22T10:00:00Z',
                  'readAt': null
                },
                {
                  'id': 1,
                  'type': 'ORDER_COD',
                  'title': {'en': 'Order placed', 'ar': 'تم تسجيل الطلب'},
                  'body': {'en': 'Pay on delivery.', 'ar': 'الدفع عند الاستلام.'},
                  'orderId': 'o-1',
                  'createdAt': '2026-12-21T10:00:00Z',
                  'readAt': '2026-12-21T11:00:00Z'
                }
              ]
            })),
            200);
      }
      return http.Response('', 204);
    }));

Future<void> open(WidgetTester tester, {String lang = 'en'}) async {
  final api = server();
  authService.token = 't';
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider.value(value: api),
      ChangeNotifierProvider.value(value: noticeService),
    ],
    child: MaterialApp(
      locale: Locale(lang),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (_) => s.name == Routes.invoice
              ? Scaffold(body: Text('invoice ${s.arguments}'))
              : const NoticesScreen()),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    calls.clear();
    unread = 2;
  });
  tearDown(() => authService.token = null);

  testWidgets('lists notices in the app language, unread first marked',
      (tester) async {
    await open(tester, lang: 'ar');
    expect(find.text('تم استلام الدفع'), findsOneWidget);
    expect(find.text('الدفع عند الاستلام.'), findsOneWidget);
    expect(find.text('تعليم الكل كمقروء'), findsOneWidget);
  });

  testWidgets('opening one marks it read and opens its order', (tester) async {
    await open(tester);
    await tester.tap(find.text('Payment received'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/notifications/2/read'));
    expect(find.text('invoice o-1'), findsOneWidget);
    expect(noticeService.unread, 1);
  });

  testWidgets('mark all read clears the count', (tester) async {
    await open(tester);
    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/notifications/read-all'));
    expect(noticeService.unread, 0);
    expect(find.text('Mark all as read'), findsNothing);
  });
}
