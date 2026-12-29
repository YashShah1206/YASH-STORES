import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yash_stores/brand.dart';
import 'package:yash_stores/domain.dart';
import 'package:yash_stores/invoices.dart';
import 'package:yash_stores/l10n.dart';

final sampleInvoice = <String, dynamic>{
  'number': 101,
  'createdAt': '2026-12-29T06:01:00Z',
  'totalPaise': 134000,
  'duePaise': 34000,
  'payments': <Json>[
    {'method': 'CASH', 'amountPaise': 100000, 'createdAt': '2026-12-29T06:01:00Z'},
  ],
  'details': <String, dynamic>{
    'cashier': 'Tester',
    'mode': 'WHOLESALE',
    'tax': 'NORMAL',
    'customer': <String, dynamic>{'name': 'Test & Co', 'phone': '0000000000'},
    'lines': <Json>[
      {
        'name': 'Example <pack> with a long product name',
        'quantity': 12,
        'unit': 'box',
        'pricePaise': 10000,
        'amountPaise': 120000,
      },
      {'name': 'Sample', 'quantity': 3, 'unit': 'packet', 'pricePaise': 5000, 'amountPaise': 15000},
    ],
    'subtotalPaise': 135000,
    'discountPaise': 1000,
    'totalPaise': 134000,
  },
};

void main() {
  test('Use Indian grouping without rounding paise', () {
    expect(moneyTotal('0'), '₹0.00');
    expect(moneyTotal('10500000'), '₹1,05,000.00');
    expect(moneyTotal('-100100075'), '₹-10,01,000.75');
  });
  test('All three print formats preserve branding, escaping, totals and balance', () {
    for (final html in [
      invoiceHtml(sampleInvoice),
      thermalInvoiceHtml(sampleInvoice),
      receiptHtml(sampleInvoice),
    ]) {
      expect(html, contains('Kamlesh Stores'));
      expect(html, contains('Test &amp; Co'));
      expect(html, contains('Example &lt;pack&gt;'));
      expect(html, contains('1,340.00'));
      expect(html, contains('340.00'));
      expect(html, contains('10.00'));
      expect(html, contains('<svg'));
      expect(html.toLowerCase(), isNot(contains('yash stores')));
    }
  });
  testWidgets('A narrow receipt handles long labels and partial payments in every language', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final lang in AppLang.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: storeTheme(Brightness.dark),
          home: Scaffold(
            body: SingleChildScrollView(
              child: InvoiceBody(sampleInvoice['details'], invoiceMeta: sampleInvoice, lang: lang),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(tr(lang, 'app_name')), findsOneWidget);
      expect(find.text('₹1,340.00'), findsOneWidget);
      expect(find.text('₹340.00'), findsOneWidget);
      expect(find.text(tr(lang, 'partially_paid')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
