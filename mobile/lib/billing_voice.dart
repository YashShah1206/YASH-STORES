import 'brand.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'billing.dart';
import 'domain.dart';
import 'shared.dart';

class _DraftVoiceItem {
  _DraftVoiceItem({
    required this.query,
    required this.candidates,
    required this.quantity,
    required this.selectedId,
    required this.unit,
  });

  final String query;
  final List<Json> candidates;
  int quantity;
  String selectedId;
  String unit;

  Json get selected =>
      candidates.firstWhere((c) => c['id'] == selectedId, orElse: () => candidates.first);
}

class BillingVoiceScreen extends ConsumerStatefulWidget {
  const BillingVoiceScreen({super.key, required this.onAdd});
  final String? Function(CartLine line) onAdd;

  @override
  ConsumerState<BillingVoiceScreen> createState() => _BillingVoiceScreenState();
}

class _BillingVoiceScreenState extends ConsumerState<BillingVoiceScreen> {
  final textCtrl = TextEditingController();
  String language = 'auto';
  bool busy = false;
  String? error;
  List<_DraftVoiceItem> items = [];

  @override
  void dispose() {
    textCtrl.dispose();
    super.dispose();
  }

  Future<void> parse() async {
    final text = textCtrl.text.trim();
    if (text.length < 2) {
      setState(() => error = 'Speak or type a product command first.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      items = [];
    });
    try {
      final res = await ref.read(apiProvider).voiceParse(text);
      final parsed = rows(res['items']);
      final next = <_DraftVoiceItem>[];
      for (final row in parsed) {
        final candidates = rows(row['matches']);
        if (candidates.isEmpty) continue;
        final first = candidates.first;
        next.add(
          _DraftVoiceItem(
            query: row['query'].toString(),
            candidates: candidates,
            quantity: (row['quantity'] as num?)?.toInt() ?? 1,
            selectedId: first['id'].toString(),
            unit: first['matchedUnit'].toString(),
          ),
        );
      }
      if (mounted) {
        setState(() {
          items = next;
          if (parsed.isNotEmpty && next.isEmpty) {
            error =
                'No matching products found for that command. Try editing the text or searching manually.';
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirmAll() async {
    if (items.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    int added = 0;
    try {
      for (final item in items) {
        final product = await ref.read(apiProvider).product(item.selectedId);
        final err = widget.onAdd(CartLine(product, item.unit, item.quantity, null));
        if (err != null) {
          if (mounted) {
            setState(() {
              busy = false;
              error = err;
            });
          }
          return;
        }
        added += 1;
      }
      if (mounted) Navigator.pop(context, added);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice billing'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
      ),
      bottomNavigationBar: items.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: FilledButton.icon(
                  onPressed: busy ? null : confirmAll,
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text('Confirm & Add (${items.length})'),
                ),
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final e in {
                  'auto': 'Auto / Mixed',
                  'en-IN': 'English',
                  'hi-IN': 'हिन्दी',
                  'gu-IN': 'ગુજરાતી',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: language == e.key,
                      onSelected: (_) => setState(() => language = e.key),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const StorePanel(
            shop: false,
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.graphic_eq_rounded, size: 32, color: brass),
                SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Tap the keyboard mic and say the quantity, pack size and product name.',
                    style: TextStyle(color: Colors.white, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: textCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Voice command',
              hintText: 'e.g. Add 5 boxes of Masala and 2 bags of Rice',
              prefixIcon: Icon(Icons.mic_outlined),
            ),
          ),
          const SizedBox(height: 8),
          Text('Check the words, then tap Parse & Match.', style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy ? null : parse,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Parse & Match'),
                ),
              ),
              if (textCtrl.text.isNotEmpty) ...[
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Clear',
                  onPressed: () => setState(() {
                    textCtrl.clear();
                    items = [];
                    error = null;
                  }),
                  icon: const Icon(Icons.clear),
                ),
              ],
            ],
          ),
          if (busy)
            const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (error != null) Notice(error!),
          if (items.isNotEmpty) ...[
            const Divider(height: 28),
            Text('Confirm items before adding', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final item in items)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: item.selectedId,
                              isExpanded: true,
                              decoration: InputDecoration(labelText: 'Match for "${item.query}"'),
                              items: [
                                for (final c in item.candidates)
                                  DropdownMenuItem(
                                    value: c['id'].toString(),
                                    child: Text(
                                      c['name'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                final found = item.candidates.firstWhere((c) => c['id'] == v);
                                setState(() {
                                  item.selectedId = v!;
                                  item.unit = found['matchedUnit'].toString();
                                });
                              },
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(() => items.remove(item)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: item.unit,
                              decoration: const InputDecoration(labelText: 'Unit'),
                              items: [
                                DropdownMenuItem(
                                  value: item.selected['baseUnit'].toString(),
                                  child: Text(item.selected['baseUnit'].toString()),
                                ),
                                for (final pk in rows(item.selected['packs']))
                                  DropdownMenuItem(
                                    value: pk['unit'].toString(),
                                    child: Text("${pk['unit']} (${pk['factor']})"),
                                  ),
                              ],
                              onChanged: (v) => setState(() => item.unit = v!),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            onPressed: item.quantity > 1
                                ? () => setState(() => item.quantity -= 1)
                                : null,
                            icon: const Icon(Icons.remove),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text('${item.quantity}', style: theme.textTheme.titleMedium),
                          ),
                          IconButton.outlined(
                            onPressed: () => setState(() => item.quantity += 1),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Stock: ${item.selected['stock']} ${item.selected['baseUnit']}  ·  Wholesale ₹${rupees(item.selected['wholesalePaise'])}/${item.selected['baseUnit']}",
                        style: theme.textTheme.bodySmall,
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
