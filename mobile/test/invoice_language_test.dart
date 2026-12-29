import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yash_stores/bill_language.dart';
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

void main() {
  for (final lang in [AppLang.gu, AppLang.hi]) {
    test('All output formats localize all labels and units in ${lang.code}', () {
      final b = BillLanguage(lang);
      final caption = shortBillMessage(exampleBill(lang), lang);
      expect(caption, contains(b.brand));
      expect(caption, contains(lang == AppLang.gu ? 'ખરીદી કરવા બદલ આભાર' : 'खरीदारी करने के लिए धन्यवाद'));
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
        for (final text in [
          invoiceText(invoice, lang: lang),
          premiumBillMessage(invoice, lang),

        ]) {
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
