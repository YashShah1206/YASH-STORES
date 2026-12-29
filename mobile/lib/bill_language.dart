import 'domain.dart';
import 'l10n.dart';

/// Shared labels for the preview, WhatsApp, printed bills and exported files.
/// Identifiers and customer-supplied details stay as entered.
class BillLanguage {
  const BillLanguage(this.lang);
  final AppLang lang;
  String t(String key) => tr(lang, key);
  String get brand => t('app_name');
  String title(Json d) => t(d['tax'] == 'NORMAL' ? 'bill_title_normal' : 'bill_title_gst');
  String product(Json line) =>
      localizedProductName(line['name'].toString(), line['aliases'] as List?, lang);

  String mode(Object? value) => switch (value) {
    'WHOLESALE' => t('wholesale'),
    'SELLING' || 'RETAIL' => t('selling'),
    _ => value?.toString() ?? '',
  };
  String payment(Object? value) => switch (value) {
    'CASH' => t('pay_cash'),
    'UPI' => t('pay_upi'),
    'BANK' => t('pay_bank'),
    'CREDIT' => t('pay_on_credit'),
    _ => value?.toString() ?? '',
  };

  String status(Json invoice) {
    if (invoice['status'] == 'CANCELLED') return t('cancelled');
    final due = invoice['duePaise'] as int;
    return t(
      due == 0
          ? 'paid_in_full'
          : due < invoice['totalPaise']
          ? 'partially_paid'
          : 'unpaid_credit',
    );
  }

  String unit(Object? raw) {
    final original = raw?.toString() ?? '';
    if (lang == AppLang.en) return original;
    final label = switch (original.trim().toLowerCase().replaceAll('.', '')) {
      'box' || 'boxes' || 'bx' => ('डिब्बा', 'બોક્સ'),
      'packet' || 'packets' || 'pkt' || 'pkts' || 'pouch' || 'pouches' => ('पैकेट', 'પેકેટ'),
      'pack' || 'packs' || 'pk' => ('पैक', 'પેક'),
      'carton' || 'cartons' || 'ctn' || 'ctns' || 'case' || 'cases' => ('कार्टन', 'કાર્ટન'),
      'piece' ||
      'pieces' ||
      'pc' ||
      'pcs' ||
      'nos' ||
      'no' ||
      'unit' ||
      'units' ||
      'single' ||
      'nag' ||
      'nang' => ('नग', 'નંગ'),
      'kg' || 'kgs' || 'kilogram' || 'kilograms' => ('किग्रा', 'કિગ્રા'),
      'gram' || 'grams' || 'gm' || 'g' || 'gms' => ('ग्राम', 'ગ્રામ'),
      'l' || 'ltr' || 'litre' || 'liter' || 'litres' || 'liters' => ('लीटर', 'લિટર'),
      'ml' => ('मिली', 'મિલી'),
      'bag' || 'bags' => ('थैला', 'થેલી'),
      'sack' || 'sacks' || 'bori' => ('बोरी', 'ગૂણી'),
      'bottle' || 'bottles' => ('बोतल', 'બોટલ'),
      'tin' || 'tins' => ('टिन', 'ટિન'),
      'jar' || 'jars' => ('जार', 'બરણી'),
      'bundle' || 'bundles' => ('बंडल', 'બંડલ'),
      'dozen' || 'doz' => ('दर्जन', 'ડઝન'),
      'strip' || 'strips' => ('पट्टी', 'પટ્ટી'),
      'roll' || 'rolls' => ('रोल', 'રોલ'),
      'tray' || 'trays' => ('ट्रे', 'ટ્રે'),
      'pair' || 'pairs' => ('जोड़ी', 'જોડી'),
      _ => null,
    };
    if (label == null) return localizedProductName(original, null, lang);
    return lang == AppLang.gu ? label.$2 : label.$1;
  }
}
