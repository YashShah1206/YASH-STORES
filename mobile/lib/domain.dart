typedef Json = Map<String, dynamic>;
List<Json> rows(dynamic data) => (data as List? ?? []).cast<Json>().toList();

// Convert the typed rupee value without floating-point rounding.
int? paise(String value) {
  final match = RegExp(r'^(\d{1,8})(?:\.(\d{1,2}))?$').firstMatch(value.trim());
  if (match == null) return null;
  final amount = int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return amount <= 2147483647 ? amount : null;
}

String rupees(int amount) => '${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}';

class Member {
  Member(Json data)
    : id = data['id'],
      name = data['displayName'],
      username = data['username'],
      role = data['role'],
      active = data['active'],
      version = data['version'];
  final String id, name, username, role;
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
  final int selling, wholesale, stock, minimum, version;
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
