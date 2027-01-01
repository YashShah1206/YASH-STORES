import 'brand_test.dart' show sampleInvoice;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yash_stores/api.dart';
import 'package:yash_stores/domain.dart';
import 'package:yash_stores/main.dart';
import 'package:yash_stores/catalog.dart';
import 'package:yash_stores/product_form.dart';
import 'package:yash_stores/product_detail.dart';

class TestApi extends StoreApi {
  TestApi(this.role);
  final String role;
  Json? saved;
  bool withProducts = false;
  int invoiceReads = 0;
  @override
  Future<List<Json>> invoices({
    String? customerId,
    bool outstanding = false,
    bool today = false,
    String? q,
  }) async {
    invoiceReads++;
    return [sampleInvoice];
  }

  @override
  Future<Json?> pendingSale() async => null;
  @override
  Future<Json> preview(Json body) async => {
    'totalPaise': 1000,
    'cashier': 'Tester',
    'mode': body['mode'],
    'tax': 'NORMAL',
    'subtotalPaise': 1000,
    'discountPaise': 0,
    'lines': [
      {
        'name': 'Test item',
        'quantity': 1,
        'unit': 'Packet',
        'amountPaise': 1000,
        'pricePaise': 1000,
        'source': 'WHOLESALE',
      },
    ],
  };
  @override
  Future<Json> postSale(Json body) async {
    saved = body;
    return {
      'number': 1,
      'details': await preview(body),
      'totalPaise': 1000,
      'duePaise': 0,
      'payments': <Json>[],
      'createdAt': '2026-12-28T18:00:00Z',
    };
  }

  @override
  Future<void> saveProduct(String? id, Json fields) async {
    saved = fields;
  }

  @override
  Future<Json> quote(String id, Json body) async {
    saved = body;
    return {'lines': <Json>[], 'baseQuantity': 2160, 'totalPaise': 2160000, 'remaining': 2840};
  }

  @override
  Future<void> restore() async {}

  @override
  Future<void> login(String username, String password, String device) async {
    user = Member({
      'id': 'u1',
      'username': username,
      'displayName': 'Tester',
      'role': role,
      'active': true,
      'version': 1,
    });
    notifyListeners();
  }

  @override
  Future<Json> summary() async => {'total': 0, 'low': 0, 'out': 0, 'valuePaise': '0'};

  @override
  Future<ProductPage> products(
    String search,
    String status,
    int offset, {
    String? categoryId,
    String stock = 'all',
  }) async => ProductPage({
    'items': <Json>[
      if (withProducts)
        {
          'id': 'p',
          'name': 'Test item',
          'sku': 'T1',
          'baseUnit': 'Packet',
          'stock': 10,
          'minStock': 2,
          'version': 1,
          'active': true,
          'sellingPaise': 1200,
          'wholesalePaise': 1000,
        },
    ],
    'total': withProducts ? 1 : 0,
  });

  @override
  Future<List<Category>> categories() async => [
    Category({'id': 'c1', 'name': saved?['name'] ?? 'Dry goods', 'version': 4}),
  ];

  @override
  Future<void> saveCategory(Category? category, Json fields) async {
    saved = fields;
  }
}

Future<TestApi> signIn(WidgetTester tester, String role) async {
  tester.view.physicalSize = const Size(360, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = TestApi(role);
  await tester.pumpWidget(
    ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const StoreApp()),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, 'tester');
  await tester.enterText(find.byType(TextField).at(1), 'test-password');
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
  expect(find.text('Shop overview'), findsOneWidget);
  await tester.tap(find.text('Products'));
  await tester.pumpAndSettle();
  expect(find.text('No products here yet'), findsOneWidget);
  return api;
}

void main() {
  testWidgets('Opening a saved bill, returning and searching reloads the invoice list', (
    tester,
  ) async {
    final api = await signIn(tester, 'BILLING');
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invoices'));
    await tester.pumpAndSettle();
    expect(api.invoiceReads, 1);
    await tester.tap(find.textContaining('#101').first);
    await tester.pumpAndSettle();
    expect(find.text('₹1,340.00'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(api.invoiceReads, 2);
    await tester.enterText(find.byType(TextField).first, '101');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(api.invoiceReads, 3);
  });

  testWidgets('billing staff can review and confirm a cash invoice on a narrow phone', (
    tester,
  ) async {
    final api = await signIn(tester, 'BILLING');
    api.withProducts = true;
    Future<void> tap(String label) async {
      final finder = find.textContaining(label);
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).last);
      }
      final found = finder.first;
      await tester.ensureVisible(found);
      await tester.pumpAndSettle();
      await tester.tap(found);
      await tester.pumpAndSettle();
    }

    await tap('Billing');
    await tap('Add product');
    await tester.enterText(find.byType(TextField).first, 'Test item');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ProductCard));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tap('Review bill');
    expect(api.saved, isNull);
    await tap('Save invoice');
    expect(find.textContaining('PAID IN FULL'), findsOneWidget);
    expect(api.saved!['paidPaise'], 1000);
    expect(api.saved!['method'], 'CASH');
  });
  final sample = Product({
    'id': 'p',
    'name': 'Product A',
    'sku': 'XYZ',
    'baseUnit': 'Packet',
    'version': 7,
    'stock': 5000,
    'minStock': 30,
    'active': true,
    'sellingPaise': 1200,
    'wholesalePaise': 1000,
    'purchasePaise': 900,
    'barcode': '0012',
    'aliases': [
      {'label': 'Local name'},
    ],
    'packs': [
      {'unit': 'Box', 'factor': 50},
      {'unit': 'Carton', 'factor': 1000},
    ],
    'rates': [
      {'unit': 'Box', 'retailer': '', 'minimum': 6, 'pricePaise': 48000},
    ],
  });
  Future<TestApi> mount(WidgetTester tester, Widget child) async {
    final api = TestApi('OWNER');
    await api.login('tester', 'test', 'test');
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiProvider.overrideWithValue(api)],
        child: MaterialApp(home: child),
      ),
    );
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('adding an alias keeps the master version, packs, barcode and tier', (tester) async {
    final api = await mount(tester, ProductForm(product: sample, addAlias: 'Family name'));
    await tester.ensureVisible(find.text('Save product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save product'));
    await tester.pumpAndSettle();
    expect(api.saved!['version'], 7);
    expect(api.saved!['aliases'], ['Local name', 'Family name']);
    expect(api.saved!['barcode'], '0012');
    expect(api.saved!['packs'], sample.packs);
    expect(api.saved!['rates'], sample.rates);
    expect(api.saved!.containsKey('stock'), false);
  });
  testWidgets('combined pack preview uses server amounts and remaining stock', (tester) async {
    final api = await mount(
      tester,
      Scaffold(body: SingleChildScrollView(child: QuoteForm(sample))),
    );
    for (final e in {'Packet': '10', 'Box': '3', 'Carton': '2'}.entries) {
      await tester.enterText(find.byKey(ValueKey(e.key)), e.value);
    }
    await tester.ensureVisible(find.text('Calculate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calculate'));
    await tester.pumpAndSettle();
    expect(api.saved!['lines'].length, 3);
    expect(find.text('Remaining 2840 × Packet'), findsOneWidget);
    expect(find.text('Total ₹21600.00'), findsOneWidget);
  });
  testWidgets('owner can rename a category and submit its original version', (tester) async {
    final api = await signIn(tester, 'OWNER');
    expect(find.text('Product'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Team'), findsOneWidget);
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dry goods'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Other goods');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.saved, {'name': 'Other goods', 'version': 4});
    expect(find.text('Other goods'), findsOneWidget);
  });

  testWidgets('viewer has read access without product or team controls', (tester) async {
    await signIn(tester, 'VIEWER');
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Team'), findsNothing);
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();
    expect(find.text('Dry goods'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });
}
