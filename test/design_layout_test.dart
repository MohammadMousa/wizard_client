import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/models/product.dart';
import 'package:wizard_client/screens/cart_screen.dart';
import 'package:wizard_client/screens/orders_screen.dart';
import 'package:wizard_client/state/catalog_service.dart';
import 'package:wizard_client/widgets/cart_bar.dart';
import 'package:wizard_client/widgets/product_detail_sheet.dart';
import 'package:wizard_client/screens/browse_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/browsing_mode_service.dart';
import 'package:wizard_client/state/locale_service.dart';
import 'package:wizard_client/state/order_flow_controller.dart';
import 'package:wizard_client/state/store_config_service.dart';
import 'package:wizard_client/state/theme_service.dart';
import 'package:wizard_client/web_layout/web_cart_panel.dart';
import 'package:wizard_client/theme/brand.dart';
import 'package:wizard_client/screens/home_screen.dart';
import 'package:wizard_client/widgets/product_tile.dart';

const _longName = 'Club Sandwich Roast Beef With A Very Long Name Indeed';

ApiClient server() => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((req) async {
      final path = req.url.path;
      const order = {
        'orderId': '01234567-abcd',
        'displayId': 12345,
        'status': 'CREATED',
        'total': 14073.3,
        'currency': 'EGP',
        'createdAt': '2026-11-25T06:27:00Z',
        'subtotal': 12345.0,
        'tax': 1728.3,
        'items': [
          {
            'productId': 1,
            'name': {'en': _longName, 'ar': 'ساندويتش لحم'},
            'quantity': 2,
            'unitPrice': 1.0,
            'lineTotal': 2.0,
          }
        ],
      };
      final Object body = path.endsWith('/api/orders')
          ? [order]
          : path.contains('/api/orders/01234567')
          ? order
          : path.endsWith('/categories/summary')
          ? {'allProductCount': 7}
          : path.endsWith('/categories')
              ? [
                  for (var i = 1; i <= 5; i++)
                    {
                      'id': i,
                      'name': {'en': 'Category number $i', 'ar': 'قسم $i'},
                      'productCount': i,
                    }
                ]
              : path.endsWith('/quote')
                  ? {
                      'subtotal': 12345.0,
                      'tax': 1728.3,
                      'total': 14073.3,
                      'items': [
                        {
                          'productId': 1,
                          'name': {'en': _longName},
                          'quantity': 1,
                          'unitPrice': 12345.0,
                          'lineTotal': 12345.0,
                        }
                      ],
                    }
                  : {
                      'products': [
                        for (var i = 1; i <= 7; i++)
                          {
                            'id': i,
                            'barcode': '$i',
                            'name': {'en': _longName, 'ar': 'ساندويتش لحم'},
                            'price': 12345.5,
                            'active': true,
                            'categoryId': 1,
                            'soldByWeight': i == 2,
                          }
                      ],
                      'hasMore': false,
                    };
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    }));

/// The app's own fonts: the test font is far wider than any real one.
Future<void> loadFonts() async {
  const families = {
    Brand.uiFont: 'InstrumentSans',
    Brand.displayFont: 'BricolageGrotesque',
    Brand.arabicFont: 'IBMPlexSansArabic',
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
      if (f.path.contains('/${entry.value}-')) {
        loader.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      }
    }
    await loader.load();
  }
}

void main() {
  setUpAll(loadFonts);

  setUpAll(() => initializeDateFormatting());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
  });

  Future<OrderFlowController> pump(WidgetTester tester, Widget screen,
      Size size, Locale locale,
      {Brightness brightness = Brightness.light}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    storeConfigService.applySessionStore(1,
        currency: 'EGP', displayName: {'en': 'Main Branch', 'ar': 'الفرع الرئيسي'});
    localeService.setLocale(locale, persist: false);
    final api = server();
    final flow = OrderFlowController(api);
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: flow),
        ChangeNotifierProvider.value(value: storeConfigService),
        ChangeNotifierProvider.value(value: catalogService),
        ChangeNotifierProvider.value(value: browsingModeService),
        ChangeNotifierProvider.value(value: themeService),
        ChangeNotifierProvider.value(value: authService),
        ChangeNotifierProvider.value(value: localeService),
      ],
      child: MaterialApp(
        theme: buildBrandTheme(brightness,
            arabic: locale.languageCode == 'ar'),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    ));
    await tester.pumpAndSettle();
    return flow;
  }

  Product product(int id) => Product(
      id: id,
      barcode: '$id',
      name: {'en': _longName, 'ar': 'ساندويتش لحم'},
      price: 12345.5,
      active: true,
      categoryId: 1);

  // A layout overflow throws, so reaching the expectations means it fits.
  for (final width in [360.0, 390.0, 480.0]) {
    for (final lang in ['en', 'ar']) {
      final size = Size(width, 760);
      final label = '${width.round()} wide, $lang';

      testWidgets('home and browse fit $label, with the cart bar',
          (tester) async {
        for (final screen in const [HomeScreen(), BrowseScreen()]) {
          await tester.pumpWidget(const SizedBox());
          await pump(tester, screen, size, Locale(lang));
          expect(find.byType(ProductTile), findsWidgets);
          await tester.tap(find
              .descendant(
                  of: find.byType(ProductTile).first,
                  matching: find.byType(FilledButton))
              .first);
          await tester.pumpAndSettle();
          expect(find.byType(FloatingCartBar), findsOneWidget);
        }
      });

      testWidgets('the product sheet fits $label', (tester) async {
        final flow = await pump(
            tester,
            Scaffold(
                body: Align(
                    alignment: Alignment.bottomCenter,
                    child: ProductDetailSheet(product: product(1)))),
            size,
            Locale(lang));
        flow.addProduct(product(1));
        await tester.pumpAndSettle();
        expect(find.byType(ProductDetailSheet), findsOneWidget);
      });

      testWidgets('the cart summary stays fixed at the bottom, $label',
          (tester) async {
        final flow =
            await pump(tester, const CartScreen(), size, Locale(lang));
        final checkout = find.byType(FilledButton).last;
        flow.addProduct(product(1));
        await tester.pumpAndSettle();
        final withOneLine = tester.getRect(checkout);

        for (var id = 2; id <= 14; id++) {
          flow.addProduct(product(id));
        }
        await tester.pumpAndSettle();
        expect(tester.getRect(checkout), withOneLine);

        await tester.drag(find.byType(ListView).first, const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(tester.getRect(checkout), withOneLine);
        // Just above the tabs.
        expect(withOneLine.bottom, greaterThan(size.height - 130));
      });

      testWidgets('orders fit $label', (tester) async {
        authService.token = 't';
        addTearDown(() => authService.token = null);
        await pump(tester, const OrdersScreen(), size, Locale(lang));
        expect(find.textContaining('#12345'), findsOneWidget);
        expect(find.textContaining('×2'), findsOneWidget);
      });
    }
  }

  // The web design: 700 (chips, drawer), 960 (rail, drawer), 1200 and up (cart
  // beside the shop).
  for (final width in [660.0, 960.0, 1200.0, 1440.0, 1920.0]) {
    for (final lang in ['en', 'ar']) {
      final size = Size(width, 800);
      final label = 'web ${width.round()}, $lang';
      final beside = width >= 1200;

      testWidgets('the shop fits $label', (tester) async {
        authService.token = 't';
        addTearDown(() => authService.token = null);
        final flow =
            await pump(tester, const HomeScreen(), size, Locale(lang));
        expect(find.byType(ProductTile), findsWidgets);
        expect(find.byType(WebCartPanel), beside ? findsOneWidget : findsNothing);
        for (var id = 1; id <= 12; id++) {
          flow.addProduct(product(id));
        }
        await tester.pumpAndSettle();
        if (!beside) {
          await tester.tap(find.byTooltip(
              lang == 'ar' ? 'سلتك' : 'Your cart'));
          await tester.pumpAndSettle();
        }
        final panel = find.byType(WebCartPanel);
        expect(panel, findsOneWidget);
        // Checkout stays at the bottom of the panel with many lines.
        final checkout = find.descendant(
            of: panel, matching: find.byType(FilledButton));
        expect(tester.getRect(checkout).bottom,
            greaterThan(tester.getRect(panel).bottom - 30));
      });

      testWidgets('orders fit $label', (tester) async {
        authService.token = 't';
        addTearDown(() => authService.token = null);
        await pump(tester, const OrdersScreen(), size, Locale(lang));
        expect(find.textContaining('#12345'), findsOneWidget);
      });

      testWidgets('the product dialog fits $label', (tester) async {
        await pump(
            tester,
            Scaffold(
                body: Center(
                    child: SizedBox(
                        width: width < 860 ? width - 40 : 820,
                        child: ProductDetailSheet(
                            product: product(1), dialog: true)))),
            size,
            Locale(lang));
        expect(find.byType(ProductDetailSheet), findsOneWidget);
      });
    }
  }

  testWidgets('the dark theme builds on both layouts', (tester) async {
    for (final size in const [Size(390, 760), Size(1440, 800)]) {
      await tester.pumpWidget(const SizedBox());
      await pump(tester, const HomeScreen(), size, const Locale('en'),
          brightness: Brightness.dark);
      expect(find.byType(ProductTile), findsWidgets);
    }
  });
}
