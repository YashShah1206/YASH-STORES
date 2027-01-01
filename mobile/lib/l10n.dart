import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

part 'gujarati_products.dart';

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
    if (ref.mounted && saved != null) {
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
  'welcome': {AppLang.en: 'Welcome back', AppLang.hi: 'स्वागत है', AppLang.gu: 'સ્વાગત છે'},
  'store_type': {
    AppLang.en: 'Wholesale & retail',
    AppLang.hi: 'थोक और खुदरा',
    AppLang.gu: 'જથ્થાબંધ અને છૂટક',
  },
  'login_hint': {
    AppLang.en: 'Sign in to manage your store.',
    AppLang.hi: 'स्टोर के लिए साइन इन करें।',
    AppLang.gu: 'સ્ટોર માટે સાઇન ઇન કરો.',
  },
  'username_label': {AppLang.en: 'Username', AppLang.hi: 'यूज़रनेम', AppLang.gu: 'યુઝરનેમ'},
  'password_label': {AppLang.en: 'Password', AppLang.hi: 'पासवर्ड', AppLang.gu: 'પાસવર્ડ'},
  'device_label': {AppLang.en: 'Device name', AppLang.hi: 'फ़ोन का नाम', AppLang.gu: 'ફોનનું નામ'},
  'login_action': {AppLang.en: 'Sign in', AppLang.hi: 'साइन इन', AppLang.gu: 'સાઇન ઇન'},
  'check_sign_in': {
    AppLang.en: 'Enter your username, password and device name.',
    AppLang.hi: 'यूज़रनेम, पासवर्ड और फ़ोन का नाम भरें।',
    AppLang.gu: 'યુઝરનેમ, પાસવર્ડ અને ફોનનું નામ ભરો.',
  },
  'show_password': {
    AppLang.en: 'Show password',
    AppLang.hi: 'पासवर्ड देखें',
    AppLang.gu: 'પાસવર્ડ બતાવો',
  },
  'hide_password': {
    AppLang.en: 'Hide password',
    AppLang.hi: 'पासवर्ड छिपाएँ',
    AppLang.gu: 'પાસવર્ડ છુપાવો',
  },
  'store_admin': {
    AppLang.en: 'Store management',
    AppLang.hi: 'स्टोर प्रबंधन',
    AppLang.gu: 'સ્ટોર વ્યવસ્થાપન',
  },
  'transactions_group': {
    AppLang.en: 'Business records',
    AppLang.hi: 'व्यापार के रिकॉर्ड',
    AppLang.gu: 'વ્યવસાયની વિગતો',
  },
  'tools_group': {
    AppLang.en: 'Tools & reports',
    AppLang.hi: 'टूल और रिपोर्ट',
    AppLang.gu: 'સાધનો અને રિપોર્ટ',
  },
  'preferences_group': {AppLang.en: 'Preferences', AppLang.hi: 'पसंद', AppLang.gu: 'પસંદગીઓ'},
  'bills_unit': {AppLang.en: 'bills', AppLang.hi: 'बिल', AppLang.gu: 'બિલ'},
  'all_stock': {AppLang.en: 'View stock', AppLang.hi: 'स्टॉक देखें', AppLang.gu: 'સ્ટોક જુઓ'},
  'other_actions': {
    AppLang.en: 'More actions',
    AppLang.hi: 'अन्य कार्य',
    AppLang.gu: 'અન્ય કાર્યો',
  },
  // App navigation & common
  'app_name': {
    AppLang.en: 'Kamlesh Stores',
    AppLang.hi: 'कमलेश स्टोर्स',
    AppLang.gu: 'કમલેશ સ્ટોર્સ',
  },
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
  'smart_tools': {
    AppLang.en: 'Smart tools',
    AppLang.hi: 'स्मार्ट टूल्स',
    AppLang.gu: 'સ્માર્ટ ટૂલ્સ',
  },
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
  'add_product': {
    AppLang.en: 'Add product',
    AppLang.hi: 'प्रोडक्ट जोड़ें',
    AppLang.gu: 'પ્રોડક્ટ ઉમેરો',
  },
  'low_stock': {AppLang.en: 'Low stock', AppLang.hi: 'कम स्टॉक', AppLang.gu: 'ઓછો સ્ટોક'},
  'out_of_stock': {AppLang.en: 'Out of stock', AppLang.hi: 'स्टॉक खत्म', AppLang.gu: 'સ્ટોક પૂરો'},
  'todays_sales': {
    AppLang.en: "Today's sales",
    AppLang.hi: 'आज की बिक्री',
    AppLang.gu: 'આજનું વેચાણ',
  },
  'customer_dues': {
    AppLang.en: 'Customer dues',
    AppLang.hi: 'ग्राहक उधार',
    AppLang.gu: 'ગ્રાહક ઉધાર',
  },
  'recipient_mobile': {
    AppLang.en: 'Customer mobile number',
    AppLang.hi: 'ग्राहक का मोबाइल नंबर',
    AppLang.gu: 'ગ્રાહકનો મોબાઇલ નંબર',
  },
  'phone_label': {
    AppLang.en: 'Mobile number',
    AppLang.hi: 'मोबाइल नंबर',
    AppLang.gu: 'મોબાઇલ નંબર',
  },
  'phone_help': {
    AppLang.en: 'Enter 10 digits for India or include + and the country code.',
    AppLang.hi: 'भारत के लिए 10 अंक या + और देश का कोड डालें।',
    AppLang.gu: 'ભારત માટે 10 અંક અથવા + અને દેશનો કોડ દાખલ કરો.',
  },
  'invalid_mobile': {
    AppLang.en: 'Enter a valid mobile number.',
    AppLang.hi: 'सही मोबाइल नंबर डालें।',
    AppLang.gu: 'સાચો મોબાઇલ નંબર દાખલ કરો.',
  },
  'use_number': {AppLang.en: 'Use number', AppLang.hi: 'नंबर चुनें', AppLang.gu: 'નંબર પસંદ કરો'},
  'open_sms': {AppLang.en: 'Open SMS', AppLang.hi: 'SMS खोलें', AppLang.gu: 'SMS ખોલો'},
  'open_whatsapp': {
    AppLang.en: 'Open WhatsApp',
    AppLang.hi: 'WhatsApp खोलें',
    AppLang.gu: 'WhatsApp ખોલો',
  },
  'whatsapp_pdf': {
    AppLang.en: 'Copy message & share PDF',
    AppLang.hi: 'मैसेज कॉपी करें और PDF भेजें',
    AppLang.gu: 'મેસેજ કૉપી કરો અને PDF મોકલો',
  },
  'wa_summary': {AppLang.en: 'Short message', AppLang.hi: 'छोटा मैसेज', AppLang.gu: 'ટૂંકો મેસેજ'},
  'wa_paste': {
    AppLang.en:
        'If the PDF caption is blank in WhatsApp, tap and hold it, then choose Paste. Or use Short message to send the text separately.',
    AppLang.hi:
        'WhatsApp में PDF का कैप्शन खाली हो तो उसे दबाए रखें और पेस्ट करें। अलग से भेजने के लिए छोटा मैसेज चुनें।',
    AppLang.gu:
        'WhatsApp માં PDFનું કૅપ્શન ખાલી હોય તો તેને દબાવી રાખીને પેસ્ટ કરો. અલગથી મોકલવા માટે ટૂંકો મેસેજ પસંદ કરો.',
  },
  'wa_copy_failed': {
    AppLang.en: 'Could not copy the caption. Use Short message to open it in WhatsApp.',
    AppLang.hi: 'कैप्शन कॉपी नहीं हुआ। WhatsApp में भेजने के लिए छोटा मैसेज चुनें।',
    AppLang.gu: 'કૅપ્શન કૉપી થયું નથી. WhatsApp માં મોકલવા માટે ટૂંકો મેસેજ પસંદ કરો.',
  },
  'wa_image': {AppLang.en: 'Image', AppLang.hi: 'फ़ोटो', AppLang.gu: 'ફોટો'},
  'wa_text': {AppLang.en: 'Full bill text', AppLang.hi: 'पूरा बिल', AppLang.gu: 'આખું બિલ'},
  'wa_hint': {
    AppLang.en: 'Check the number before you tap Send in WhatsApp.',
    AppLang.hi: 'WhatsApp में भेजने से पहले नंबर जाँचें।',
    AppLang.gu: 'WhatsApp માં મોકલતાં પહેલાં નંબર ચકાસો.',
  },
  'wa_missing': {
    AppLang.en:
        'Could not open WhatsApp. Check that WhatsApp or WhatsApp Business is installed and enabled.',
    AppLang.hi: 'WhatsApp या WhatsApp Business इंस्टॉल और चालू है या नहीं, जाँचें।',
    AppLang.gu: 'WhatsApp અથવા WhatsApp Business ઇન્સ્ટૉલ અને ચાલુ છે કે નહીં તે ચકાસો.',
  },
  'wa_fail': {
    AppLang.en: 'Could not open the chat. Check WhatsApp and try again.',
    AppLang.hi: 'चैट नहीं खुली। WhatsApp जाँचें और फिर कोशिश करें।',
    AppLang.gu: 'ચેટ ખૂલી નથી. WhatsApp ચકાસીને ફરી પ્રયાસ કરો.',
  },
  'wa_file_fail': {
    AppLang.en: 'Could not prepare the attachment. Try again or choose Full bill text.',
    AppLang.hi: 'फ़ाइल तैयार नहीं हुई। फिर कोशिश करें या मैसेज चुनें।',
    AppLang.gu: 'ફાઇલ તૈયાર થઈ નથી. ફરી પ્રયાસ કરો અથવા મેસેજ પસંદ કરો.',
  },
  'share_wait': {
    AppLang.en: 'Preparing bill…',
    AppLang.hi: 'बिल तैयार हो रहा है…',
    AppLang.gu: 'બિલ તૈયાર થાય છે…',
  },
  // Invoice / Bill strings
  'invoice': {AppLang.en: 'Invoice', AppLang.hi: 'बिल', AppLang.gu: 'બિલ'},
  'invoice_page': {AppLang.en: 'Page', AppLang.hi: 'पृष्ठ', AppLang.gu: 'પાનું'},
  'invoice_continued': {
    AppLang.en: 'Continued on the next page',
    AppLang.hi: 'अगले पृष्ठ पर जारी',
    AppLang.gu: 'આગળના પાને ચાલુ',
  },
  'invoice_date': {
    AppLang.en: 'Invoice date',
    AppLang.hi: 'बिल की तारीख',
    AppLang.gu: 'બિલની તારીખ',
  },
  'bill_time': {
    AppLang.en: 'Date and time',
    AppLang.hi: 'तारीख और समय',
    AppLang.gu: 'તારીખ અને સમય',
  },
  'bill_mode': {
    AppLang.en: 'Billing mode',
    AppLang.hi: 'बिक्री का प्रकार',
    AppLang.gu: 'વેચાણનો પ્રકાર',
  },
  'address': {AppLang.en: 'Address', AppLang.hi: 'पता', AppLang.gu: 'સરનામું'},
  'serial': {AppLang.en: 'No.', AppLang.hi: 'क्र.', AppLang.gu: 'ક્રમ'},
  'payment_receipts': {
    AppLang.en: 'Payment receipts',
    AppLang.hi: 'भुगतान का विवरण',
    AppLang.gu: 'ચુકવણીની વિગતો',
  },
  'no_payment': {
    AppLang.en: 'No payment recorded yet.',
    AppLang.hi: 'अभी कोई भुगतान दर्ज नहीं है।',
    AppLang.gu: 'હજુ સુધી કોઈ ચુકવણી નોંધાઈ નથી.',
  },
  'invoice_total': {
    AppLang.en: 'Invoice total',
    AppLang.hi: 'बिल का कुल योग',
    AppLang.gu: 'બિલની કુલ રકમ',
  },
  'savings': {AppLang.en: 'Total savings', AppLang.hi: 'कुल बचत', AppLang.gu: 'કુલ બચત'},
  'taxable': {AppLang.en: 'Taxable amount', AppLang.hi: 'कर योग्य राशि', AppLang.gu: 'કરપાત્ર રકમ'},
  'tax': {AppLang.en: 'Tax', AppLang.hi: 'कर', AppLang.gu: 'કર'},
  'tax_summary': {AppLang.en: 'Tax summary', AppLang.hi: 'कर का सारांश', AppLang.gu: 'કરનો સારાંશ'},
  'tax_split': {
    AppLang.en: 'GST breakdown',
    AppLang.hi: 'जीएसटी का विवरण',
    AppLang.gu: 'જીએસટીની વિગતો',
  },
  'total_tax': {AppLang.en: 'Total tax', AppLang.hi: 'कुल कर', AppLang.gu: 'કુલ કર'},
  'tax_local': {
    AppLang.en: 'Within state',
    AppLang.hi: 'राज्य के भीतर',
    AppLang.gu: 'રાજ્યની અંદર',
  },
  'tax_interstate': {AppLang.en: 'Interstate', AppLang.hi: 'अंतरराज्यीय', AppLang.gu: 'આંતરરાજ્ય'},
  'hsn_code': {AppLang.en: 'HSN', AppLang.hi: 'एचएसएन', AppLang.gu: 'એચએસએન'},
  'gst_code': {AppLang.en: 'GST', AppLang.hi: 'जीएसटी', AppLang.gu: 'જીએસટી'},
  'gstin_code': {AppLang.en: 'GSTIN', AppLang.hi: 'जीएसटीआईएन', AppLang.gu: 'જીએસટીઆઈએન'},
  'buyer_gstin': {
    AppLang.en: 'Buyer GSTIN',
    AppLang.hi: 'खरीदार का जीएसटीआईएन',
    AppLang.gu: 'ગ્રાહકનો જીએસટીઆઈએન',
  },
  'cgst_label': {AppLang.en: 'CGST', AppLang.hi: 'सीजीएसटी', AppLang.gu: 'સીજીએસટી'},
  'sgst_label': {AppLang.en: 'SGST', AppLang.hi: 'एसजीएसटी', AppLang.gu: 'એસજીએસટી'},
  'igst_label': {AppLang.en: 'IGST', AppLang.hi: 'आईजीएसटी', AppLang.gu: 'આઈજીએસટી'},
  'pay_cash': {AppLang.en: 'Cash', AppLang.hi: 'नकद', AppLang.gu: 'રોકડ'},
  'pay_upi': {AppLang.en: 'UPI', AppLang.hi: 'यूपीआई', AppLang.gu: 'યુપીઆઈ'},
  'pay_bank': {
    AppLang.en: 'Bank transfer',
    AppLang.hi: 'बैंक ट्रांसफ़र',
    AppLang.gu: 'બેંક ટ્રાન્સફર',
  },
  'pay_on_credit': {AppLang.en: 'Credit', AppLang.hi: 'उधार', AppLang.gu: 'ઉધાર'},
  'print_bill': {
    AppLang.en: 'Print or save PDF',
    AppLang.hi: 'प्रिंट करें या पीडीएफ सहेजें',
    AppLang.gu: 'પ્રિન્ટ કરો અથવા પીડીએફ સાચવો',
  },
  'share_bill': {
    AppLang.en: 'Share invoice',
    AppLang.hi: 'बिल साझा करें',
    AppLang.gu: 'બિલ શેર કરો',
  },
  'print_receipt': {
    AppLang.en: 'Print receipt',
    AppLang.hi: 'रसीद प्रिंट करें',
    AppLang.gu: 'રસીદ પ્રિન્ટ કરો',
  },
  'print_a4': {
    AppLang.en: 'A4 invoice in color',
    AppLang.hi: 'रंगीन ए4 बिल',
    AppLang.gu: 'રંગીન એ૪ બિલ',
  },
  'print_thermal': {
    AppLang.en: '80 mm shop receipt',
    AppLang.hi: '80 मिमी की रसीद',
    AppLang.gu: '80 મિમીની રસીદ',
  },
  'receipt_pdf': {
    AppLang.en: 'Receipt PDF',
    AppLang.hi: 'रसीद की पीडीएफ',
    AppLang.gu: 'રસીદની પીડીએફ',
  },
  'a4_pdf': {
    AppLang.en: 'A4 invoice PDF',
    AppLang.hi: 'ए4 बिल की पीडीएफ',
    AppLang.gu: 'એ૪ બિલની પીડીએફ',
  },
  'thermal_pdf': {
    AppLang.en: '80 mm receipt PDF',
    AppLang.hi: '80 मिमी की रसीद की पीडीएफ',
    AppLang.gu: '80 મિમીની રસીદની પીડીએફ',
  },
  'share_text': {AppLang.en: 'Plain text', AppLang.hi: 'सादा टेक्स्ट', AppLang.gu: 'સાદું લખાણ'},
  'sale_return': {AppLang.en: 'Sales return', AppLang.hi: 'बिक्री वापसी', AppLang.gu: 'વેચાણ પરત'},
  'cancel_invoice': {
    AppLang.en: 'Cancel invoice',
    AppLang.hi: 'बिल रद्द करें',
    AppLang.gu: 'બિલ રદ કરો',
  },
  'load_bill': {
    AppLang.en: 'Preparing translated bill…',
    AppLang.hi: 'बिल तैयार हो रहा है…',
    AppLang.gu: 'બિલ તૈયાર થઈ રહ્યું છે…',
  },
  'terms': {
    AppLang.en: 'Subject to local jurisdiction. This is a computer generated invoice.',
    AppLang.hi: 'स्थानीय न्यायक्षेत्र लागू है। यह कंप्यूटर से बनाया गया बिल है।',
    AppLang.gu: 'સ્થાનિક ન્યાયક્ષેત્ર લાગુ પડે છે. આ બિલ કમ્પ્યુટર દ્વારા બનાવવામાં આવ્યું છે.',
  },
  'bill_title_normal': {
    AppLang.en: 'SALES INVOICE',
    AppLang.hi: 'बिक्री बिल',
    AppLang.gu: 'વેચાણ બિલ',
  },
  'bill_title_gst': {
    AppLang.en: 'TAX INVOICE (GST)',
    AppLang.hi: 'कर बिल (जीएसटी)',
    AppLang.gu: 'કર બિલ (જીએસટી)',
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
  'net_payable': {
    AppLang.en: 'NET PAYABLE',
    AppLang.hi: 'कुल देय राशि',
    AppLang.gu: 'કુલ ચૂકવવાની રકમ',
  },
  'amount_paid': {AppLang.en: 'Amount Paid', AppLang.hi: 'भुगतान राशि', AppLang.gu: 'ચૂકવેલ રકમ'},
  'balance_due': {
    AppLang.en: 'Balance / Udhaar',
    AppLang.hi: 'बाकी / उधार',
    AppLang.gu: 'બાકી / ઉધાર',
  },
  'status_prefix': {AppLang.en: 'STATUS', AppLang.hi: 'स्थिति', AppLang.gu: 'સ્થિતિ'},
  'paid_in_full': {
    AppLang.en: 'PAID IN FULL',
    AppLang.hi: 'पूर्ण भुगतान',
    AppLang.gu: 'સંપૂર્ણ ચુકવણી થઈ',
  },
  'partially_paid': {
    AppLang.en: 'PARTIALLY PAID',
    AppLang.hi: 'आंशिक भुगतान',
    AppLang.gu: 'આંશિક ચુકવણી થઈ',
  },
  'unpaid_credit': {
    AppLang.en: 'UNPAID / CREDIT',
    AppLang.hi: 'उधार / बाकी',
    AppLang.gu: 'બાકી / ઉધાર',
  },
  'cancelled': {AppLang.en: 'CANCELLED', AppLang.hi: 'रद्द', AppLang.gu: 'રદ કરેલ'},
  'thank_you': {
    AppLang.en: 'Thank you for shopping at Kamlesh Stores! Please visit again.',
    AppLang.hi: 'कमलेश स्टोर्स से खरीदारी करने के लिए धन्यवाद! फिर पधारें।',
    AppLang.gu: 'કમલેશ સ્ટોર્સમાંથી ખરીદી કરવા બદલ આભાર! ફરી પધારજો.',
  },
  'policy': {
    AppLang.en: 'Goods once sold will be exchanged as per shop policy.',
    AppLang.hi: 'बेचा गया माल दुकान के नियमों के अनुसार बदला जाएगा।',
    AppLang.gu: 'વેચાયેલો માલ દુકાનના નિયમો મુજબ બદલી આપવામાં આવશે.',
  },
  'bill_language': {AppLang.en: 'Bill language', AppLang.hi: 'बिल भाषा', AppLang.gu: 'બિલની ભાષા'},
  // Billing screen
  'walk_in_hint': {
    AppLang.en: 'Tap to select a retailer',
    AppLang.hi: 'ग्राहक चुनने के लिए टैप करें',
    AppLang.gu: 'ગ્રાહક પસંદ કરવા ટેપ કરો',
  },
  'wholesale': {AppLang.en: 'Wholesale', AppLang.hi: 'होलसेल', AppLang.gu: 'હોલસેલ'},
  'selling': {AppLang.en: 'Selling', AppLang.hi: 'रिटेल', AppLang.gu: 'રિટેલ'},
  'start_new_bill': {
    AppLang.en: 'Start a new bill',
    AppLang.hi: 'नया बिल शुरू करें',
    AppLang.gu: 'નવું બિલ શરૂ કરો',
  },
  'start_bill_hint': {
    AppLang.en: 'Find products by name, alias, category, SKU or barcode.',
    AppLang.hi: 'नाम, अन्य नाम, कैटेगरी, SKU या बारकोड से प्रोडक्ट खोजें।',
    AppLang.gu: 'નામ, અન્ય નામ, કેટેગરી, SKU અથવા બારકોડથી પ્રોડક્ટ શોધો.',
  },
  'review_bill': {AppLang.en: 'Review bill', AppLang.hi: 'बिल देखें', AppLang.gu: 'બિલ જુઓ'},
  'payment_method': {
    AppLang.en: 'Payment method',
    AppLang.hi: 'भुगतान का तरीका',
    AppLang.gu: 'ચૂકવણીની રીત',
  },
  'pay_cash_full': {
    AppLang.en: 'Cash (Full)',
    AppLang.hi: 'नकद (पूर्ण)',
    AppLang.gu: 'રોકડ (પૂર્ણ)',
  },
  'pay_upi_full': {AppLang.en: 'UPI (Full)', AppLang.hi: 'UPI (पूर्ण)', AppLang.gu: 'UPI (પૂર્ણ)'},
  'pay_bank_full': {
    AppLang.en: 'Bank transfer (Full)',
    AppLang.hi: 'बैंक ट्रांसफर (पूर्ण)',
    AppLang.gu: 'બેંક ટ્રાન્સફર (પૂર્ણ)',
  },
  'pay_custom': {
    AppLang.en: 'Custom / Partial (Udhaar)',
    AppLang.hi: 'आंशिक भुगतान (उधार)',
    AppLang.gu: 'આંશિક ચૂકવણી (ઉધાર)',
  },
  'pay_credit': {
    AppLang.en: 'Credit (Full Udhaar)',
    AppLang.hi: 'पूरा उधार',
    AppLang.gu: 'સંપૂર્ણ ઉધાર',
  },
  'amount_received_now': {
    AppLang.en: 'Amount received now (₹)',
    AppLang.hi: 'अभी मिली राशि (₹)',
    AppLang.gu: 'અત્યારે મળેલ રકમ (₹)',
  },
  'paid_now': {AppLang.en: 'Paid now', AppLang.hi: 'अभी भुगतान', AppLang.gu: 'અત્યારે ચૂકવેલ'},
  'remaining_udhaar': {
    AppLang.en: 'Remaining Udhaar',
    AppLang.hi: 'बाकी उधार',
    AppLang.gu: 'બાકી ઉધાર',
  },
  'save_invoice': {
    AppLang.en: 'Save invoice',
    AppLang.hi: 'बिल सेव करें',
    AppLang.gu: 'બિલ સેવ કરો',
  },
  'optional_customer_hint': {
    AppLang.en: 'Optional — tap to add customer name on bill',
    AppLang.hi: 'वैकल्पिक — बिल पर ग्राहक का नाम जोड़ने के लिए टैप करें',
    AppLang.gu: 'વૈકલ્પિક — બિલ પર ગ્રાહકનું નામ ઉમેરવા ટેપ કરો',
  },
  'required_udhaar_hint': {
    AppLang.en: 'Required for Udhaar / partial payment',
    AppLang.hi: 'उधार / आंशिक भुगतान के लिए आवश्यक',
    AppLang.gu: 'ઉધાર / આંશિક ચૂકવણી માટે જરૂરી',
  },
  'lines': {AppLang.en: 'lines', AppLang.hi: 'आइटम', AppLang.gu: 'આઇટમ'},
  'unit': {AppLang.en: 'Unit', AppLang.hi: 'इकाई', AppLang.gu: 'એકમ'},
  'quantity': {AppLang.en: 'Quantity', AppLang.hi: 'मात्रा', AppLang.gu: 'જથ્થો'},
  'per_unit': {AppLang.en: 'Per unit', AppLang.hi: 'प्रति इकाई', AppLang.gu: 'પ્રતિ એકમ'},
  'total_price': {AppLang.en: 'Total price', AppLang.hi: 'कुल कीमत', AppLang.gu: 'કુલ કિંમત'},
  'cancel': {AppLang.en: 'Cancel', AppLang.hi: 'रद्द करें', AppLang.gu: 'રદ કરો'},
  'add': {AppLang.en: 'Add', AppLang.hi: 'जोड़ें', AppLang.gu: 'ઉમેરો'},
  'update': {AppLang.en: 'Update', AppLang.hi: 'अपडेट', AppLang.gu: 'અપડેટ'},
  'search_hint': {
    AppLang.en: 'Name, alias, SKU or barcode',
    AppLang.hi: 'नाम, अन्य नाम, SKU या बारकोड',
    AppLang.gu: 'નામ, અન્ય નામ, SKU અથવા બારકોડ',
  },
  'all_categories': {
    AppLang.en: 'All categories',
    AppLang.hi: 'सभी कैटेगरी',
    AppLang.gu: 'બધી કેટેગરી',
  },
  'all': {AppLang.en: 'All', AppLang.hi: 'सभी', AppLang.gu: 'બધું'},
  'in_stock': {AppLang.en: 'In stock', AppLang.hi: 'स्टॉक में', AppLang.gu: 'સ્ટોકમાં'},
  'product': {AppLang.en: 'Product', AppLang.hi: 'प्रोडक्ट', AppLang.gu: 'પ્રોડક્ટ'},
  'open_product': {AppLang.en: 'Open', AppLang.hi: 'खोलें', AppLang.gu: 'ખોલો'},
  'active': {AppLang.en: 'Active', AppLang.hi: 'सक्रिय', AppLang.gu: 'સક્રિય'},
  'auto_price': {AppLang.en: 'Auto price', AppLang.hi: 'स्वचालित दर', AppLang.gu: 'આપમેળે ભાવ'},
  'active_products': {
    AppLang.en: 'Active products',
    AppLang.hi: 'सक्रिय प्रोडक्ट्स',
    AppLang.gu: 'સક્રિય પ્રોડક્ટ્સ',
  },
  'inventory_at_cost': {
    AppLang.en: 'Inventory at cost',
    AppLang.hi: 'स्टॉक मूल्य',
    AppLang.gu: 'સ્ટોક કિંમત',
  },
  'look_up_product': {
    AppLang.en: 'Look up a product',
    AppLang.hi: 'प्रोडक्ट खोजें',
    AppLang.gu: 'પ્રોડક્ટ શોધો',
  },
  'look_up_sub': {
    AppLang.en: 'Check prices, packs and stock',
    AppLang.hi: 'कीमत, पैक और स्टॉक देखें',
    AppLang.gu: 'કિંમત, પેક અને સ્ટોક જુઓ',
  },
  // Invoices / Udhaar / Customers
  'outstanding': {AppLang.en: 'Outstanding', AppLang.hi: 'बाकी / उधार', AppLang.gu: 'બાકી / ઉધાર'},
  'todays_invoices': {
    AppLang.en: "Today's invoices",
    AppLang.hi: 'आज के बिल',
    AppLang.gu: 'આજના બિલ',
  },
  'search_invoice_hint': {
    AppLang.en: 'Invoice # or customer',
    AppLang.hi: 'बिल नं. या ग्राहक',
    AppLang.gu: 'બિલ નં. અથવા ગ્રાહક',
  },
  'no_invoices': {
    AppLang.en: 'No invoices yet',
    AppLang.hi: 'कोई बिल नहीं',
    AppLang.gu: 'હજી કોઈ બિલ નથી',
  },
  'no_outstanding': {
    AppLang.en: 'No outstanding invoices',
    AppLang.hi: 'कोई बाकी बिल नहीं',
    AppLang.gu: 'કોઈ બાકી બિલ નથી',
  },
  'paid': {AppLang.en: 'Paid', AppLang.hi: 'चुकाया', AppLang.gu: 'ચૂકવેલ'},
  'due': {AppLang.en: 'Due', AppLang.hi: 'बाकी', AppLang.gu: 'બાકી'},
  'total_cust_outstanding': {
    AppLang.en: 'Total Customer Outstanding',
    AppLang.hi: 'कुल ग्राहक उधार',
    AppLang.gu: 'કુલ ગ્રાહક ઉધાર',
  },
  'overdue': {AppLang.en: 'Overdue', AppLang.hi: 'अतिदेय', AppLang.gu: 'મુદત વીતેલ'},
  'unpaid': {AppLang.en: 'Unpaid', AppLang.hi: 'अदत्त', AppLang.gu: 'બાકી'},
  'partial': {AppLang.en: 'Partial', AppLang.hi: 'आंशिक', AppLang.gu: 'આંશિક'},
  'ageing_breakdown': {
    AppLang.en: 'Ageing breakdown',
    AppLang.hi: 'बाकी अवधि विवरण',
    AppLang.gu: 'બાકી મુદત વિગત',
  },
  'search_cust_due': {
    AppLang.en: 'Search customer with due balance',
    AppLang.hi: 'बाकी वाले ग्राहक खोजें',
    AppLang.gu: 'બાકી વાળા ગ્રાહક શોધો',
  },
  'no_outstanding_bal': {
    AppLang.en: 'No outstanding balances found',
    AppLang.hi: 'कोई बाकी राशि नहीं मिली',
    AppLang.gu: 'કોઈ બાકી રકમ મળી નથી',
  },
  'choose_customer': {
    AppLang.en: 'Choose customer',
    AppLang.hi: 'ग्राहक चुनें',
    AppLang.gu: 'ગ્રાહક પસંદ કરો',
  },
  'collect_payment': {
    AppLang.en: 'Collect payment',
    AppLang.hi: 'भुगतान लें',
    AppLang.gu: 'રકમ વસૂલો',
  },
  'ledger': {AppLang.en: 'Ledger', AppLang.hi: 'खाता बही', AppLang.gu: 'ખાતાવહી'},
  'outstanding_balance': {
    AppLang.en: 'Outstanding balance',
    AppLang.hi: 'कुल बाकी राशि',
    AppLang.gu: 'કુલ બાકી રકમ',
  },
  'search_shop_phone': {
    AppLang.en: 'Shop, code or phone',
    AppLang.hi: 'दुकान, कोड या फोन',
    AppLang.gu: 'દુકાન, કોડ અથવા ફોન',
  },
  'no_customers': {
    AppLang.en: 'No customers found',
    AppLang.hi: 'कोई ग्राहक नहीं मिला',
    AppLang.gu: 'કોઈ ગ્રાહક મળ્યો નથી',
  },
  // Product details, stock management & delete
  'product_details': {
    AppLang.en: 'Product details',
    AppLang.hi: 'प्रोडक्ट विवरण',
    AppLang.gu: 'પ્રોડક્ટ વિગત',
  },
  'edit': {AppLang.en: 'Edit', AppLang.hi: 'बदलें', AppLang.gu: 'ફેરફાર'},
  'delete': {AppLang.en: 'Delete', AppLang.hi: 'हटाएं', AppLang.gu: 'ડિલીટ'},
  'save': {AppLang.en: 'Save', AppLang.hi: 'सेव करें', AppLang.gu: 'સેવ કરો'},
  'available_stock': {
    AppLang.en: 'Available stock',
    AppLang.hi: 'उपलब्ध स्टॉक',
    AppLang.gu: 'ઉપલબ્ધ સ્ટોક',
  },
  'archived': {AppLang.en: 'Archived', AppLang.hi: 'आर्काइव्ड', AppLang.gu: 'આર્કાઇવ કરેલ'},
  'low_stock_at': {
    AppLang.en: 'Low stock at',
    AppLang.hi: 'कम स्टॉक सीमा',
    AppLang.gu: 'ઓછો સ્ટોક સીમા',
  },
  'stock_add': {AppLang.en: 'Add', AppLang.hi: 'जोड़ें', AppLang.gu: 'ઉમેરો'},
  'stock_set': {AppLang.en: 'Update', AppLang.hi: 'अपडेट', AppLang.gu: 'અપડેટ'},
  'stock_remove': {AppLang.en: 'Remove', AppLang.hi: 'घटाएं', AppLang.gu: 'ઓછું કરો'},
  'stock_adjustment': {
    AppLang.en: 'Stock adjustment',
    AppLang.hi: 'स्टॉक बदलाव',
    AppLang.gu: 'સ્ટોક ફેરફાર',
  },
  'stock_increase_label': {
    AppLang.en: 'Add stock (+)',
    AppLang.hi: 'स्टॉक जोड़ें (+)',
    AppLang.gu: 'સ્ટોક ઉમેરો (+)',
  },
  'stock_set_label': {
    AppLang.en: 'Set exact stock (=)',
    AppLang.hi: 'सही स्टॉक सेट करें (=)',
    AppLang.gu: 'ચોક્કસ સ્ટોક સેટ કરો (=)',
  },
  'stock_decrease_label': {
    AppLang.en: 'Remove stock (-)',
    AppLang.hi: 'स्टॉक घटाएं (-)',
    AppLang.gu: 'સ્ટોક ઓછું કરો (-)',
  },
  'stock_damaged_label': {
    AppLang.en: 'Damaged stock (-)',
    AppLang.hi: 'खराब स्टॉक (-)',
    AppLang.gu: 'ખરાબ સ્ટોક (-)',
  },
  'adjust_or_damaged': {
    AppLang.en: 'Adjust or damaged stock',
    AppLang.hi: 'स्टॉक बदलें या खराब स्टॉक',
    AppLang.gu: 'સ્ટોક ફેરફાર અથવા ખરાબ સ્ટોક',
  },
  'reason': {AppLang.en: 'Reason', AppLang.hi: 'कारण', AppLang.gu: 'કારણ'},
  'stock_movements': {
    AppLang.en: 'Stock movements',
    AppLang.hi: 'स्टॉक हिस्ट्री',
    AppLang.gu: 'સ્ટોક હિસ્ટ્રી',
  },
  'price_history': {
    AppLang.en: 'Price history',
    AppLang.hi: 'कीमत हिस्ट्री',
    AppLang.gu: 'કિંમત હિસ્ટ્રી',
  },
  'delete_product': {
    AppLang.en: 'Delete product',
    AppLang.hi: 'प्रोडक्ट हटाएं',
    AppLang.gu: 'પ્રોડક્ટ ડિલીટ કરો',
  },
  'delete_product_confirm': {
    AppLang.en:
        'Are you sure you want to delete this product? If it is used in past bills or purchases, it will be archived safely instead.',
    AppLang.hi:
        'क्या आप यह प्रोडक्ट हटाना चाहते हैं? अगर यह पुराने बिल या खरीद में है तो इसे सुरक्षित आर्काइव किया जाएगा।',
    AppLang.gu:
        'શું તમે આ પ્રોડક્ટ ડિલીટ કરવા માંગો છો? જો તે જૂના બિલ અથવા ખરીદીમાં હોય તો તે સુરક્ષિત રીતે આર્કાઇવ થશે.',
  },
  'product_deleted': {
    AppLang.en: 'Product deleted.',
    AppLang.hi: 'प्रोडक्ट हटाया गया।',
    AppLang.gu: 'પ્રોડક્ટ ડિલીટ થયું.',
  },
  'product_archived': {
    AppLang.en: 'Product used in past bills — archived safely.',
    AppLang.hi: 'प्रोडक्ट पुराने बिल में है — आर्काइव किया गया।',
    AppLang.gu: 'પ્રોડક્ટ જૂના બિલમાં છે — આર્કાઇવ કર્યું.',
  },
  // UPI QR Code
  'upi_settings': {
    AppLang.en: 'Shop UPI QR settings',
    AppLang.hi: 'दुकान UPI QR सेटिंग्स',
    AppLang.gu: 'દુકાન UPI QR સેટિંગ્સ',
  },
  'upi_id': {AppLang.en: 'UPI ID', AppLang.hi: 'UPI ID', AppLang.gu: 'UPI ID'},
  'payee_name': {
    AppLang.en: 'Account / Shop name',
    AppLang.hi: 'खाता / दुकान का नाम',
    AppLang.gu: 'ખાતું / દુકાનનું નામ',
  },
  'setup_upi_qr': {
    AppLang.en: 'Tap to set your Shop UPI ID',
    AppLang.hi: 'अपनी दुकान की UPI ID सेट करें',
    AppLang.gu: 'તમારી દુકાનની UPI ID સેટ કરો',
  },
  'setup_upi_hint': {
    AppLang.en: 'Shows exact-amount UPI QR for instant payment.',
    AppLang.hi: 'सही राशि का UPI QR कोड दिखाएगा।',
    AppLang.gu: 'ચોક્કસ રકમનો UPI QR કોડ બતાવશે.',
  },
  'scan_to_pay': {
    AppLang.en: 'Scan to pay',
    AppLang.hi: 'भुगतान के लिए स्कैन करें',
    AppLang.gu: 'ચૂકવણી માટે સ્કેન કરો',
  },
  'upi_confirm_hint': {
    AppLang.en: 'After receiving payment in your UPI app, tap Save.',
    AppLang.hi: 'UPI ऐप में पेमेंट आने के बाद सेव दबाएं।',
    AppLang.gu: 'UPI એપમાં પેમેન્ટ આવ્યા પછી સેવ દબાવો.',
  },
  'not_set': {AppLang.en: 'Not set', AppLang.hi: 'सेट नहीं', AppLang.gu: 'સેટ નથી'},
};

String tr(AppLang lang, String key) => _dict[key]?[lang] ?? _dict[key]?[AppLang.en] ?? key;

final _guRegex = RegExp(r'[\u0A80-\u0AFF]');
final _hiRegex = RegExp(r'[\u0900-\u097F]');

const _commonWordsGu = <String, String>{
  'zeenat': 'ઝીનત',
  'zinat': 'ઝીનત',
  'masala': 'મસાલા',
  'rice': 'ચોખા',
  'oil': 'તેલ',
  'sugar': 'ખાંડ',
  'salt': 'મીઠું',
  'tea': 'ચા',
  'coffee': 'કોફી',
  'milk': 'દૂધ',
  'soap': 'સાબુ',
  'biscuit': 'બિસ્કિટ',
  'pan': 'પાન',
  'paan': 'પાન',
  'nagarvel': 'નાગરવેલ',
  'ghee': 'ઘી',
  'atta': 'લોટ',
  'flour': 'લોટ',
  'dal': 'દાળ',
  'daal': 'દાળ',
  'chana': 'ચણા',
  'moong': 'મગ',
  'toor': 'તુવેર',
  'jeera': 'જીરું',
  'haldi': 'હળદર',
  'mirch': 'મરચું',
  'dhaniya': 'ધાણા',
  'hing': 'હિંગ',
  'suji': 'સોજી',
  'poha': 'પૌંઆ',
  'maida': 'મેંદો',
  'besan': 'ચણાનો લોટ',
  'water': 'પાણી',
  'juice': 'જ્યૂસ',
  'cold': 'ઠંડું',
  'drink': 'ડ્રિંક',
  'shampoo': 'શેમ્પૂ',
  'paste': 'પેસ્ટ',
  'brush': 'બ્રશ',
  'powder': 'પાવડર',
  'pack': 'પેક',
  'packet': 'પેકેટ',
  'packets': 'પેકેટ',
  'piece': 'નંગ',
  'pieces': 'નંગ',
  'box': 'બોક્સ',
  'carton': 'કાર્ટન',
  'bag': 'બેગ',
  'bottle': 'બોટલ',
  'tin': 'ડબ્બો',
  'kg': 'કિલો',
  'gm': 'ગ્રામ',
  'ltr': 'લિટર',
  'bundle': 'બંડલ',
  'sample': 'સેમ્પલ',
  'premium': 'પ્રીમિયમ',
  'fresh': 'તાજું',
  'super': 'સુપર',
  'gold': 'ગોલ્ડ',
  'special': 'સ્પેશિયલ',
  'parle': 'પાર્લે',
  'maggi': 'મેગી',
  'detergent': 'ડિટર્જન્ટ',
  'surf': 'સર્ફ',
  'namkeen': 'નમકીન',
  'chips': 'ચિપ્સ',
  'chocolate': 'ચોકલેટ',
  'supari': 'સોપારી',
  'gutka': 'ગુટકા',
  'tobacco': 'તમાકુ',
  'mouth': 'માઉથ',
  'freshener': 'ફ્રેશનર',
};

const _commonWordsHi = <String, String>{
  'zeenat': 'ज़ीनात',
  'zinat': 'ज़ीनात',
  'masala': 'मसाला',
  'rice': 'चावल',
  'oil': 'तेल',
  'sugar': 'चीनी',
  'salt': 'नमक',
  'tea': 'चाय',
  'coffee': 'कॉफी',
  'milk': 'दूध',
  'soap': 'साबुन',
  'biscuit': 'बिस्किट',
  'pan': 'पान',
  'paan': 'पान',
  'nagarvel': 'नागरवेल',
  'ghee': 'घी',
  'atta': 'आटा',
  'flour': 'आटा',
  'dal': 'दाल',
  'daal': 'दाल',
  'jeera': 'जीरा',
  'haldi': 'हल्दी',
  'mirch': 'मिर्च',
  'dhaniya': 'धनिया',
  'hing': 'हींग',
  'pack': 'पैक',
  'packet': 'पैकेट',
  'packets': 'पैकेट',
  'piece': 'पीस',
  'pieces': 'पीस',
  'box': 'बॉक्स',
  'carton': 'कार्टन',
  'bag': 'बैग',
  'bottle': 'बोतल',
  'tin': 'टिन',
  'kg': 'किलो',
  'gm': 'ग्राम',
  'ltr': 'लीटर',
  'sample': 'सैंपल',
  'premium': 'प्रीमियम',
};

/// Prefer a saved name in the requested script. Localize any remaining Latin
/// words in mixed Gujarati names, including units attached to numbers.
String localizedProductName(String defaultName, List<dynamic>? aliases, AppLang lang) {
  if (lang == AppLang.en) return defaultName;
  final script = lang == AppLang.gu ? _guRegex : _hiRegex;
  var name = defaultName;
  for (final alias in aliases ?? const []) {
    final label = alias is Map ? alias['label']?.toString() : alias?.toString();
    if (label != null && script.hasMatch(label)) {
      name = label;
      break;
    }
  }
  if (lang == AppLang.gu) return _gujaratiProduct(name);
  return name.replaceAllMapped(_latinWord, (m) => _commonWordsHi[m[0]!.toLowerCase()] ?? m[0]!);
}

final _latinWord = RegExp('[A-Za-z]+');
