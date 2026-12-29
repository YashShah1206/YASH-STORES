import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum AppLang { en, hi, gu }

extension AppLangInfo on AppLang {
  String get code => switch (this) {
    AppLang.en => 'en',
    AppLang.hi => 'hi',
    AppLang.gu => 'gu',
  };

  String get nativeName => switch (this) {
    AppLang.en => 'English',
    AppLang.hi => 'हिन्दी',
    AppLang.gu => 'ગુજરાતી',
  };

  static AppLang fromCode(String? code) => switch (code) {
    'hi' => AppLang.hi,
    'gu' => AppLang.gu,
    _ => AppLang.en,
  };
}

class LangNotifier extends Notifier<AppLang> {
  static const _storage = FlutterSecureStorage();
  static const _key = 'app_lang_v1';

  @override
  AppLang build() {
    _load();
    return AppLang.en;
  }

  Future<void> _load() async {
    final saved = await _storage.read(key: _key);
    if (saved != null) {
      state = AppLangInfo.fromCode(saved);
    }
  }

  Future<void> setLang(AppLang next) async {
    state = next;
    await _storage.write(key: _key, value: next.code);
  }
}

final langProvider = NotifierProvider<LangNotifier, AppLang>(LangNotifier.new);

const _dict = <String, Map<AppLang, String>>{
  // App navigation & common
  'app_name': {AppLang.en: 'Yash Stores', AppLang.hi: 'यश स्टोर्स', AppLang.gu: 'યશ સ્ટોર્સ'},
  'nav_home': {AppLang.en: 'Home', AppLang.hi: 'होम', AppLang.gu: 'હોમ'},
  'nav_products': {AppLang.en: 'Products', AppLang.hi: 'प्रोडक्ट्स', AppLang.gu: 'પ્રોડક્ટ્સ'},
  'nav_billing': {AppLang.en: 'Billing', AppLang.hi: 'बिलिंग', AppLang.gu: 'બિલિંગ'},
  'nav_stock': {AppLang.en: 'Stock', AppLang.hi: 'स्टॉक', AppLang.gu: 'સ્ટોક'},
  'nav_settings': {AppLang.en: 'Settings', AppLang.hi: 'सेटिंग्स', AppLang.gu: 'સેટિંગ્સ'},
  'language': {AppLang.en: 'Language', AppLang.hi: 'भाषा', AppLang.gu: 'ભાષા'},
  // Settings / Overview
  'categories': {AppLang.en: 'Categories', AppLang.hi: 'कैटेगरी', AppLang.gu: 'કેટેગરી'},
  'team': {AppLang.en: 'Team', AppLang.hi: 'टीम', AppLang.gu: 'ટીમ'},
  'customers': {AppLang.en: 'Customers', AppLang.hi: 'ग्राहक', AppLang.gu: 'ગ્રાહકો'},
  'invoices': {AppLang.en: 'Invoices', AppLang.hi: 'बिल / इनवॉइस', AppLang.gu: 'બિલ / ઇનવોઇસ'},
  'suppliers': {AppLang.en: 'Suppliers', AppLang.hi: 'सप्लायर', AppLang.gu: 'સપ્લાયર'},
  'purchases': {AppLang.en: 'Purchases', AppLang.hi: 'खरीद', AppLang.gu: 'ખરીદી'},
  'expenses': {AppLang.en: 'Expenses', AppLang.hi: 'खर्च', AppLang.gu: 'ખર્ચ'},
  'udhaar': {
    AppLang.en: 'Udhaar / Outstanding',
    AppLang.hi: 'उधार / बाकी',
    AppLang.gu: 'ઉધાર / બાકી',
  },
  'dashboard': {
    AppLang.en: 'Business dashboard',
    AppLang.hi: 'बिज़नेस डैशबोर्ड',
    AppLang.gu: 'બિઝનેસ ડેશબોર્ડ',
  },
  'reports': {
    AppLang.en: 'Reports & exports',
    AppLang.hi: 'रिपोर्ट और एक्सपोर्ट',
    AppLang.gu: 'રિપોર્ટ અને એક્સપોર્ટ',
  },
  'smart_tools': {AppLang.en: 'Smart tools', AppLang.hi: 'स्मार्ट टूल्स', AppLang.gu: 'સ્માર્ટ ટૂલ્સ'},
  'notifications': {AppLang.en: 'Notifications', AppLang.hi: 'सूचनाएं', AppLang.gu: 'નોટિફિકેશન'},
  'sync_history': {
    AppLang.en: 'Sync history',
    AppLang.hi: 'सिंक हिस्ट्री',
    AppLang.gu: 'સિંક હિસ્ટ્રી',
  },
  'my_devices': {AppLang.en: 'My devices', AppLang.hi: 'मेरे डिवाइस', AppLang.gu: 'મારા ડિવાઇસ'},
  'activity_log': {
    AppLang.en: 'Activity log',
    AppLang.hi: 'एक्टिविटी लॉग',
    AppLang.gu: 'એક્ટિવિટી લોગ',
  },
  'hello': {AppLang.en: 'Hello', AppLang.hi: 'नमस्ते', AppLang.gu: 'નમસ્તે'},
  'shop_overview': {
    AppLang.en: 'Shop overview',
    AppLang.hi: 'दुकान सारांश',
    AppLang.gu: 'દુકાન સારાંશ',
  },
  'quick_actions': {
    AppLang.en: 'Quick actions',
    AppLang.hi: 'त्वरित कार्य',
    AppLang.gu: 'ઝડપી કામ',
  },
  'new_bill': {AppLang.en: 'New bill', AppLang.hi: 'नया बिल', AppLang.gu: 'નવું બિલ'},
  'add_product': {AppLang.en: 'Add product', AppLang.hi: 'प्रोडक्ट जोड़ें', AppLang.gu: 'પ્રોડક્ટ ઉમેરો'},
  'low_stock': {AppLang.en: 'Low stock', AppLang.hi: 'कम स्टॉक', AppLang.gu: 'ઓછો સ્ટોક'},
  'out_of_stock': {AppLang.en: 'Out of stock', AppLang.hi: 'स्टॉक खत्म', AppLang.gu: 'સ્ટોક પૂરો'},
  'todays_sales': {AppLang.en: "Today's sales", AppLang.hi: 'आज की बिक्री', AppLang.gu: 'આજનું વેચાણ'},
  'customer_dues': {
    AppLang.en: 'Customer dues',
    AppLang.hi: 'ग्राहक उधार',
    AppLang.gu: 'ગ્રાહક ઉધાર',
  },
  // Invoice / Bill strings
  'bill_title_normal': {
    AppLang.en: 'CASH MEMO / WHOLESALE BILL',
    AppLang.hi: 'कैश मेमो / होलसेल बिल',
    AppLang.gu: 'કેશ મેમો / હોલસેલ બિલ',
  },
  'bill_title_gst': {
    AppLang.en: 'TAX INVOICE (GST)',
    AppLang.hi: 'टैक्स इनवॉइस (GST)',
    AppLang.gu: 'ટેક્સ ઇનવોઇસ (GST)',
  },
  'bill_no': {AppLang.en: 'Bill No', AppLang.hi: 'बिल नं.', AppLang.gu: 'બિલ નં.'},
  'cashier': {AppLang.en: 'Cashier', AppLang.hi: 'कैशियर', AppLang.gu: 'કેશિયર'},
  'customer': {AppLang.en: 'Customer', AppLang.hi: 'ग्राहक', AppLang.gu: 'ગ્રાહક'},
  'walk_in': {
    AppLang.en: 'Walk-in customer',
    AppLang.hi: 'सामान्य ग्राहक',
    AppLang.gu: 'સામાન્ય ગ્રાહક',
  },
  'col_item': {AppLang.en: 'ITEM', AppLang.hi: 'वस्तु', AppLang.gu: 'વસ્તુ'},
  'col_qty': {AppLang.en: 'QTY', AppLang.hi: 'मात्रा', AppLang.gu: 'જથ્થો'},
  'col_rate': {AppLang.en: 'RATE', AppLang.hi: 'दर', AppLang.gu: 'ભાવ'},
  'col_amt': {AppLang.en: 'AMT', AppLang.hi: 'राशि', AppLang.gu: 'રકમ'},
  'total_items': {AppLang.en: 'Total Items', AppLang.hi: 'कुल वस्तुएं', AppLang.gu: 'કુલ વસ્તુઓ'},
  'total_qty': {AppLang.en: 'Total Qty', AppLang.hi: 'कुल मात्रा', AppLang.gu: 'કુલ જથ્થો'},
  'subtotal': {AppLang.en: 'Subtotal', AppLang.hi: 'उप-योग', AppLang.gu: 'પેટા કુલ'},
  'discount': {AppLang.en: 'Discount', AppLang.hi: 'छूट', AppLang.gu: 'ડિસ્કાઉન્ટ'},
  'net_payable': {AppLang.en: 'NET PAYABLE', AppLang.hi: 'कुल देय राशि', AppLang.gu: 'કુલ ચૂકવવાપાત્ર'},
  'amount_paid': {AppLang.en: 'Amount Paid', AppLang.hi: 'भुगतान राशि', AppLang.gu: 'ચૂકવેલ રકમ'},
  'balance_due': {
    AppLang.en: 'Balance / Udhaar',
    AppLang.hi: 'बाकी / उधार',
    AppLang.gu: 'બાકી / ઉધાર',
  },
  'status_prefix': {AppLang.en: 'STATUS', AppLang.hi: 'स्थिति', AppLang.gu: 'સ્થિતિ'},
  'paid_in_full': {AppLang.en: 'PAID IN FULL', AppLang.hi: 'पूर्ण भुगतान', AppLang.gu: 'પૂર્ણ ચૂકવેલ'},
  'partially_paid': {
    AppLang.en: 'PARTIALLY PAID',
    AppLang.hi: 'आंशिक भुगतान',
    AppLang.gu: 'આંશિક ચૂકવેલ',
  },
  'unpaid_credit': {AppLang.en: 'UNPAID / CREDIT', AppLang.hi: 'उधार / बाकी', AppLang.gu: 'બાકી / ઉધાર'},
  'cancelled': {AppLang.en: 'CANCELLED', AppLang.hi: 'रद्द', AppLang.gu: 'રદ કરેલ'},
  'thank_you': {
    AppLang.en: '*** THANK YOU! VISIT AGAIN ***',
    AppLang.hi: '*** धन्यवाद! फिर पधारें! ***',
    AppLang.gu: '*** આભાર! ફરી પધારજો! ***',
  },
  'policy': {
    AppLang.en: 'Goods once sold will be exchanged as per shop policy.',
    AppLang.hi: 'बेचा गया माल दुकान के नियमों के अनुसार बदला जाएगा।',
    AppLang.gu: 'વેચાયેલો માલ દુકાનના નિયમો મુજબ બદલી આપવામાં આવશે.',
  },
  'bill_language': {
    AppLang.en: 'Bill language',
    AppLang.hi: 'बिल भाषा',
    AppLang.gu: 'બિલની ભાષા',
  },
};

String tr(AppLang lang, String key) => _dict[key]?[lang] ?? _dict[key]?[AppLang.en] ?? key;

final _guRegex = RegExp(r'[\u0A80-\u0AFF]');
final _hiRegex = RegExp(r'[\u0900-\u097F]');

/// Returns a Gujarati/Hindi product alias if available for the chosen language.
String localizedProductName(String defaultName, List<dynamic>? aliases, AppLang lang) {
  if (aliases == null || aliases.isEmpty || lang == AppLang.en) return defaultName;
  final re = lang == AppLang.gu ? _guRegex : _hiRegex;
  for (final a in aliases) {
    final label = a is Map ? a['label']?.toString() : a?.toString();
    if (label != null && re.hasMatch(label)) return label;
  }
  return defaultName;
}
