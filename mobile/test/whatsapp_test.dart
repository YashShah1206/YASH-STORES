import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yash_stores/bill_recipient.dart';
import 'package:yash_stores/invoices.dart';
import 'package:yash_stores/l10n.dart';
import 'app_test.dart' show signIn;
import 'brand_test.dart' show sampleInvoice;

void main() {
  test('Recipient keeps the correct country code and rejects invalid numbers', () {
    for (final number in [
      '9876543210',
      '09876543210',
      '919876543210',
      '+91 98765-43210',
      '0091 (98765) 43210',
      '૯૮૭૬૫૪૩૨૧૦',
      '९८७६५४३२१०',
    ]) {
      expect(billPhone(number), '919876543210', reason: number);
    }
    expect(billPhone('9123456789'), '919123456789');
    expect(billPhone('+1 202-555-0100'), '12025550100');
    for (final invalid in [
      null,
      '',
      '+91',
      '0000000000',
      '123',
      '91 91 9876543210',
      '9876543210x',
      '+910000000000',
      '+91+919876543210',
    ]) {
      expect(billPhone(invalid), isNull, reason: invalid);
    }
  });

  test('Text contains the items and a file caption is short in each language', () {
    for (final lang in AppLang.values) {
      final msg = premiumBillMessage(sampleInvoice, lang);
      expect(msg, contains('₹1,340.00'));
      expect(msg, contains('₹340.00'));
      expect(msg, contains('×'));
      expect(msg, isNot(contains('attached')));
      final caption = shortBillMessage(sampleInvoice, lang);
      expect(caption, contains(tr(lang, 'app_name')));
      expect(caption, isNot(contains('₹')));
      expect(caption, isNot(contains('#101')));
      expect(caption.length, lessThan(85));
      expect(caption, equals(tr(lang, 'thank_you')));
      final cancelled = shortBillMessage({...sampleInvoice, 'status': 'CANCELLED'}, lang);
      expect(cancelled, contains(tr(lang, 'cancelled')));
      expect(cancelled, isNot(contains(tr(lang, 'thank_you'))));
    }
  });

  testWidgets(
    'A walk-in can cancel, correct the number, share text then PDF and edit before an image',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel('yash_stores/invoices');
      final messenger = tester.binding.defaultBinaryMessenger;
      var fail = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (fail) throw PlatformException(code: 'NO_WHATSAPP');
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await signIn(tester, 'BILLING');
      Future<void> tap(Finder finder) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
        }
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Home'));
      await tap(find.text('Invoices'));
      await tap(find.textContaining('#101').first);
      final text = find.byKey(const Key('whatsappText'));
      final field = find.byKey(const Key('billPhone'));
      await tap(text);
      await tap(find.text('Cancel'));
      expect(calls, isEmpty);
      await tap(text);
      await tester.enterText(field, '345');
      await tap(find.text('Open WhatsApp'));
      expect(find.text('Enter a valid mobile number.'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.enterText(field, '+91 98765 43210');
      await tap(find.text('Open WhatsApp'));
      expect(calls.single.method, 'sendWhatsAppText');
      expect(calls.single.arguments['phone'], '919876543210');
      expect(calls.single.arguments['text'], contains('Example <pack>'));
      await tap(find.byKey(const Key('whatsappPdf')));
      expect(calls.last.method, 'sendWhatsAppPdf');
      expect(calls.last.arguments['phone'], '919876543210');
      expect(calls.last.arguments['html'], contains('Kamlesh Stores'));
      expect(calls.last.arguments['fileName'], endsWith('101.pdf'));
      const thanks = 'Thank you for shopping at Kamlesh Stores! Please visit again.';
      expect(calls.last.arguments['text'], thanks);
      expect(calls.last.arguments['copyCaption'], true);
      expect(calls.last.arguments['html'], contains(thanks));
      expect(tester.widget<Text>(find.byKey(const Key('captionPreview'))).data, thanks);
      await tap(find.byKey(const Key('whatsappSummary')));
      expect(calls.last.method, 'sendWhatsAppText');
      expect(calls.last.arguments, {'phone': '919876543210', 'text': thanks});
      await tester.scrollUntilVisible(
        find.text('+919876543210'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(find.text('+919876543210'));
      await tester.enterText(field, '9876543211');
      await tap(find.text('Use number'));
      fail = true;
      await tap(find.byKey(const Key('whatsappImage')));
      expect(calls.last.method, 'sendWhatsAppBill');
      expect(calls.last.arguments['phone'], '919876543211');
      expect(calls.last.arguments['fileName'], endsWith('101.png'));
      expect(find.textContaining('Check that WhatsApp'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
