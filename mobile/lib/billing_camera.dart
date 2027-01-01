import 'brand.dart';
import 'l10n.dart';
import 'bill_language.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'billing.dart';
import 'domain.dart';
import 'product_detail.dart';
import 'shared.dart';

class BillingCameraScreen extends ConsumerStatefulWidget {
  const BillingCameraScreen({super.key, required this.onAdd, required this.allowOverride});

  final String? Function(CartLine line) onAdd;
  final bool allowOverride;

  @override
  ConsumerState<BillingCameraScreen> createState() => _BillingCameraScreenState();
}

class _BillingCameraScreenState extends ConsumerState<BillingCameraScreen> {
  Uint8List? capturedBytes;
  bool busy = false;
  bool searched = false;
  String? error;
  String? lastAdded;
  int addedCount = 0;
  List<Json> visualMatches = [];
  Product? selected;

  // Direct add-to-bill selection state
  String selectedUnit = '';
  int qty = 1;
  final overrideCtrl = TextEditingController();

  @override
  void dispose() {
    overrideCtrl.dispose();
    super.dispose();
  }

  void selectProduct(Product p) {
    setState(() {
      selected = p;
      selectedUnit = p.baseUnit;
      qty = 1;
      overrideCtrl.clear();
      error = null;
    });
  }

  Future<void> captureAndMatch(ImageSource source) async {
    setState(() {
      busy = true;
      error = null;
      selected = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 75,
        requestFullMetadata: false,
      );
      if (file == null) {
        if (mounted) setState(() => busy = false);
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 1048576) {
        if (mounted) {
          setState(() {
            busy = false;
            error = 'Image exceeds 1 MB. Please capture again.';
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          capturedBytes = bytes;
          searched = false;
        });
      }
      final res = await ref.read(apiProvider).matchImage(base64Encode(bytes));
      final matches = rows(res['matches']);
      if (mounted) {
        setState(() {
          searched = true;
          visualMatches = matches;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickMatch(Json match) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final product = await ref.read(apiProvider).product(match['productId'] as String);
      if (mounted) selectProduct(product);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void confirmAdd() {
    final p = selected;
    if (p == null || qty < 1) return;
    final overrideText = overrideCtrl.text.trim();
    final overrideVal = widget.allowOverride && overrideText.isNotEmpty
        ? paise(overrideText)
        : null;
    if (widget.allowOverride && overrideText.isNotEmpty && overrideVal == null) {
      setState(() => error = 'Check the override price.');
      return;
    }
    final err = widget.onAdd(CartLine(p, selectedUnit, qty, overrideVal));
    if (err != null) {
      setState(() => error = err);
      return;
    }
    setState(() {
      addedCount += 1;
      final lang = ref.read(langProvider);
      lastAdded =
          'Added $qty × ${BillLanguage(lang).unit(selectedUnit)} of ${localizedProductName(p.name, p.aliases, lang)} to bill';
      selected = null;
      error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    final b = BillLanguage(lang);
    final theme = Theme.of(context);
    final p = selected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Camera product search'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, addedCount),
            child: Text(addedCount > 0 ? 'Done ($addedCount)' : 'Cancel'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (lastAdded == null)
            const StorePanel(
              shop: false,
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.center_focus_strong_rounded, size: 32, color: brass),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Keep one pack in the frame. Check the match before adding it.',
                      style: TextStyle(color: Colors.white, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          if (lastAdded != null)
            Card(
              color: theme.colorScheme.primaryContainer,
              child: ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(lastAdded!),
                subtitle: const Text('Capture another product or tap Done to return to the cart.'),
              ),
            ),
          if (busy)
            const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy ? null : () => captureAndMatch(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: Text(capturedBytes == null ? 'Capture product' : 'Retake photo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : () => captureAndMatch(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Gallery'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Compares the product photo against saved reference images using color, brightness-invariant structure and packaging edges. Always confirm before adding.',
            style: theme.textTheme.bodySmall,
          ),
          if (capturedBytes != null) ...[
            const SizedBox(height: 12),
            Text('Captured photo', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(capturedBytes!, height: 150, fit: BoxFit.contain),
            ),
          ],
          if (error != null) Notice(error!),
          if (searched && visualMatches.isEmpty && !busy && p == null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Icon(Icons.search_off, size: 40, color: theme.colorScheme.outline),
                    const SizedBox(height: 8),
                    Text('Product not identified', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    const Text(
                      'No reliable match found. Try better lighting, capture another angle, or search manually.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context, addedCount),
                      child: const Text('Return to manual search'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (visualMatches.isNotEmpty && p == null) ...[
            const SizedBox(height: 16),
            Text('Possible matches (${visualMatches.length})', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            for (final m in visualMatches)
              Card(
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      base64Decode(m['thumb']),
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                    ),
                  ),
                  title: Text(b.product(m)),
                  subtitle: Text(
                    [
                      if (m['brand'] != null) localizedProductName(m['brand'], null, lang),
                      if ((m['categoryLabel'] ?? '').toString().isNotEmpty) m['categoryLabel'],
                      "Stock: ${m['stock']} ${m['baseUnit']}",
                      "₹${rupees(m['sellingPaise'])}",
                    ].join(' · '),
                  ),
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "${(m['confidence'] * 100).round()}%",
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const Text('match', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                  onTap: busy ? null : () => pickMatch(m),
                ),
              ),
          ],
          if (p != null) ...[
            const Divider(height: 28),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ProductIcon(p, size: 56),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                localizedProductName(p.name, p.aliases, lang),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                [
                                  if (p.brand != null) localizedProductName(p.brand!, null, lang),
                                  "Stock: ${p.stock} ${b.unit(p.baseUnit)}",
                                ].join(' · '),
                              ),
                              Text(
                                "Selling ₹${rupees(p.selling)}  ·  Wholesale ₹${rupees(p.wholesale)}",
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: selectedUnit,
                      decoration: const InputDecoration(labelText: 'Packaging unit'),
                      items: [
                        for (final u in p.units)
                          DropdownMenuItem(
                            value: u['unit'] as String,
                            child: Text(
                              "${b.unit(u['unit'])} (${u['factor']} ${b.unit(p.baseUnit)})",
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => selectedUnit = v!),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text('Quantity'),
                        const Spacer(),
                        IconButton.outlined(
                          onPressed: qty > 1 ? () => setState(() => qty -= 1) : null,
                          icon: const Icon(Icons.remove),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text('$qty', style: theme.textTheme.titleLarge),
                        ),
                        IconButton.outlined(
                          onPressed: () => setState(() => qty += 1),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                    if (widget.allowOverride) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: overrideCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Override price (optional)',
                          prefixText: '₹ ',
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: confirmAdd,
                      icon: const Icon(Icons.add_shopping_cart),
                      label: const Text('Add to Bill'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
