import 'brand.dart';
import 'package:material_ui/material_ui.dart';
import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';
import 'domain.dart';
import 'shared.dart';

class ProductForm extends ConsumerStatefulWidget {
  const ProductForm({super.key, this.product, this.addAlias});
  final Product? product;
  final String? addAlias;
  @override
  ConsumerState<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<ProductForm> {
  final form = GlobalKey<FormState>();
  final fields = <String, dynamic>{};
  late String? category = widget.product?.categoryId;
  late bool active = widget.product?.active ?? true;
  late final packs = <Json>[...?widget.product?.packs];
  late final rates = [for (final r in widget.product?.rates ?? <Json>[]) Json.of(r)];
  late bool inclusive = widget.product?.inclusive ?? false;
  late final images = <Json>[...?widget.product?.photos];
  late String base = widget.product?.baseUnit ?? '';
  String opening = '0';
  bool picking = false;
  bool saving = false;
  String? error;

  Future<void> pick(ImageSource source) async {
    setState(() => picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 78,
        requestFullMetadata: false,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 1048576) throw const FormatException();
      setState(() => images.add({'thumb': base64Encode(bytes)}));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a JPEG, PNG or WebP photo under 1 MB.')),
        );
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> configure(bool price, [Json? old]) async {
    if (base.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter the smallest stock unit first.')));
      return;
    }
    final units = <String>[base, for (final p in packs) p['unit']];
    final result = await showDialog<Json>(
      context: context,
      builder: (_) => _OptionDialog(price: price, units: units, old: old),
    );
    if (result == null || !mounted) return;
    if (!price &&
        (units.any(
          (u) => u.toLowerCase() == result['unit'].toString().toLowerCase() && u != old?['unit'],
        ))) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('That unit already exists.')));
      return;
    }
    setState(() {
      final list = price ? rates : packs;
      if (old == null) {
        if (!price && result['pricePaise'] != null) {
          final packPrice = result.remove('pricePaise') as int;
          list.add(result);
          rates.removeWhere(
            (r) => r['unit'] == result['unit'] && r['minimum'] == 1 && (r['retailer'] ?? '') == '',
          );
          rates.add({
            'unit': result['unit'],
            'minimum': 1,
            'pricePaise': packPrice,
            'retailer': '',
          });
        } else {
          list.add(result);
        }
      } else {
        final packPrice = !price ? result.remove('pricePaise') as int? : null;
        list[list.indexOf(old)] = result;
        if (!price) {
          for (final r in rates) {
            if (r['unit'] == old['unit']) r['unit'] = result['unit'];
          }
          if (packPrice != null) {
            rates.removeWhere(
              (r) => r['unit'] == result['unit'] && r['minimum'] == 1 && (r['retailer'] ?? '') == '',
            );
            rates.add({
              'unit': result['unit'],
              'minimum': 1,
              'pricePaise': packPrice,
              'retailer': '',
            });
          }
        }
      }
    });
  }

  Widget heading(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 14),
    child: Row(
      children: [
        TileIcon(icon, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  Widget field(
    String key,
    String title,
    String? initial, {
    bool price = false,
    bool number = false,
    bool optional = false,
    int? maxLength,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        key: ValueKey(key),
        initialValue: initial,
        onChanged: key == 'baseUnit'
            ? (value) {
                final next = value.trim();
                setState(() {
                  for (final r in rates) {
                    if (r['unit'] == base) r['unit'] = next;
                  }
                  base = next;
                });
              }
            : key == 'openingStock'
            ? (value) => setState(() => opening = value)
            : null,
        maxLength: maxLength,
        decoration: InputDecoration(
          labelText: title,
          prefixText: price ? '₹ ' : null,
          counterText: '',
        ),
        keyboardType: price || number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        validator: (raw) {
          final value = raw?.trim() ?? '';
          if (value.isEmpty && !optional) return 'Required';
          if (price && paise(value) == null) return 'Enter a rupee amount with up to two decimals';
          if (number && stockQuantity(value) == null) {
            return 'Use zero or more, with up to 3 decimal places';
          }
          return null;
        },
        onSaved: (raw) {
          final text = raw?.trim() ?? '';
          fields[key] = price
              ? paise(text)
              : number
              ? stockQuantity(text)
              : text.isEmpty
              ? null
              : text;
        },
      ),
    );
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    form.currentState!.save();
    final item = widget.product;
    if (item != null && item.active && !active) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Archive product?'),
          content: const Text(
            'It will be hidden from the active list. Stock and history stay saved.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Archive'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref.read(apiProvider).saveProduct(item?.id, {
        ...fields,
        'packs': packs,
        'rates': rates,
        'inclusive': inclusive,
        'photoIds': [
          for (final image in images)
            if (image['id'] != null) image['id'],
        ],
        'uploads': [
          for (final image in images)
            if (image['id'] == null) image['thumb'],
        ],
        'categoryId': category,
        if (item != null) ...{'active': active, 'version': item.version},
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          error = errorText(e);
          saving = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.product;
    return Scaffold(
      appBar: AppBar(title: Text(item == null ? 'New product' : 'Edit product')),
      body: ref
          .watch(categoriesProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Retry(e, () => ref.invalidate(categoriesProvider)),
            data: (categories) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading('Product details', Icons.inventory_2_outlined),
                    field('name', 'Product name', item?.name, maxLength: 120),
                    field('sku', 'SKU', item?.sku, maxLength: 40),
                    field(
                      'barcode',
                      'Barcode (optional)',
                      item?.barcode,
                      optional: true,
                      maxLength: 80,
                    ),
                    TextFormField(
                      initialValue: [...?item?.aliases, ?widget.addAlias].join('\n'),
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Alternative names',
                        alignLabelWithHint: true,
                        helperText: 'One local name per line',
                      ),
                      onSaved: (v) => fields['aliases'] = (v ?? '')
                          .split('\n')
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toList(),
                    ),
                    const SizedBox(height: 14),
                    field('brand', 'Brand (optional)', item?.brand, optional: true, maxLength: 80),
                    DropdownButtonFormField<String>(
                      initialValue: category ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('Uncategorised')),
                        for (final c in categories)
                          DropdownMenuItem(value: c.id, child: Text(c.label(categories))),
                      ],
                      onChanged: (value) => category = value == '' ? null : value,
                    ),
                    const SizedBox(height: 14),
                    field(
                      'description',
                      'Description (optional)',
                      item?.description,
                      optional: true,
                      maxLength: 500,
                    ),
                    heading('Photos  ·  ${images.length}/5', Icons.photo_library_outlined),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final image in images)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(
                                  base64Decode(image['thumb']),
                                  width: 92,
                                  height: 92,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                right: 0,
                                top: 0,
                                child: IconButton.filledTonal(
                                  tooltip: 'Remove photo',
                                  onPressed: () => setState(() => images.remove(image)),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (images.length < 5)
                      Wrap(
                        spacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: picking ? null : () => pick(ImageSource.camera),
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: const Text('Camera'),
                          ),
                          OutlinedButton.icon(
                            onPressed: picking ? null : () => pick(ImageSource.gallery),
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('Gallery'),
                          ),
                        ],
                      ),
                    const Divider(height: 32),
                    heading('Stock & packaging', Icons.all_inbox_outlined),
                    if (item == null) ...[
                      field('baseUnit', 'Stock unit (e.g. Kg or packet)', null, maxLength: 24),
                      field('openingStock', 'Opening stock${base.isEmpty ? '' : ' in $base'}', '0', number: true),
                    ] else ...[
                      Text('Current stock   ${item.stock} × ${item.baseUnit}'),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: active,
                        title: const Text('Active product'),
                        onChanged: (value) => setState(() => active = value),
                      ),
                    ],
                    field(
                      'minStock',
                      'Low stock threshold${base.isEmpty ? '' : ' in $base'}',
                      (item?.minimum ?? 0).toString(),
                      number: true,
                    ),
                    for (final pack in packs)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text("1 ${pack['unit']} = ${packSize(pack['factor'])} $base"),
                        subtitle: Text("${fullPacks(item?.stock ?? stockQuantity(opening) ?? 0, pack['factor'])} full packs in stock"),
                        onTap: () => configure(false, pack),
                        trailing: IconButton(
                          tooltip: 'Remove pack',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            if (rates.any((r) => r['unit'] == pack['unit'])) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Remove rates for this pack first.')),
                              );
                              return;
                            }
                            setState(() => packs.remove(pack));
                          },
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => configure(false),
                      icon: const Icon(Icons.add),
                      label: const Text('Add packaging unit'),
                    ),
                    const Divider(height: 32),
                    heading('Prices per ${base.isEmpty ? 'base unit' : base}', Icons.sell_outlined),
                    field(
                      'purchasePaise',
                      'Purchase price',
                      item?.purchase == null ? null : rupees(item!.purchase!),
                      price: true,
                    ),
                    field(
                      'sellingPaise',
                      'Selling price',
                      item == null ? null : rupees(item.selling),
                      price: true,
                    ),
                    field(
                      'wholesalePaise',
                      'Wholesale price',
                      item == null ? null : rupees(item.wholesale),
                      price: true,
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('GST details (optional)'),
                      maintainState: true,
                      children: [
                        const Text(
                          'Use only the HSN and GST rate confirmed by your tax professional.',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: item?.hsn,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'HSN code'),
                          validator: (s) =>
                              s!.trim().isEmpty ||
                                  RegExp(r'^\d{4}(?:\d{2}){0,2}$').hasMatch(s.trim())
                              ? null
                              : 'Enter 4, 6 or 8 digits',
                          onSaved: (s) => fields['hsn'] = s!.trim().isEmpty ? null : s.trim(),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: item?.gstBps == null ? '' : rupees(item!.gstBps!),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Configured GST %'),
                          validator: (s) => s!.trim().isEmpty || (paise(s) ?? 10001) <= 10000
                              ? null
                              : 'Use a percentage up to 100',
                          onSaved: (s) => fields['gstBps'] = paise(s ?? ''),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Prices include tax'),
                          value: inclusive,
                          onChanged: (v) => setState(() => inclusive = v),
                        ),
                      ],
                    ),
                    for (final r in rates)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () => configure(true, r),
                        title: Text(
                          "${r['minimum']}+ ${r['unit']}  ·  ₹${rupees(r['pricePaise'])} each",
                        ),
                        subtitle: Text(r['retailer'] == '' ? 'All retailers' : r['retailer']),
                        trailing: IconButton(
                          tooltip: 'Remove rate',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => rates.remove(r)),
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => configure(true),
                      icon: const Icon(Icons.add),
                      label: const Text('Add wholesale rate'),
                    ),
                    const SizedBox(height: 14),
                    if (error != null) Notice(error!),
                    FilledButton(
                      onPressed: saving || picking ? null : save,
                      child: Text(saving ? 'Saving…' : 'Save product'),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }
}

class _OptionDialog extends StatefulWidget {
  const _OptionDialog({required this.price, required this.units, this.old});
  final bool price;
  final List<String> units;
  final Json? old;
  @override
  State<_OptionDialog> createState() => _OptionDialogState();
}

class _OptionDialogState extends State<_OptionDialog> {
  final form = GlobalKey<FormState>();
  late String unit = widget.old?['unit'] ?? (widget.price ? widget.units.first : '');
  final row = <String, dynamic>{};
  late final size = TextEditingController(
    text: widget.old == null ? '' : packSize(widget.old!['factor']),
  );
  late String name = unit;
  void suggestSize(String value) {
    final previous = weightInKg(widget.units.first, name);
    final next = weightInKg(widget.units.first, value);
    if (size.text.isEmpty || (previous != null && stockQuantity(size.text) == previous)) {
      size.text = next == null ? '' : packSize(next);
    }
    name = value;
  }

  @override
  void dispose() {
    if (!widget.price) size.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final price = widget.price;
    final base = widget.units.first;
    final kg = weightInKg(base, '1kg') == 1;
    return AlertDialog(
      scrollable: true,
      title: Text(price ? 'Wholesale rate' : 'Packaging unit'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (price)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: unit,
                decoration: const InputDecoration(labelText: 'Unit'),
                items: [for (final u in widget.units) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: (v) => unit = v!,
              )
            else
              TextFormField(
                initialValue: unit,
                decoration: InputDecoration(labelText: 'Unit name', hintText: kg ? '250gm, 500gm, 5kg…' : 'Box, carton…'),
                onChanged: suggestSize,
                validator: (v) =>
                    v!.trim().isEmpty || v.trim().length > 24 ? 'Use 1 to 24 characters' : null,
                onSaved: (v) => unit = v!.trim(),
              ),
            const SizedBox(height: 14),
            if (price)
              TextFormField(
                initialValue: widget.old?['minimum']?.toString() ?? '1',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Minimum quantity'),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 1 || n > 2147483647
                      ? 'Enter a valid whole quantity'
                      : null;
                },
                onSaved: (v) => row['minimum'] = int.parse(v!),
              )
            else
              TextFormField(
                key: const ValueKey('packFactor'),
                controller: size,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Base units in this pack',
                  suffixText: base,
                  helperText: kg ? '250gm = 0.250 $base' : 'Count in $base',
                  errorMaxLines: 2,
                ),
                validator: (v) {
                  final n = stockQuantity(v ?? '');
                  if (n == null || n <= 0) return 'Use a positive size with up to 3 decimals';
                  final expected = weightInKg(base, name);
                  if (expected != null && n != expected) {
                    return 'For ${name.trim()}, enter ${packSize(expected)} $base';
                  }
                  return null;
                },
                onSaved: (v) => row['factor'] = stockQuantity(v!),
              ),
            if (price) ...[
              const SizedBox(height: 14),
              TextFormField(
                initialValue: widget.old == null ? '' : rupees(widget.old!['pricePaise']),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Price per selected unit',
                  prefixText: '₹ ',
                  hintText: 'e.g. 99.50',
                ),
                validator: (v) => paise(v ?? '') == null ? 'Enter an amount' : null,
                onSaved: (v) => row['pricePaise'] = paise(v!),
              ),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: widget.old?['retailer'] ?? '',
                decoration: const InputDecoration(
                  labelText: 'Retailer code',
                  helperText: 'Leave blank for everyone',
                ),
                onSaved: (v) => row['retailer'] = v!.trim(),
              ),
            ] else ...[
              const SizedBox(height: 14),
              TextFormField(
                initialValue: '',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Wholesale price for 1 pack (optional)',
                  prefixText: '₹ ',
                  hintText: 'e.g. 99.50',
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  return t.isEmpty || paise(t) != null ? null : 'Enter a valid price';
                },
                onSaved: (v) {
                  final t = (v ?? '').trim();
                  if (t.isNotEmpty) row['pricePaise'] = paise(t);
                },
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              form.currentState!.save();
              row['unit'] = unit;
              Navigator.pop(context, row);
            }
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
