import 'brand.dart';
import 'l10n.dart';
import 'bill_language.dart';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';
import 'catalog.dart';
import 'domain.dart';
import 'invoices.dart';
import 'product_detail.dart';
import 'shared.dart';

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key, this.pick = false});
  final bool pick;
  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersState();
}

class _SuppliersState extends ConsumerState<SuppliersScreen> {
  late Future<List<Json>> data = ref.read(apiProvider).suppliers();
  String q = '';
  void reload() => setState(() {
    data = ref.read(apiProvider).suppliers();
  });

  Future<void> create() async {
    final supplier = await showDialog<Json>(
      context: context,
      builder: (_) => const _SupplierDialog(),
    );
    if (!mounted || supplier == null) return;
    if (widget.pick) {
      Navigator.pop(context, supplier);
    } else {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(apiProvider).user?.canEdit ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pick ? 'Choose supplier' : 'Suppliers'),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: create,
              icon: const Icon(Icons.add),
              label: const Text('Supplier'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Name, code or phone',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Json>>(
              future: data,
              builder: (ctx, state) {
                if (state.hasError) return Retry(state.error!, reload);
                if (!state.hasData) return const Center(child: CircularProgressIndicator());
                final filtered = state.data!
                    .where(
                      (s) => [s['name'], s['code'], s['phone']].join(' ').toLowerCase().contains(q),
                    )
                    .toList();
                if (filtered.isEmpty) return const Center(child: Text('No suppliers found'));
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final s = filtered[i];
                    return RecordTile(
                      icon: Icons.local_shipping_rounded,
                      title: Text(s['name']),
                      subtitle: Text([s['code'], ?s['phone']].join(' · ')),
                      trailing: Text("Payable ${moneyTotal(s['outstandingPaise'])}"),
                      onTap: () async {
                        if (widget.pick) {
                          Navigator.pop(context, s);
                          return;
                        }
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => SupplierDetailScreen(s)),
                        );
                        if (mounted) reload();
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SupplierDialog extends ConsumerStatefulWidget {
  const _SupplierDialog({this.existing});
  final Json? existing;
  @override
  ConsumerState<_SupplierDialog> createState() => _SupplierDialogState();
}

class _SupplierDialogState extends ConsumerState<_SupplierDialog> {
  late final values = <String, dynamic>{
    if (widget.existing != null) ...{
      'name': widget.existing!['name'],
      'contactName': widget.existing!['contactName'],
      'phone': widget.existing!['phone'],
      'address': widget.existing!['address'],
      'gstin': widget.existing!['gstin'],
    },
  };
  String opening = '0';
  String? error;
  bool saving = false;

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final body = <String, dynamic>{
        ...values,
        if (values['gstin'] != null) 'gstin': values['gstin'].toString().toUpperCase(),
      };
      if (widget.existing == null) {
        final op = paise(opening);
        if (op == null) {
          setState(() {
            saving = false;
            error = 'Check opening balance.';
          });
          return;
        }
        if (op > 0) body['openingBalancePaise'] = op;
      } else {
        body['version'] = widget.existing!['version'];
      }
      final res = widget.existing == null
          ? await api.addSupplier(body)
          : await api.editSupplier(widget.existing!['id'], body);
      if (mounted) Navigator.pop(context, res);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    return AlertDialog(
      scrollable: true,
      title: Text(isNew ? 'New supplier' : 'Edit supplier'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in {
            'name': 'Supplier name',
            if (isNew) 'code': 'Supplier code',
            'contactName': 'Contact person (optional)',
            'phone': 'Phone (optional)',
            'address': 'Address (optional)',
            'gstin': 'GSTIN (optional)',
          }.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(
                initialValue: values[e.key]?.toString(),
                decoration: InputDecoration(labelText: e.value),
                onChanged: (v) {
                  if (v.trim().isEmpty) {
                    values.remove(e.key);
                  } else {
                    values[e.key] = v.trim();
                  }
                },
              ),
            ),
          if (isNew)
            TextFormField(
              initialValue: opening,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Opening payable (₹)', prefixText: '₹ '),
              onChanged: (v) => opening = v,
            ),
          if (error != null) Notice(error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: saving ? null : save, child: const Text('Save')),
      ],
    );
  }
}

class SupplierDetailScreen extends ConsumerStatefulWidget {
  const SupplierDetailScreen(this.supplier, {super.key});
  final Json supplier;
  @override
  ConsumerState<SupplierDetailScreen> createState() => _SupplierDetailState();
}

class _SupplierDetailState extends ConsumerState<SupplierDetailScreen> {
  late Json supplier = widget.supplier;
  late Future<Json> ledger = ref.read(apiProvider).supplierLedger(supplier['id']);
  void reload() => setState(() {
    ledger = ref.read(apiProvider).supplierLedger(supplier['id']);
  });

  Future<void> pay() async {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String method = 'CASH';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Pay supplier'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
              ),
              const SizedBox(height: 12),
              PaymentField(method, changed: (v) => setLocal(() => method = v)),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pay')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final amt = paise(amountCtrl.text);
    if (amt == null || amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invalid amount.')));
      return;
    }
    try {
      await ref.read(apiProvider).paySupplier(supplier['id'], {
        'id': const Uuid().v4(),
        'amountPaise': amt,
        'method': method,
        if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
      });
      if (mounted) reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(apiProvider).user?.canEdit ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(supplier['name']),
        actions: [
          if (canEdit)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final updated = await showDialog<Json>(
                  context: context,
                  builder: (_) => _SupplierDialog(existing: supplier),
                );
                if (updated != null && mounted) {
                  setState(() => supplier = updated);
                  reload();
                }
              },
            ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: reload),
        ],
      ),
      body: FutureBuilder<Json>(
        future: ledger,
        builder: (ctx, state) {
          if (state.hasError) return Retry(state.error!, reload);
          if (!state.hasData) return const Center(child: CircularProgressIndicator());
          final data = state.data!;
          final entries = rows(data['entries']);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  title: const Text('Payable balance'),
                  subtitle: Text([supplier['code'], ?supplier['phone']].join(' · ')),
                  trailing: Text(
                    moneyTotal(data['balancePaise']),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (canEdit)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: pay,
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Record payment'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PurchasesScreen(supplierId: supplier['id']),
                            ),
                          );
                          if (mounted) reload();
                        },
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Purchases'),
                      ),
                    ),
                  ],
                ),
              const Divider(height: 28),
              Text('Ledger', style: Theme.of(context).textTheme.titleMedium),
              if (entries.isEmpty) const ListTile(title: Text('No ledger entries yet')),
              for (final e in entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e['note'] ?? e['entryType']),
                  subtitle: Text(localDate(e['createdAt'])),
                  trailing: Text(
                    e['creditPaise'] > 0
                        ? "+₹${rupees(e['creditPaise'])}"
                        : "-₹${rupees(e['debitPaise'])}",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: e['creditPaise'] > 0
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class PurchasesScreen extends ConsumerStatefulWidget {
  const PurchasesScreen({super.key, this.supplierId});
  final String? supplierId;
  @override
  ConsumerState<PurchasesScreen> createState() => _PurchasesState();
}

class _PurchasesState extends ConsumerState<PurchasesScreen> {
  late Future<List<Json>> data = ref.read(apiProvider).purchases(supplierId: widget.supplierId);
  void reload() => setState(() {
    data = ref.read(apiProvider).purchases(supplierId: widget.supplierId);
  });

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(apiProvider).user?.canEdit ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchases'),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () async {
                final created = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const NewPurchaseScreen()),
                );
                if (created == true && mounted) reload();
              },
              icon: const Icon(Icons.add),
              label: const Text('Purchase'),
            )
          : null,
      body: FutureBuilder<List<Json>>(
        future: data,
        builder: (ctx, state) {
          if (state.hasError) return Retry(state.error!, reload);
          if (!state.hasData) return const Center(child: CircularProgressIndicator());
          if (state.data!.isEmpty) return const Center(child: Text('No purchases yet'));
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: state.data!.length,
            itemBuilder: (_, i) {
              final p = state.data![i];
              return RecordTile(
                icon: Icons.shopping_bag_outlined,
                title: Text("Purchase #${p['number']}  ·  ${p['supplier']['name']}"),
                subtitle: Text(
                  "${p['supplierInvoice'] ?? 'No ref'}  ·  ${localDate(p['createdAt'])}",
                ),
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      "₹${rupees(p['totalPaise'])}",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(p['duePaise'] == 0 ? 'Paid' : "Due ₹${rupees(p['duePaise'])}"),
                  ],
                ),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => PurchaseDetailScreen(p)),
                  );
                  if (mounted) reload();
                },
              );
            },
          );
        },
      ),
    );
  }
}

class NewPurchaseScreen extends ConsumerStatefulWidget {
  const NewPurchaseScreen({super.key});
  @override
  ConsumerState<NewPurchaseScreen> createState() => _NewPurchaseState();
}

class _NewPurchaseState extends ConsumerState<NewPurchaseScreen> {
  Json? supplier;
  final lines = <Json>[];
  String supplierInvoice = '', discount = '', paid = '', method = 'CASH', tax = 'NORMAL';
  bool busy = false;
  String? error;

  Future<void> pickSupplier() async {
    final s = await Navigator.push<Json>(
      context,
      MaterialPageRoute(builder: (_) => const SuppliersScreen(pick: true)),
    );
    if (s != null && mounted) setState(() => supplier = s);
  }

  Future<void> addLine() async {
    final p = await Navigator.push<Product>(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Select product')),
          body: CatalogScreen(select: (item) => Navigator.pop(ctx, item)),
        ),
      ),
    );
    if (p == null || !mounted) return;
    final units = p.units.map((u) => u['unit'] as String).toList();
    String unit = units.first;
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController(text: rupees(p.purchase ?? 0));
    final gstCtrl = TextEditingController(text: p.gstBps != null ? '${p.gstBps! ~/ 100}' : '0');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(localizedProductName(p.name, p.aliases, ref.read(langProvider))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: unit,
                decoration: const InputDecoration(labelText: 'Unit'),
                items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: (v) => setLocal(() => unit = v!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quantity'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: priceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Unit purchase price',
                  prefixText: '₹ ',
                ),
              ),
              if (tax != 'NORMAL') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: gstCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'GST %'),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final q = int.tryParse(qtyCtrl.text.trim());
    final pr = paise(priceCtrl.text);
    final gstPct = int.tryParse(gstCtrl.text.trim()) ?? 0;
    if (q == null || q <= 0 || pr == null) {
      setState(() => error = 'Check quantity and price.');
      return;
    }
    setState(() {
      error = null;
      lines.add({
        'productId': p.id,
        'name': p.name,
        'aliases': p.aliases,
        'unit': unit,
        'quantity': q,
        'unitPricePaise': pr,
        'gstBps': gstPct * 100,
      });
    });
  }

  Future<void> submit() async {
    if (supplier == null || lines.isEmpty) {
      setState(() => error = 'Select a supplier and at least one product.');
      return;
    }
    final disc = discount.trim().isEmpty ? 0 : paise(discount);
    final paidAmt = method == 'CREDIT' ? 0 : (paid.trim().isEmpty ? 0 : paise(paid));
    if (disc == null || paidAmt == null) {
      setState(() => error = 'Check discount or paid amount.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(apiProvider).addPurchase({
        'id': const Uuid().v4(),
        'supplierId': supplier!['id'],
        if (supplierInvoice.trim().isNotEmpty) 'supplierInvoice': supplierInvoice.trim(),
        'lines': [
          for (final l in lines)
            {
              'productId': l['productId'],
              'unit': l['unit'],
              'quantity': l['quantity'],
              'unitPricePaise': l['unitPricePaise'],
              'gstBps': l['gstBps'],
            },
        ],
        'discountPaise': disc,
        'tax': tax,
        'method': method,
        'paidPaise': paidAmt,
      });
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      if (mounted) Navigator.pop(context, true);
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
    final b = BillLanguage(ref.watch(langProvider));
    return Scaffold(
      appBar: AppBar(title: const Text('New purchase')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            leading: const TileIcon(Icons.local_shipping_outlined),
            title: Text(supplier?['name'] ?? 'Select supplier'),
            trailing: const Icon(Icons.chevron_right),
            onTap: pickSupplier,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(labelText: 'Supplier invoice no. (optional)'),
            onChanged: (v) => supplierInvoice = v,
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'NORMAL', label: Text('Normal')),
              ButtonSegment(value: 'LOCAL', label: Text('Local GST')),
              ButtonSegment(value: 'INTERSTATE', label: Text('IGST')),
            ],
            selected: {tax},
            onSelectionChanged: (v) => setState(() => tax = v.first),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: addLine,
            icon: const Icon(Icons.add),
            label: const Text('Add product'),
          ),
          for (final l in lines)
            ListTile(
              title: Text(b.product(l)),
              subtitle: Text(
                "${l['quantity']} ${b.unit(l['unit'])} × ₹${rupees(l['unitPricePaise'])}",
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => lines.remove(l)),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Discount (optional)', prefixText: '₹ '),
            onChanged: (v) => discount = v,
          ),
          const SizedBox(height: 12),
          PaymentField(method, credit: true, changed: (v) => setState(() => method = v)),
          if (method != 'CREDIT') ...[
            const SizedBox(height: 12),
            TextField(
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount paid', prefixText: '₹ '),
              onChanged: (v) => paid = v,
            ),
          ],
          if (error != null) Notice(error!),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : submit,
            child: busy ? const CircularProgressIndicator() : const Text('Save purchase'),
          ),
        ],
      ),
    );
  }
}

class PurchaseDetailScreen extends ConsumerStatefulWidget {
  const PurchaseDetailScreen(this.purchase, {super.key});
  final Json purchase;
  @override
  ConsumerState<PurchaseDetailScreen> createState() => _PurchaseDetailState();
}

class _PurchaseDetailState extends ConsumerState<PurchaseDetailScreen> {
  late Json purchase = widget.purchase;

  Future<void> returnItems() async {
    final details = purchase['details'] as Json;
    final pLines = rows(details['lines']);
    if (pLines.isEmpty) return;
    final first = pLines.first;
    final qtyCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController(text: 'Damaged / excess');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Return ${BillLanguage(ref.read(langProvider)).product(first)}"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: "Quantity (${first['unit']})"),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Return')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final q = int.tryParse(qtyCtrl.text.trim());
    if (q == null || q <= 0 || reasonCtrl.text.trim().isEmpty) return;
    try {
      await ref.read(apiProvider).returnPurchase(purchase['id'], {
        'id': const Uuid().v4(),
        'reason': reasonCtrl.text.trim(),
        'lines': [
          {'productId': first['productId'], 'unit': first['unit'], 'quantity': q},
        ],
      });
      final fresh = await ref.read(apiProvider).purchase(purchase['id']);
      ref.invalidate(productsProvider);
      if (mounted) setState(() => purchase = fresh);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = purchase['details'] as Json;
    final b = BillLanguage(ref.watch(langProvider));
    final canEdit = ref.watch(apiProvider).user?.canEdit ?? false;
    return Scaffold(
      appBar: AppBar(title: Text("Purchase #${purchase['number']}")),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(purchase['supplier']['name'], style: Theme.of(context).textTheme.titleLarge),
          Text(localDate(purchase['createdAt'])),
          const Divider(height: 24),
          for (final l in rows(details['lines']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(b.product(l)),
              subtitle: Text(
                "${l['quantity']} ${b.unit(l['unit'])} × ₹${rupees(l['unitPricePaise'])}",
              ),
              trailing: Text("₹${rupees(l['amountPaise'])}"),
            ),
          const Divider(height: 24),
          Text(
            "Total  ₹${rupees(purchase['totalPaise'])}",
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text("Due  ₹${rupees(purchase['duePaise'])}"),
          const SizedBox(height: 16),
          if (canEdit)
            OutlinedButton.icon(
              onPressed: returnItems,
              icon: const Icon(Icons.assignment_return_outlined),
              label: const Text('Return to supplier'),
            ),
        ],
      ),
    );
  }
}

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});
  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesState();
}

class _ExpensesState extends ConsumerState<ExpensesScreen> {
  String? category;
  late Future<List<Json>> data = ref.read(apiProvider).expenses(category: category);
  void reload() => setState(() {
    data = ref.read(apiProvider).expenses(category: category);
  });

  Future<void> add() async {
    String cat = 'TRANSPORT';
    String method = 'CASH';
    String? upload;
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          scrollable: true,
          title: const Text('New expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: cat,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'TRANSPORT', child: Text('Transport')),
                  DropdownMenuItem(value: 'DELIVERY', child: Text('Delivery')),
                  DropdownMenuItem(value: 'STAFF', child: Text('Staff')),
                  DropdownMenuItem(value: 'ELECTRICITY', child: Text('Electricity')),
                  DropdownMenuItem(value: 'MAINTENANCE', child: Text('Maintenance')),
                  DropdownMenuItem(value: 'OTHER', child: Text('Other')),
                ],
                onChanged: (v) => setLocal(() => cat = v!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
              ),
              const SizedBox(height: 12),
              PaymentField(method, changed: (v) => setLocal(() => method = v)),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final file = await ImagePicker().pickImage(
                    source: ImageSource.gallery,
                    maxWidth: 1000,
                    maxHeight: 1000,
                    imageQuality: 78,
                  );
                  if (file != null) {
                    upload = base64Encode(await file.readAsBytes());
                    setLocal(() {});
                  }
                },
                icon: const Icon(Icons.attach_file),
                label: Text(upload == null ? 'Attach receipt' : 'Receipt attached'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final amt = paise(amountCtrl.text);
    if (amt == null || amt <= 0 || descCtrl.text.trim().isEmpty) return;
    try {
      await ref.read(apiProvider).addExpense({
        'category': cat,
        'amountPaise': amt,
        'expenseDate': DateTime.now().toIso8601String(),
        'method': method,
        'description': descCtrl.text.trim(),
        if (upload != null) 'receiptUpload': upload,
      });
      if (mounted) reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canRecord = ref.watch(apiProvider).user?.role != 'VIEWER';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expenses'),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      floatingActionButton: canRecord
          ? FloatingActionButton.extended(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: const Text('Expense'),
            )
          : null,
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                for (final e in {
                  null: 'All',
                  'TRANSPORT': 'Transport',
                  'DELIVERY': 'Delivery',
                  'STAFF': 'Staff',
                  'ELECTRICITY': 'Electricity',
                  'MAINTENANCE': 'Maintenance',
                  'OTHER': 'Other',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: category == e.key,
                      onSelected: (_) {
                        category = e.key;
                        reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Json>>(
              future: data,
              builder: (ctx, state) {
                if (state.hasError) return Retry(state.error!, reload);
                if (!state.hasData) return const Center(child: CircularProgressIndicator());
                if (state.data!.isEmpty) return const Center(child: Text('No expenses yet'));
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: state.data!.length,
                  itemBuilder: (_, i) {
                    final ex = state.data![i];
                    return RecordTile(
                      icon: Icons.payments_outlined,
                      title: Text("${ex['category']}  ·  ₹${rupees(ex['amountPaise'])}"),
                      subtitle: Text(
                        "${ex['description']}\n${ex['method']} · ${localDate(ex['expenseDate'])}",
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
