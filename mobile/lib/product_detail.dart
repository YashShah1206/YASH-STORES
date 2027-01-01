import 'brand.dart';
import 'bill_language.dart';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';
import 'catalog.dart';
import 'domain.dart';
import 'l10n.dart';
import 'product_form.dart';
import 'shared.dart';

String localDate(String raw) {
  final t = DateTime.parse(raw).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year}   ${two(t.hour)}:${two(t.minute)}';
}

class ProductIcon extends StatelessWidget {
  const ProductIcon(this.product, {super.key, this.size = 56});
  final Product product;
  final double size;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.square(
        dimension: size,
        child: product.photos.isEmpty
            ? ColoredBox(
                color: colors.primaryContainer,
                child: Icon(Icons.inventory_2_outlined, color: colors.onPrimaryContainer),
              )
            : Image.memory(base64Decode(product.photos.first['thumb']), fit: BoxFit.cover),
      ),
    );
  }
}

class ProductDetail extends ConsumerWidget {
  const ProductDetail(this.product, {super.key});
  final Product product;
  Future<void> history(BuildContext context, Future<List<Json>> records, bool prices) async {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: FutureBuilder<List<Json>>(
          future: records,
          builder: (context, state) {
            if (state.hasError) return Center(child: Text(errorText(state.error!)));
            if (!state.hasData) return const Center(child: CircularProgressIndicator());
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  prices ? 'Price history' : 'Stock movements',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                if (state.data!.isEmpty) const ListTile(title: Text('No records yet')),
                for (final r in state.data!)
                  if (prices)
                    ListTile(
                      title: Text(
                        "Selling ₹${rupees(r['snapshot']['sellingPaise'])}  ·  Wholesale ₹${rupees(r['snapshot']['wholesalePaise'])}",
                      ),
                      subtitle: Text(
                        [
                          "Purchase ₹${rupees(r['snapshot']['purchasePaise'])}",
                          for (final rate in rows(r['snapshot']['rates']))
                            "${rate['minimum']}+ ${rate['unit']}  ₹${rupees(rate['pricePaise'])}  ${rate['retailer']}",
                          localDate(r['createdAt']),
                        ].join('\n'),
                      ),
                    )
                  else
                    ListTile(
                      title: Text("${r['reason']}  ·  ${r['delta']} ${product.baseUnit}"),
                      subtitle: Text(localDate(r['createdAt'])),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _adjustStockDialog(
    BuildContext context,
    WidgetRef ref,
    Product p,
    AppLang lang,
    String initialType,
  ) async {
    final api = ref.read(apiProvider);
    String type = initialType;
    String unit = p.baseUnit;
    final qtyCtrl = TextEditingController(text: initialType == 'SET' ? '${p.stock}' : '1');
    final reasonCtrl = TextEditingController();
    final units = p.units.map((u) => u['unit'] as String).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(tr(lang, 'stock_adjustment')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr(lang, 'stock_adjustment')),
                items: [
                  DropdownMenuItem(
                    value: 'INCREASE',
                    child: Text(tr(lang, 'stock_increase_label')),
                  ),
                  DropdownMenuItem(value: 'SET', child: Text(tr(lang, 'stock_set_label'))),
                  DropdownMenuItem(
                    value: 'DECREASE',
                    child: Text(tr(lang, 'stock_decrease_label')),
                  ),
                  DropdownMenuItem(value: 'DAMAGED', child: Text(tr(lang, 'stock_damaged_label'))),
                ],
                onChanged: (v) => setLocal(() => type = v!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: unit,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr(lang, 'unit')),
                items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: (v) => setLocal(() => unit = v!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr(lang, 'quantity')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(labelText: tr(lang, 'reason')),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(lang, 'cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(lang, 'save'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final q = int.tryParse(qtyCtrl.text.trim());
    if (q == null || (type == 'SET' ? q < 0 : q <= 0)) return;
    final reason = reasonCtrl.text.trim().isEmpty
        ? (type == 'SET'
              ? 'Stock count updated'
              : type == 'INCREASE'
              ? 'Stock added'
              : 'Stock removed')
        : reasonCtrl.text.trim();
    try {
      await api.adjustStock(p.id, {
        'id': const Uuid().v4(),
        'type': type,
        'unit': unit,
        'quantity': q,
        'reason': reason,
      });
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      if (context.mounted) Navigator.pop(context, true);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  Future<void> _addPhoto(BuildContext context, WidgetRef ref, Product p, ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 75,
        requestFullMetadata: false,
      );
      if (file == null || !context.mounted) return;
      final bytes = await file.readAsBytes();
      if (!context.mounted) return;
      if (bytes.length > 1048576) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a JPEG, PNG or WebP photo under 1 MB.')),
        );
        return;
      }
      final api = ref.read(apiProvider);
      await api.saveProduct(p.id, {
        'name': p.name,
        'sku': p.sku,
        'barcode': p.barcode,
        'brand': p.brand,
        'description': p.description,
        'categoryId': p.categoryId,
        'hsn': p.hsn,
        'gstBps': p.gstBps,
        'inclusive': p.inclusive,
        'purchasePaise': p.purchase ?? 0,
        'sellingPaise': p.selling,
        'wholesalePaise': p.wholesale,
        'minStock': p.minimum,
        'active': p.active,
        'version': p.version,
        'aliases': p.aliases,
        'packs': p.packs,
        'rates': p.rates,
        'photoIds': [for (final img in p.photos) img['id']],
        'uploads': [base64Encode(bytes)],
      });
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Photo added.')));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  Future<void> _deleteProductDialog(
    BuildContext context,
    WidgetRef ref,
    Product p,
    AppLang lang,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(lang, 'delete_product')),
        content: Text(tr(lang, 'delete_product_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(lang, 'cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(lang, 'delete')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final res = await ref.read(apiProvider).deleteProduct(p.id);
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res['archived'] == true ? tr(lang, 'product_archived') : tr(lang, 'product_deleted'),
            ),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    final lang = ref.watch(langProvider);
    final b = BillLanguage(lang);
    final canEdit = api.user?.canEdit ?? false;
    final p = product;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(lang, 'product_details')),
        actions: [
          if (canEdit)
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined),
              label: Text(tr(lang, 'edit')),
              onPressed: () async {
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => ProductForm(product: p)),
                );
                if (saved == true && context.mounted) Navigator.pop(context, true);
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          StorePanel(
            shop: false,
            child: Row(
              children: [
                ProductIcon(p, size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        localizedProductName(p.name, p.aliases, lang),
                        style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        [
                          p.sku,
                          if (p.brand != null) localizedProductName(p.brand!, null, lang),
                          if (p.categoryLabel.isNotEmpty)
                            localizedProductName(p.categoryLabel, null, lang),
                        ].join('  ·  '),
                        style: const TextStyle(color: brass),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (p.barcode != null) Text('Barcode   ${p.barcode}'),
          if (p.description != null)
            Padding(padding: const EdgeInsets.only(top: 10), child: Text(p.description!)),
          if (p.aliases.isNotEmpty)
            Wrap(spacing: 6, children: [for (final name in p.aliases) Chip(label: Text(name))]),
          if (p.photos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final image in p.photos)
                    InkWell(
                      onTap: () {
                        final bytes = api.photo(p.id, image['id']);
                        showDialog(
                          context: context,
                          builder: (ctx) => Dialog(
                            child: FutureBuilder(
                              future: bytes,
                              builder: (context, state) => Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: CloseButton(onPressed: () => Navigator.pop(ctx)),
                                  ),
                                  if (state.hasData)
                                    Flexible(
                                      child: InteractiveViewer(child: Image.memory(state.data!)),
                                    )
                                  else if (state.hasError)
                                    Notice(errorText(state.error!))
                                  else
                                    const LinearProgressIndicator(),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(base64Decode(image['thumb']), width: 88, height: 88),
                      ),
                    ),
                ],
              ),
            ),
          if (canEdit && p.photos.length < 5)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _addPhoto(context, ref, p, ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Add photo (Camera)'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _addPhoto(context, ref, p, ImageSource.gallery),
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: const Text('Gallery'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.active ? tr(lang, 'available_stock') : tr(lang, 'archived'),
                  style: theme.textTheme.labelLarge,
                ),
                Text(
                  '${p.stock} × ${b.unit(p.baseUnit)}',
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text('${tr(lang, 'low_stock_at')} ${p.minimum}'),
                for (final pack in p.packs)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      "${p.stock ~/ pack['factor']} full ${b.unit(pack['unit'])}  ·  ${pack['factor']} ${b.unit(p.baseUnit)} each",
                    ),
                  ),
                if (canEdit) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => _adjustStockDialog(context, ref, p, lang, 'INCREASE'),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(tr(lang, 'stock_add')),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _adjustStockDialog(context, ref, p, lang, 'SET'),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: Text(tr(lang, 'stock_set')),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _adjustStockDialog(context, ref, p, lang, 'DECREASE'),
                        icon: const Icon(Icons.remove, size: 18),
                        label: Text(tr(lang, 'stock_remove')),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Prices per ${b.unit(p.baseUnit)}', style: theme.textTheme.titleMedium),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Text('Selling ₹${rupees(p.selling)}'),
              Text('Wholesale ₹${rupees(p.wholesale)}'),
              if (p.purchase != null) Text('Purchase ₹${rupees(p.purchase!)}'),
            ],
          ),
          for (final rate in p.rates)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text("${rate['minimum']}+ ${b.unit(rate['unit'])}"),
              subtitle: Text(rate['retailer'] == '' ? 'All retailers' : rate['retailer']),
              trailing: Text("₹${rupees(rate['pricePaise'])}"),
            ),
          if (p.active) ...[const Divider(height: 32), QuoteForm(p)],
          if (canEdit) ...[
            const Divider(height: 32),
            ListTile(
              leading: const Icon(Icons.tune),
              title: Text(tr(lang, 'adjust_or_damaged')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _adjustStockDialog(context, ref, p, lang, 'DAMAGED'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_vert),
              title: Text(tr(lang, 'stock_movements')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => history(context, api.movements(p.id), false),
            ),
            ListTile(
              leading: const TileIcon(Icons.history),
              title: Text(tr(lang, 'price_history')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => history(context, api.prices(p.id), true),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
                side: BorderSide(color: theme.colorScheme.error),
              ),
              onPressed: () => _deleteProductDialog(context, ref, p, lang),
              icon: const Icon(Icons.delete_outline),
              label: Text(tr(lang, 'delete_product')),
            ),
          ],
        ],
      ),
    );
  }
}

class QuoteForm extends ConsumerStatefulWidget {
  const QuoteForm(this.product, {super.key});
  final Product product;
  @override
  ConsumerState<QuoteForm> createState() => _QuoteFormState();
}

class _QuoteFormState extends ConsumerState<QuoteForm> {
  final quantities = <String, String>{};
  final overrides = <String, String>{};
  String retailer = '', mode = 'WHOLESALE';
  Json? result;
  String? error;
  bool busy = false, custom = false;
  void change(VoidCallback update) => setState(() {
    update();
    result = null;
    error = null;
  });

  Future<void> calculate() async {
    final lines = <Json>[];
    for (final entry in quantities.entries) {
      if (entry.value.isEmpty || entry.value == '0') continue;
      final n = int.tryParse(entry.value);
      final price = custom ? (overrides[entry.key] ?? '') : '';
      if (n == null || n < 1 || (price.isNotEmpty && paise(price) == null)) {
        setState(() => error = 'Check quantities and rates.');
        return;
      }
      lines.add({
        'unit': entry.key,
        'quantity': n,
        if (price.isNotEmpty) 'overridePaise': paise(price),
      });
    }
    if (lines.isEmpty) {
      setState(() => error = 'Add at least one quantity.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await ref.read(apiProvider).quote(widget.product.id, {
        'lines': lines,
        'mode': mode,
        'retailer': retailer,
      });
      if (mounted) setState(() => result = data);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final theme = Theme.of(context);
    return AbsorbPointer(
      absorbing: busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Price & stock preview',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const Text('Combine pack sizes. This does not change stock.'),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'WHOLESALE', label: Text('Wholesale')),
              ButtonSegment(value: 'SELLING', label: Text('Selling')),
            ],
            selected: {mode},
            onSelectionChanged: (v) => change(() => mode = v.first),
          ),
          if (mode == 'WHOLESALE')
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: TextField(
                decoration: const InputDecoration(labelText: 'Retailer code (optional)'),
                onChanged: (v) => change(() => retailer = v),
              ),
            ),
          if (ref.watch(apiProvider).user?.canEdit == true)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Negotiated rates'),
              value: custom,
              onChanged: (v) => change(() => custom = v),
            ),
          for (final unit in p.units)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: ValueKey<String>(unit['unit']),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: "${unit['unit']} qty", hintText: '0'),
                      onChanged: (v) => change(() => quantities[unit['unit']] = v.trim()),
                    ),
                  ),
                  if (custom) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        initialValue: overrides[unit['unit']],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Rate',
                          prefixText: '₹ ',
                          hintText: 'Auto',
                        ),
                        onChanged: (v) => change(() => overrides[unit['unit']] = v.trim()),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: busy ? null : calculate,
            icon: const Icon(Icons.calculate_outlined),
            label: Text(busy ? 'Calculating…' : 'Calculate'),
          ),
          if (error != null) Notice(error!),
          if (result != null) ...[
            const SizedBox(height: 16),
            for (final line in rows(result!['lines']))
              Text(
                "${line['quantity']} ${line['unit']} × ₹${rupees(line['pricePaise'])}  ·  ${line['source'].toString().toLowerCase()}",
              ),
            Text("Total ₹${rupees(result!['totalPaise'])}", style: theme.textTheme.titleLarge),
            Text("Uses ${result!['baseQuantity']} × ${p.baseUnit}"),
            if (result!['remaining'] < 0)
              Notice("Short by ${-result!['remaining']} × ${p.baseUnit}")
            else
              Text("Remaining ${result!['remaining']} × ${p.baseUnit}"),
          ],
        ],
      ),
    );
  }
}
