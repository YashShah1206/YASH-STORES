typedef Json = Map<String, dynamic>;
List<Json> rows(dynamic data) => (data as List? ?? []).cast<Json>().toList();

// Convert the typed rupee value without floating-point rounding.
// Accepts decimals like 100.5, .50, 100., commas (1,250.50), and GU/HI digits.
int? paise(String value) {
  const gu = '૦૧૨૩૪૫૬૭૮૯';
  const hi = '०१२३४५६७८९';
  final buf = StringBuffer();
  for (final ch in value.trim().replaceAll(',', '').replaceAll('₹', '').replaceAll(' ', '').split('')) {
    final gi = gu.indexOf(ch);
    final hiIdx = hi.indexOf(ch);
    if (gi >= 0) {
      buf.write(gi);
    } else if (hiIdx >= 0) {
      buf.write(hiIdx);
    } else {
      buf.write(ch);
    }
  }
  final normalized = buf.toString();
  final match = RegExp(r'^(\d{0,8})(?:\.(\d{0,2}))?$').firstMatch(normalized);
  if (match == null) return null;
  final whole = match[1]!;
  final frac = match[2] ?? '';
  if (whole.isEmpty && frac.isEmpty) return null;
  final amount = (whole.isEmpty ? 0 : int.parse(whole)) * 100 + int.parse(frac.padRight(2, '0'));
  return amount <= 2147483647 ? amount : null;
}

String rupees(int amount) => '${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}';

String _stockDigits(String raw) => raw.trim().replaceAllMapped(RegExp(r'[૦-૯०-९]'), (match) {
  final digit = match[0]!.codeUnitAt(0);
  return (digit - (digit >= 0xAE6 ? 0xAE6 : 0x966)).toString();
});

// Store amounts have 3 decimal places. Pack counts remain whole numbers.
num? stockQuantity(String raw) {
  final text = _stockDigits(raw);
  if (!RegExp(r'^(?:\d{1,10}(?:\.\d{0,3})?|\.\d{1,3})$').hasMatch(text)) return null;
  final value = num.parse(text);
  if (value > 2147483647) return null;
  return value == value.toInt() ? value.toInt() : value;
}

// Match only explicit weights. Names like "Box 12" are entered manually.
num? weightInKg(String base, String name) {
  if (!const {'kg', 'kgs', 'kilogram', 'kilograms', 'કિલો', 'કિગ્રા', 'किलो', 'किग्रा'}
      .contains(base.trim().toLowerCase())) return null;
  final match = RegExp(
    r'^(\d+(?:\.\d+)?|\.\d+)\s*(kg|kgs|kilograms?|કિલો|કિગ્રા|किलो|किग्रा|g|gms?|grams?|ગ્રામ|ग्राम)$',
  ).firstMatch(_stockDigits(name).toLowerCase());
  if (match == null) return null;
  final value = stockQuantity(match[1]!);
  if (value == null) return null;
  if (!const {'g','gm','gms','gram','grams','ગ્રામ','ग्राम'}.contains(match[2])) return value;
  if (value is! int) return null;
  return value % 1000 == 0 ? value ~/ 1000 : value / 1000;
}

String packSize(num factor) => factor == factor.toInt()
    ? factor.toInt().toString()
    : factor.toStringAsFixed(3);

int fullPacks(num stock, num factor) => (stock * 1000).round() ~/ (factor * 1000).round();

class Member {
  Member(Json data)
    : id = data['id'],
      name = data['displayName'],
      username = data['username'],
      email = data['email'],
      role = data['role'],
      active = data['active'],
      version = data['version'];
  final String id, name, username, role;
  final String? email;
  final bool active;
  final int version;
  bool get owner => role == 'OWNER';
  bool get canEdit => owner || role == 'ADMIN';
}

class Category {
  Category(Json data)
    : id = data['id'],
      name = data['name'],
      parentId = data['parentId'],
      version = data['version'];
  final int version;
  final String id, name;
  final String? parentId;
  String label(List<Category> all) {
    for (final parent in all) {
      if (parent.id == parentId) return '${parent.name} / $name';
    }
    return name;
  }
}

class Product {
  Product(Json data)
    : id = data['id'],
      name = data['name'],
      sku = data['sku'],
      baseUnit = data['baseUnit'],
      barcode = data['barcode'],
      hsn = data['hsn'],
      gstBps = data['gstBps'],
      inclusive = data['inclusive'] ?? false,
      categoryLabel = [
        if (data['category']?['parent'] != null) data['category']['parent']['name'],
        if (data['category'] != null) data['category']['name'],
      ].join(' / '),
      aliases = rows(data['aliases']).map((a) => a['label'] as String).toList(),
      photos = rows(data['photos']),
      packs = rows(data['packs']),
      rates = rows(data['rates']),
      categoryId = data['categoryId'],
      brand = data['brand'],
      description = data['description'],
      purchase = data['purchasePaise'],
      selling = data['sellingPaise'],
      wholesale = data['wholesalePaise'],
      stock = data['stock'],
      minimum = data['minStock'],
      active = data['active'],
      version = data['version'];
  final String id, name, sku, baseUnit;
  final String? barcode;
  final String? hsn;
  final int? gstBps;
  final bool inclusive;
  final String categoryLabel;
  final List<String> aliases;
  final List<Json> packs, rates, photos;
  List<Json> get units => [
    {'unit': baseUnit, 'factor': 1},
    ...packs,
  ];
  final String? categoryId, brand, description;
  final int? purchase;
  final int selling, wholesale, version;
  final num stock, minimum;
  final bool active;
}

class ProductPage {
  ProductPage(Json response)
    : total = response['total'],
      suggestions = rows(response['suggestions']),
      items = (response['items'] as List).cast<Json>().map(Product.new).toList();
  final int total;
  final List<Json> suggestions;
  final List<Product> items;
}
