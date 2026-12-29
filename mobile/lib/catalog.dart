import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'domain.dart';
import 'l10n.dart';
import 'product_detail.dart';
import 'product_form.dart';
import 'shared.dart';

typedef Filter = ({String search, String status, int offset, String? category, String stock});
final productsProvider = FutureProvider.autoDispose.family<ProductPage, Filter>(
  (ref, f) => ref
      .watch(apiProvider)
      .products(f.search, f.status, f.offset, categoryId: f.category, stock: f.stock),
);
final summaryProvider = FutureProvider.autoDispose<Json>((ref) => ref.watch(apiProvider).summary());

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key, this.inventory = false, this.initialStock = 'all', this.select});
  final bool inventory;
  final String initialStock;
  final ValueChanged<Product>? select;
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogState();
}

class _CatalogState extends ConsumerState<CatalogScreen> {
  String query = '';
  String status = 'active';
  String? category;
  late String stock = widget.initialStock;
  int offset = 0;
  Timer? debounce;
  Filter get filter =>
      (search: query, status: status, offset: offset, category: category, stock: stock);
  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  Future<void> open([Product? product, String? alias]) async {
    if (widget.select != null && product != null) {
      widget.select!(product);
      return;
    }
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => product == null || alias != null
            ? ProductForm(product: product, addAlias: alias)
            : ProductDetail(product),
      ),
    );
    if (saved == true && mounted) {
      setState(() => offset = 0);
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Product saved')));
    }
  }

  Future<void> suggestion(Json row, bool add) async {
    try {
      final item = await ref.read(apiProvider).product(row['id']);
      if (mounted) await open(item, add ? query : null);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    final canEdit = (ref.watch(apiProvider).user?.canEdit ?? false) && widget.select == null;
    final results = ref.watch(productsProvider(filter));
    final categories = ref.watch(categoriesProvider).asData?.value ?? <Category>[];
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inventory = widget.inventory;
    return Scaffold(
      floatingActionButton: canEdit && !inventory
          ? FloatingActionButton.extended(
              onPressed: () => open(),
              icon: const Icon(Icons.add),
              label: Text(tr(lang, 'product')),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (value) {
                debounce?.cancel();
                debounce = Timer(
                  const Duration(milliseconds: 260),
                  () => setState(() {
                    query = value.trim();
                    offset = 0;
                  }),
                );
              },
              decoration: InputDecoration(
                filled: true,
                fillColor: colors.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.search),
                hintText: tr(lang, 'search_hint'),
              ),
            ),
          ),
          if (inventory)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  for (final e in {
                    'all': tr(lang, 'all'),
                    'low': tr(lang, 'low_stock'),
                    'out': tr(lang, 'out_of_stock'),
                    'available': tr(lang, 'in_stock'),
                  }.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: stock == e.key,
                        onSelected: (_) => setState(() {
                          stock = e.key;
                          offset = 0;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<String>(
                    value: category ?? '',
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(value: '', child: Text(tr(lang, 'all_categories'))),
                      for (final c in categories)
                        DropdownMenuItem(
                          value: c.id,
                          child: Text(c.label(categories), overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      category = v == '' ? null : v;
                      offset = 0;
                    }),
                  ),
                ),
                if (!inventory && widget.select == null) ...[
                  const SizedBox(width: 10),
                  DropdownButton<String>(
                    value: status,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(value: 'archived', child: Text('Archived')),
                      DropdownMenuItem(value: 'all', child: Text('All')),
                    ],
                    onChanged: (v) => setState(() {
                      status = v!;
                      offset = 0;
                    }),
                  ),
                ],
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () {
                    ref.invalidate(productsProvider(filter));
                    ref.invalidate(categoriesProvider);
                    setState(() => category = null);
                  },
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          Expanded(
            child: results.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Retry(e, () => ref.invalidate(productsProvider(filter))),
              data: (data) {
                if (data.items.isEmpty && offset == 0) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(Icons.inventory_2_outlined, size: 52, color: colors.primary),
                          const SizedBox(height: 12),
                          Text(
                            query.isEmpty
                                ? 'No products here yet'
                                : 'No products match your search',
                            style: theme.textTheme.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          if (query.isEmpty && canEdit && status == 'active' && !inventory)
                            const Text('Tap + Product to add the first one.'),
                          if (data.suggestions.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            Text('Possible matches', style: theme.textTheme.titleMedium),
                            for (final row in data.suggestions)
                              ListTile(
                                title: Text(row['name']),
                                subtitle: Text(row['sku']),
                                onTap: () => suggestion(row, false),
                                trailing: canEdit
                                    ? TextButton(
                                        onPressed: () => suggestion(row, true),
                                        child: const Text('Add alias'),
                                      )
                                    : null,
                              ),
                          ],
                          if (query.isNotEmpty && canEdit)
                            TextButton.icon(
                              icon: const Icon(Icons.link),
                              label: const Text('Link name to existing product'),
                              onPressed: () async {
                                final picked = await Navigator.push<Product>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (ctx) => Scaffold(
                                      appBar: AppBar(title: const Text('Choose a product')),
                                      body: CatalogScreen(select: (p) => Navigator.pop(ctx, p)),
                                    ),
                                  ),
                                );
                                if (picked != null && mounted) await open(picked, query);
                              },
                            ),
                        ],
                      ),
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(productsProvider(filter).future),
                  child: ListView(
                    key: ValueKey(filter),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 94),
                    children: [
                      Text(
                        '${data.total} ${data.total == 1 ? 'product' : 'products'}',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 6),
                      for (final item in data.items)
                        ProductCard(item, onTap: () => open(item), inventory: inventory),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (offset > 0)
                            TextButton(
                              onPressed: () => setState(() => offset -= 30),
                              child: const Text('Previous'),
                            ),
                          if (offset + data.items.length < data.total)
                            TextButton(
                              onPressed: () => setState(() => offset += 30),
                              child: const Text('Next 30'),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ProductCard extends ConsumerWidget {
  const ProductCard(this.item, {super.key, required this.onTap, this.inventory = false});
  final Product item;
  final VoidCallback onTap;
  final bool inventory;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    final colors = Theme.of(context).colorScheme;
    final low = item.stock <= item.minimum;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProductIcon(item),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          localizedProductName(item.name, item.aliases, lang),
                          style: Theme.of(
                            context,
                          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          [item.sku, ?item.brand, if (!item.active) 'Archived'].join('  ·  '),
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                        if (item.aliases.isNotEmpty)
                          Text(
                            item.aliases.join('  ·  '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  if (!inventory)
                    Text(
                      '₹${rupees(item.selling)} / ${item.baseUnit}',
                      style: TextStyle(color: colors.primary, fontWeight: FontWeight.bold),
                    ),
                  if (!inventory) Text('${tr(lang, 'wholesale')} ₹${rupees(item.wholesale)}'),
                  Text(
                    item.stock == 0
                        ? tr(lang, 'out_of_stock')
                        : '${item.stock} × ${item.baseUnit}${low ? '  ·  ${tr(lang, 'low_stock')}' : ''}',
                    style: TextStyle(
                      color: low ? colors.error : colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (inventory) Text('Minimum ${item.minimum}'),
                  if (inventory)
                    for (final p in item.packs)
                      Text("${item.stock ~/ p['factor']} full ${p['unit']}"),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
