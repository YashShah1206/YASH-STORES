// Render the current shop UI from fictional data. Run with flutter test tool/preview.dart.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yash_stores/api.dart';
import 'package:yash_stores/brand.dart';
import 'package:yash_stores/domain.dart';
import 'package:yash_stores/invoices.dart';
import 'package:yash_stores/main.dart';
import '../test/app_test.dart' show TestApi;
import '../test/brand_test.dart' show sampleInvoice;
import '../test/invoice_language_test.dart' show exampleBill;
import 'package:yash_stores/l10n.dart';

class PreviewApi extends TestApi {
  PreviewApi() : super('OWNER');
  @override
  Future<Json> summary() async => {
    'sales': '2650000',
    'bills': 14,
    'unpaid': '370000',
    'total': 212,
    'low': 12,
    'out': 5,
    'valuePaise': '10500000',
  };
}

void main() {
  final target = Directory('../.local/preview');
  setUpAll(() async {
    target.createSync(recursive: true);
    final sdk = Platform.environment['FLUTTER_ROOT'] ?? const String.fromEnvironment('SDK_HOME');
    Future<void> font(String family, List<String> files) async {
      final loader = FontLoader(family);
      for (final file in files) {
        final path = File('$sdk/bin/cache/artifacts/material_fonts/$file');
        loader.addFont(Future.value(ByteData.sublistView(path.readAsBytesSync())));
      }
      await loader.load();
    }

    await font('Roboto', [
      'roboto-regular.ttf',
      'roboto-medium.ttf',
      'roboto-bold.ttf',
      'roboto-black.ttf',
    ]);
    await font('MaterialIcons', ['materialicons-regular.otf']);
    for (final lang in [AppLang.gu, AppLang.hi]) {
      final bill = exampleBill(lang);
      File(
        '${target.path}/invoice-${lang.code}.html',
      ).writeAsStringSync(invoiceHtml(bill, lang: lang));
      File(
        '${target.path}/thermal-${lang.code}.html',
      ).writeAsStringSync(thermalInvoiceHtml(bill, lang: lang));
      File(
        '${target.path}/receipt-${lang.code}.html',
      ).writeAsStringSync(receiptHtml(bill, lang: lang));
    }
    File('${target.path}/invoice.html').writeAsStringSync(invoiceHtml(sampleInvoice));
  });
  testWidgets('Preview using local test data', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (_) async => null,
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final key = GlobalKey();
    final api = PreviewApi()..withProducts = true;
    Future<void> save(String name) async {
      await tester.pumpAndSettle();
      final root = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await root.toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('${target.path}/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> tap(String text) async {
      await tester.tap(find.text(text).first);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: const StoreApp(),
        ),
      ),
    );
    await save('login');
    await tester.enterText(find.byType(TextField).first, 'tester');
    await tester.enterText(find.byType(TextField).at(1), 'preview');
    await tap('Sign in');
    await save('home');
    for (final tab in ['Products', 'Stock', 'Settings', 'Billing']) {
      await tap(tab);
      await save(tab.toLowerCase());
    }
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: storeTheme(Brightness.light),
          home: Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: InvoiceBody(sampleInvoice['details'], invoiceMeta: sampleInvoice),
              ),
            ),
          ),
        ),
      ),
    );
    await save('bill');
  });
}
