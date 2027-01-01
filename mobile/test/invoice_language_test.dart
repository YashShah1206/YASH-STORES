import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yash_stores/bill_language.dart';
import 'package:yash_stores/catalog.dart';
import 'package:yash_stores/domain.dart';
import 'package:yash_stores/invoices.dart';
import 'package:yash_stores/l10n.dart';

import 'app_test.dart' show signIn;
import 'brand_test.dart' show sampleInvoice;

Json exampleBill(AppLang lang, {bool gst = false}) {
  final gu = lang == AppLang.gu;
  return <String, dynamic>{
    ...sampleInvoice,
    'details': <String, dynamic>{
      ...sampleInvoice['details'] as Json,
      'cashier': gu ? 'કમલેશ' : 'कमलेश',
      'customer': <String, dynamic>{
        'name': gu ? 'નમૂના સ્ટોર' : 'नमूना स्टोर',
        'phone': '0000000000',
        'address': gu ? 'અમદાવાદ' : 'अहमदाबाद',
      },
      'lines': <Json>[
        for (final line in rows(sampleInvoice['details']['lines']).asMap().entries)
          <String, dynamic>{
            ...line.value,
            'aliases': line.key == 0 ? ['ચા', 'चाय'] : ['ખાંડ', 'चीनी'],
            if (gst) ...{'hsn': '1234', 'bps': 0, 'taxPaise': 0},
          },
      ],
      if (gst) ...{
        'tax': 'LOCAL',
        'taxablePaise': 134000,
        'cgstPaise': 0,
        'sgstPaise': 0,
        'taxPaise': 0,
      },
    },
  };
}

Json splitPaymentBill() {
  final invoice = exampleBill(AppLang.gu);
  final details = invoice['details'] as Json;
  final lines = rows(details['lines']);
  for (final line in lines) {
    line.remove('aliases');
  }
  lines.first['name'] = '501 Ganesh';
  lines.last['name'] = 'Four Square';
  invoice['duePaise'] = 0;
  invoice['payments'] = <Json>[
    {'method': 'UPI', 'amountPaise': 100000, 'createdAt': invoice['createdAt']},
    {'method': 'CASH', 'amountPaise': 34000, 'createdAt': invoice['createdAt']},
  ];
  return invoice;
}

class _GujaratiLocale extends LangNotifier {
  @override
  AppLang build() => AppLang.gu;
}

void main() {
  test('Only A4 uses numbered sheets and the invoice layout script', () {
    final bill = splitPaymentBill();
    const unsafeName = '</td><script>window.fail()</script>';
    bill['details']['customer']['name'] = unsafeName;
    for (final lang in AppLang.values) {
      final html = invoiceHtml(bill, lang: lang);
      expect(html, contains('size:A4;margin:0'));
      expect(html, contains('class="page-number"'));
      expect(html, contains(tr(lang, 'invoice_page')));
      expect(html, contains(tr(lang, 'invoice_continued')));
      expect(html, isNot(contains(unsafeName)));
      expect(html, contains('&lt;script&gt;window.fail()&lt;/script&gt;'));
      final nonce = RegExp(r'<script nonce="([^"]+)">').firstMatch(html)!.group(1);
      expect(html, contains("script-src 'nonce-$nonce'"));
    }
    for (final roll in [receiptHtml(bill), thermalInvoiceHtml(bill)]) {
      expect(roll, isNot(contains('<script')));
      expect(roll, isNot(contains('page-number')));
    }
  });

  testWidgets('Product cards show Gujarati names, brands and stock units', (tester) async {
    final product = Product({
      'id': 'p',
      'sku': 'sku',
      'name': 'Four Square',
      'brand': 'Ganesh',
      'baseUnit': 'Packet',
      'stock': 10,
      'minStock': 2,
      'version': 1,
      'active': true,
      'sellingPaise': 1200,
      'wholesalePaise': 1000,
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [langProvider.overrideWith(_GujaratiLocale.new)],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 174, height: 300, child: ProductCard(product, onTap: () {})),
          ),
        ),
      ),
    );
    expect(find.text('ફોર સ્ક્વેર'), findsOneWidget);
    expect(find.text('પેકેટ · ગણેશ'), findsOneWidget);
    expect(find.text('10 પેકેટ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Gujarati aliases win and mixed names retain quantities and punctuation', () {
    String gu(String name, [List<dynamic>? aliases]) =>
        localizedProductName(name, aliases, AppLang.gu);
    expect(gu('501 Ganesh'), '501 ગણેશ');
    expect(gu('FOUR SQUARE'), 'ફોર સ્ક્વેર');
    expect(
      gu('Ganesh', [
        {'label': 'ગણપતિ Gold-50g'},
      ]),
      'ગણપતિ ગોલ્ડ-50ગ્રામ',
    );
    expect(gu('Basmati Rice (5kg)'), 'બાસમતી ચોખા (5કિલો)');
    expect(gu('Cherry Tuti Fruti'), 'ચેરી ટૂટી ફ્રૂટી');
    expect(gu('Baghban'), 'બાગબાન');
    expect(gu('ZyloTech-42 / ABC'), 'ZyloTech-42 / ABC');
    expect(gu('ગણેશ 501'), 'ગણેશ 501');
    expect(localizedProductName('Four Square', ['ફોર સ્ક્વેર'], AppLang.en), 'Four Square');
  });

  test('All bill formats localize products without aliases and retain split payments', () {
    final bill = splitPaymentBill();
    const lang = AppLang.gu;
    final a4 = invoiceHtml(bill, lang: lang);
    expect(a4, isNot(contains('<th class="code">')));
    expect(a4, contains('linear-gradient'));
    final roll = thermalInvoiceHtml(bill, lang: lang);
    expect(roll, contains('max-width:80mm'));
    expect(roll, contains('dashed black'));
    expect(roll, isNot(contains('linear-gradient')));
    expect(roll, contains('class="row net"'));
    for (final html in [a4, receiptHtml(bill, lang: lang)]) {
      expect(html, contains('linear-gradient(105deg,#091e38,#0d3356 53%,#005d69)'));
      expect(html, contains('background:#0b2741'));
      expect(html, contains('background:#e7f3f4'));
      expect(html, isNot(contains('#F8D58E')));
    }
    expect(a4, contains('₹340.00'));
    expect(a4, contains(tr(lang, 'pay_upi')));
    expect(a4, contains(tr(lang, 'pay_cash')));
    expect(a4, contains(tr(lang, 'paid_in_full')));
    for (final text in [
      a4,
      receiptHtml(bill, lang: lang),
      thermalInvoiceHtml(bill, lang: lang),
      invoiceText(bill, lang: lang),
      premiumBillMessage(bill, lang),
    ]) {
      expect(text, contains('501 ગણેશ'));
      expect(text, contains('ફોર સ્ક્વેર'));
      expect(text, isNot(contains('Four Square')));
      expect(text, contains('1,340.00'));
    }
    expect(rows(bill['details']['lines']).first['name'], '501 Ganesh');
  });

  testWidgets('Gujarati bill renders product names on a narrow phone', (tester) async {
    final bill = splitPaymentBill();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: InvoiceBody(bill['details'], invoiceMeta: bill, lang: AppLang.gu),
          ),
        ),
      ),
    );
    expect(find.text('501 ગણેશ'), findsOneWidget);
    expect(find.text('ફોર સ્ક્વેર'), findsOneWidget);
    expect(find.text(tr(AppLang.gu, 'wholesale')), findsOneWidget);
    expect(find.textContaining('subtotalPaise'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final lang in [AppLang.gu, AppLang.hi]) {
    test('All output formats localize all labels and units in ${lang.code}', () {
      final b = BillLanguage(lang);
      final caption = shortBillMessage(exampleBill(lang), lang);
      expect(caption, contains(b.brand));
      expect(
        caption,
        contains(lang == AppLang.gu ? 'ખરીદી કરવા બદલ આભાર' : 'खरीदारी करने के लिए धन्यवाद'),
      );
      expect(caption, isNot(matches(RegExp('[a-zA-Z]'))));
      for (final gst in [false, true]) {
        final invoice = exampleBill(lang, gst: gst);
        for (final html in [
          invoiceHtml(invoice, lang: lang),
          receiptHtml(invoice, lang: lang),
          thermalInvoiceHtml(invoice, lang: lang),
        ]) {
          expect(html, contains('lang="${lang.code}"'));
          final visible = html
              .split('<body>')
              .last
              .replaceAll(RegExp(r'<[^>]*>'), ' ')
              .replaceAll(RegExp(r'&\w+;'), ' ');
          expect(visible, isNot(matches(RegExp('[a-zA-Z]'))));
          for (final key in [
            'app_name',
            'cashier',
            'customer',
            'col_item',
            'col_qty',
            'col_rate',
            'col_amt',
            'subtotal',
            'amount_paid',
            'balance_due',
            'partially_paid',
            'pay_cash',
            'thank_you',
          ]) {
            expect(visible, contains(tr(lang, key)), reason: key);
          }
          expect(visible, contains(lang == AppLang.gu ? 'ચા' : 'चाय'));
          expect(visible, contains(b.unit('packet')));
          expect(visible, contains('1,340.00'));
          if (gst) expect(visible, contains(b.t('cgst_label')));
        }
        for (final text in [invoiceText(invoice, lang: lang), premiumBillMessage(invoice, lang)]) {
          expect(text, isNot(matches(RegExp('[a-zA-Z]'))));
          expect(text, contains(b.brand));
          expect(text, contains(b.t('balance_due')));
        }
      }
    });
  }

  testWidgets('Gujarati selected on an English invoice reaches WhatsApp and the Android PDF menu', (
    tester,
  ) async {
    const channel = MethodChannel('yash_stores/invoices');
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await signIn(tester, 'BILLING');
    Future<void> tap(Finder f) async {
      if (f.evaluate().isEmpty)
        await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Home'));
    await tap(find.text('Invoices'));
    await tap(find.textContaining('#101').first);
    await tap(find.text('ગુજરાતી'));
    expect(find.text('કમલેશ સ્ટોર્સ'), findsOneWidget);
    await tap(find.byKey(const Key('whatsappPdf')));
    await tester.enterText(find.byKey(const Key('billPhone')), '9876543210');
    await tap(find.text(tr(AppLang.gu, 'open_whatsapp')));
    expect(calls.single.method, 'sendWhatsAppPdf');
    expect(calls.single.arguments['html'], contains('ચૂકવેલ રકમ'));
    const thanks = 'કમલેશ સ્ટોર્સમાંથી ખરીદી કરવા બદલ આભાર! ફરી પધારજો.';
    expect(calls.single.arguments['text'], thanks);
    expect(calls.single.arguments['copyCaption'], true);
    await tap(find.byKey(const Key('whatsappSummary')));
    expect(calls.last.method, 'sendWhatsAppText');
    expect(calls.last.arguments, {'phone': '919876543210', 'text': thanks});
    await tap(find.byKey(const Key('whatsappImage')));
    expect(calls.last.arguments['html'], contains('બાકી / ઉધાર'));
    await tap(find.byTooltip(tr(AppLang.gu, 'share_bill')));
    await tap(find.text(tr(AppLang.gu, 'a4_pdf')));
    expect(calls.last.method, 'sharePdfA4');
    expect(calls.last.arguments, contains('કમલેશ સ્ટોર્સ'));
    expect(tester.takeException(), isNull);
  });
}
