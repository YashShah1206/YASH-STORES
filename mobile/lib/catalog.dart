import 'brand.dart';
import 'bill_language.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'domain.dart';
import 'l10n.dart';
import 'product_detail.dart';
import 'product_form.dart';
import 'shared.dart';

typedef Filter = ({String search, String status, int offset, String? category, String stock});
final productsProvider = FutureProvider.family<ProductPage, Filter>(
  (ref, f) => ref
      .watch(apiProvider)
      .products(f.search, f.status, f.offset, categoryId: f.category, stock: f.stock),
);
final summaryProvider = FutureProvider<Json>((ref) => ref.watch(apiProvider).summary());

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key, this.inventory = false, this.initialStock = 'all', this.select});
  final bool inventory;
  final String initialStock;
  final ValueChanged<Product>? select;
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogState();
}

class _CatalogState extends ConsumerState<CatalogScreen> {
  final search = TextEditingController();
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
    search.dispose();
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
              controller: search,
              textInputAction: TextInputAction.search,
              onChanged: (value) {
                debounce?.cancel();
                debounce = Timer(
                  const Duration(milliseconds: 200),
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
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: search,
                  builder: (ctx, v, _) => v.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          tooltip: 'Clear search',
                          onPressed: () {
                            debounce?.cancel();
                            search.clear();
                            setState(() {
                              query = '';
                              offset = 0;
                            });
                          },
                        ),
                ),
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
          if (categories.isNotEmpty)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(tr(lang, 'all')),
                      selected: category == null,
                      onSelected: (_) => setState(() {
                        category = null;
                        offset = 0;
                      }),
                    ),
                  ),
                  for (final c in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(localizedProductName(c.name, null, lang)),
                        selected: category == c.id,
                        onSelected: (_) => setState(() {
                          category = category == c.id ? null : c.id;
                          offset = 0;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 2),
            child: Row(
              children: [
                Expanded(
                  child: results.maybeWhen(
                    data: (d) => Text(
                      '${d.total} ${tr(lang, d.total == 1 ? 'product' : 'nav_products')}',
                      style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant),
                    ),
                    orElse: () => const SizedBox.shrink(),
                  ),
                ),
                if (!inventory && widget.select == null)
                  DropdownButton<String>(
                    value: status,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final state in ['active', 'archived', 'all'])
                        DropdownMenuItem(value: state, child: Text(tr(lang, state))),
                    ],
                    onChanged: (v) => setState(() {
                      status = v!;
                      offset = 0;
                    }),
                  ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () {
                    ref.invalidate(productsProvider(filter));
                    ref.invalidate(categoriesProvider);
                  },
                  icon: const Icon(Icons.refresh_rounded),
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
                          const TileIcon(Icons.inventory_2_outlined, size: 70),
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
                                title: Text(BillLanguage(lang).product(row)),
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
                final totalPages = (data.total / 30).ceil().clamp(1, 9999);
                final currentPage = (offset ~/ 30) + 1;
                return Column(
                  children: [
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () => ref.refresh(productsProvider(filter).future),
                        child: LayoutBuilder(
                          builder: (ctx, constraints) {
                            final w = constraints.maxWidth;
                            final cols = w >= 900
                                ? 4
                                : w >= 620
                                ? 3
                                : 2;
                            return GridView.builder(
                              key: ValueKey(filter),
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(12, 6, 12, totalPages > 1 ? 12 : 96),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 12,
                                mainAxisExtent: lang == AppLang.en ? 268 : 282,
                              ),
                              itemCount: data.items.length,
                              itemBuilder: (ctx, i) {
                                final item = data.items[i];
                                return ProductCard(
                                  item,
                                  onTap: () => open(item),
                                  inventory: inventory,
                                  selecting: widget.select != null,
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                    if (totalPages > 1)
                      _PaginationBar(
                        page: currentPage,
                        totalPages: totalPages,
                        onSelect: (p) => setState(() => offset = (p - 1) * 30),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({required this.page, required this.totalPages, required this.onSelect});
  final int page;
  final int totalPages;
  final ValueChanged<int> onSelect;

  List<int> _visiblePages() {
    if (totalPages <= 5) return [for (var i = 1; i <= totalPages; i++) i];
    final start = (page - 2).clamp(1, totalPages - 4);
    return [for (var i = start; i < start + 5; i++) i];
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pages = _visiblePages();
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Previous page',
            visualDensity: VisualDensity.compact,
            onPressed: page > 1 ? () => onSelect(page - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 22),
          ),
          for (final p in pages)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: p == page ? null : () => onSelect(p),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: p == page ? colors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p == page ? colors.primary : colors.outlineVariant),
                  ),
                  child: Text(
                    '$p',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p == page ? colors.onPrimary : colors.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Next page',
            visualDensity: VisualDensity.compact,
            onPressed: page < totalPages ? () => onSelect(page + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 22),
          ),
        ],
      ),
    );
  }
}

// In-memory HD photo cache so full 1200×1200 product images load once and render crystal clear.
final _hdPhotoCache = <String, Uint8List>{};

class _HdProductPhoto extends ConsumerStatefulWidget {
  const _HdProductPhoto({
    required this.productId,
    required this.photoId,
    required this.thumbBase64,
  });
  final String productId;
  final String photoId;
  final String thumbBase64;
  @override
  ConsumerState<_HdProductPhoto> createState() => _HdProductPhotoState();
}

class _HdProductPhotoState extends ConsumerState<_HdProductPhoto> {
  Uint8List? _hdBytes;
  late Uint8List _thumbBytes = base64Decode(widget.thumbBase64);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_HdProductPhoto old) {
    super.didUpdateWidget(old);
    if (old.photoId != widget.photoId) {
      _thumbBytes = base64Decode(widget.thumbBase64);
      _hdBytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final key = '${widget.productId}:${widget.photoId}';
    final cached = _hdPhotoCache[key];
    if (cached != null) {
      if (mounted) setState(() => _hdBytes = cached);
      return;
    }
    try {
      final bytes = await ref.read(apiProvider).photo(widget.productId, widget.photoId);
      if (bytes.isNotEmpty) {
        if (_hdPhotoCache.length > 150) _hdPhotoCache.remove(_hdPhotoCache.keys.first);
        _hdPhotoCache[key] = bytes;
        if (mounted) setState(() => _hdBytes = bytes);
      }
    } catch (_) {
      // Keep thumbnail fallback silently on transient offline errors.
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Image.memory(
        _hdBytes ?? _thumbBytes,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
      ),
    ),
  );
}

class ProductCard extends ConsumerWidget {
  const ProductCard(
    this.item, {
    super.key,
    required this.onTap,
    this.inventory = false,
    this.selecting = false,
  });
  final Product item;
  final VoidCallback onTap;
  final bool inventory;
  final bool selecting;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final unit = BillLanguage(lang).unit(item.baseUnit);
    final low = item.stock <= item.minimum;
    final out = item.stock == 0;
    final tone = out
        ? colors.error
        : low
        ? colors.tertiary
        : colors.primary;
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Full-width big Blinkit-style product image
            SizedBox(
              height: 128,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  item.photos.isEmpty
                      ? ColoredBox(
                          color: dark ? const Color(0xFF232C26) : const Color(0xFFF2F5F3),
                          child: Icon(
                            Icons.inventory_2_outlined,
                            size: 46,
                            color: colors.onSurfaceVariant.withValues(alpha: .55),
                          ),
                        )
                      : _HdProductPhoto(
                          productId: item.id,
                          photoId: item.photos.first['id'].toString(),
                          thumbBase64: item.photos.first['thumb'].toString(),
                        ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: dark ? const Color(0xE61A1F1C) : Colors.white.withValues(alpha: .94),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: tone.withValues(alpha: .45)),
                      ),
                      child: Text(
                        out ? tr(lang, 'out_of_stock').toUpperCase() : '${item.stock} $unit',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: tone),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizedProductName(item.name, item.aliases, lang),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        unit,
                        if (item.brand != null) localizedProductName(item.brand!, null, lang),
                        if (!item.active) tr(lang, 'archived'),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                inventory ? 'Min ${item.minimum}' : '₹${rupees(item.wholesale)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium?.copyWith(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: colors.onSurface,
                                ),
                              ),
                              if (!inventory)
                                Text('/ $unit', style: text.bodySmall?.copyWith(fontSize: 10.5)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(
                            color: out ? colors.surfaceContainerHighest : colors.primaryContainer,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: out ? colors.outlineVariant : colors.primary,
                              width: 1.4,
                            ),
                          ),
                          child: Text(
                            tr(
                              lang,
                              selecting ? 'add' : (inventory ? 'edit' : 'open_product'),
                            ).toUpperCase(),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: out ? colors.onSurfaceVariant : colors.primary,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
