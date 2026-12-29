import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';
import 'catalog.dart';
import 'domain.dart';
import 'product_detail.dart';
import 'invoices.dart';
import 'billing_camera.dart';
import 'billing_voice.dart';
import 'shared.dart';

class CartLine {
  CartLine(this.product, this.unit, this.quantity, this.overridePaise);
  final Product product;
  final String unit;
  int quantity;
  final int? overridePaise;
  Json get json => {
    'unit': unit,
    'quantity': quantity,
    if (overridePaise != null) 'overridePaise': overridePaise,
  };
}

List<Json> groupedLines(List<CartLine> lines) {
  final groups = <String, Json>{};
  for (final line in lines) {
    final p = line.product;
    final group = groups.putIfAbsent(
      p.id,
      () => {'productId': p.id, 'version': p.version, 'lines': <Json>[]},
    );
    (group['lines'] as List).add(line.json);
  }
  return groups.values.toList();
}

class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key});
  @override
  ConsumerState<BillingScreen> createState() => _BillingState();
}

class _BillingState extends ConsumerState<BillingScreen> {
  final cart = <CartLine>[];
  String mode = 'WHOLESALE', tax = 'NORMAL', discount = '', gstin = '', address = '';
  Json? customer, pending;
  bool busy = true, blocked = false;
  String? error;

  @override
  void initState() {
    super.initState();
    loadPending();
  }

  Future<void> loadPending() async {
    try {
      pending = await ref.read(apiProvider).pendingSale();
      blocked = false;
    } catch (_) {
      blocked = true;
      error = 'Could not check pending bills. Reopen billing to retry.';
    }
    if (mounted) setState(() => busy = false);
  }

  String? addLineToCart(CartLine line) {
    final p = line.product;
    if (cart.any((l) => l.product.id == p.id && l.product.version != p.version)) {
      return 'This product changed. Remove its older lines first.';
    }
    final same = cart
        .where((l) => l.product.id == p.id && l.unit == line.unit)
        .firstOrNull;
    if (same != null && same.overridePaise != line.overridePaise) {
      return 'Edit the existing ${line.unit} line to change its price.';
    }
    setState(() {
      error = null;
      if (same == null) {
        cart.add(line);
      } else {
        same.quantity += line.quantity;
      }
    });
    return null;
  }

  Future<void> openCamera() async {
    await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => BillingCameraScreen(
          allowOverride: ref.read(apiProvider).user!.canEdit,
          onAdd: addLineToCart,
        ),
      ),
    );
  }

  Future<void> openVoice() async {
    await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => BillingVoiceScreen(onAdd: addLineToCart),
      ),
    );
  }

  Future<void> add() async {
    final item = await Navigator.push<Product>(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Add to bill')),
          body: CatalogScreen(select: (p) => Navigator.pop(ctx, p)),
        ),
      ),
    );
    if (item != null && mounted) await edit(item);
  }

  Future<void> edit(Product p, [CartLine? old]) async {
    if (cart.any((l) => l.product.id == p.id && l.product.version != p.version)) {
      setState(() => error = 'This product changed. Remove its older lines first.');
      return;
    }
    final line = await showDialog<CartLine>(
      context: context,
      builder: (_) =>
          _LineDialog(product: p, old: old, allowOverride: ref.read(apiProvider).user!.canEdit),
    );
    if (line == null || !mounted) return;
    final same = cart
        .where((l) => l != old && l.product.id == p.id && l.unit == line.unit)
        .firstOrNull;
    if (same != null && same.overridePaise != line.overridePaise) {
      setState(() => error = 'Edit the existing ${line.unit} line to change its price.');
      return;
    }
    setState(() {
      error = null;
      if (old != null) cart.remove(old);
      if (same == null) {
        cart.add(line);
      } else {
        same.quantity += line.quantity;
      }
    });
  }

  Future<void> review() async {
    if (cart.isEmpty || busy) return;
    final amount = discount.trim().isEmpty ? 0 : paise(discount);
    if (amount == null) {
      setState(() => error = 'Check discount amount.');
      return;
    }
    final draft = <String, dynamic>{
      'items': groupedLines(cart),
      'mode': mode,
      'discountPaise': amount,
      'tax': tax,
      if (customer != null) 'customerId': customer!['id'],
      if (tax != 'NORMAL') ...{
        'sellerGstin': gstin.toUpperCase().trim(),
        'sellerAddress': address.trim(),
      },
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final summary = await ref.read(apiProvider).preview(draft);
      if (!mounted) return;
      final payment = await Navigator.push<Json>(
        context,
        MaterialPageRoute(builder: (_) => ReviewScreen(summary)),
      );
      if (payment != null && mounted) {
        await post({
          ...draft,
          ...payment,
          'id': const Uuid().v4(),
          'expectedPaise': summary['totalPaise'],
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> post(Json payload) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final invoice = await ref.read(apiProvider).postSale(payload);
      if (!mounted) return;
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      setState(() {
        pending = null;
        cart.clear();
        busy = false;
      });
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => InvoiceScreen(invoice)));
    } catch (e) {
      if (!mounted) return;
      error = errorText(e);
      await loadPending();
    }
  }

  Future<void> leave() async {
    if (busy) return;
    if (cart.isNotEmpty && pending == null) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard this cart?'),
          content: const Text('No stock has been deducted.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Keep editing')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSell = ref.watch(apiProvider).user?.role != 'VIEWER';
    final ready = !busy && pending == null && !blocked && canSell;
    return PopScope(
      canPop: !busy && (cart.isEmpty || pending != null),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Billing'),
          leading: BackButton(onPressed: leave),
          actions: [
            if (cart.isEmpty)
              IconButton(
                tooltip: 'Previous invoices',
                icon: const Icon(Icons.receipt_long_outlined),
                onPressed: () => openInvoices(context),
              ),
          ],
        ),
        bottomNavigationBar: ready && cart.isNotEmpty
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: FilledButton.icon(
                    onPressed: review,
                    icon: const Icon(Icons.receipt_long),
                    label: Text('Review bill  ·  ${cart.length} lines'),
                  ),
                ),
              )
            : null,
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null) Notice(error!),
            if (pending != null) ...[
              Text('Waiting for confirmation', style: theme.textTheme.titleLarge),
              Text(
                "A ₹${rupees(pending!['expectedPaise'])} bill may already be saved. Retry with the same transaction ID to check it.",
              ),
              FilledButton(
                onPressed: busy ? null : () => post(pending!),
                child: const Text('Retry saved request'),
              ),
            ] else if (!blocked && canSell) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.storefront_outlined)),
                title: Text(customer?['name'] ?? 'Walk-in customer'),
                subtitle: Text(
                  customer == null ? 'Tap to select a retailer' : 'Code  ·  ${customer!['code']}',
                ),
                trailing: customer == null
                    ? const Icon(Icons.chevron_right)
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => customer = null),
                      ),
                onTap: !ready
                    ? null
                    : () async {
                        final picked = await Navigator.push<Json>(
                          context,
                          MaterialPageRoute(builder: (_) => const CustomersScreen(pick: true)),
                        );
                        if (picked != null && mounted) setState(() => customer = picked);
                      },
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'WHOLESALE', label: Text('Wholesale')),
                  ButtonSegment(value: 'SELLING', label: Text('Selling')),
                ],
                selected: {mode},
                onSelectionChanged: ready ? (v) => setState(() => mode = v.first) : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: ready ? add : null,
                      icon: const Icon(Icons.add),
                      label: const Text('Add product'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Camera visual product search',
                    onPressed: ready ? openCamera : null,
                    icon: const Icon(Icons.camera_alt_outlined),
                    style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Voice billing (EN/HI/GU)',
                    onPressed: ready ? openVoice : null,
                    icon: const Icon(Icons.mic_outlined),
                    style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
                  ),
                ],
              ),
              if (cart.isEmpty) ...[
                const SizedBox(height: 36),
                Icon(Icons.shopping_bag_outlined, size: 52, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(
                  'Start a new bill',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const Text(
                  'Find products by name, alias, category, SKU or barcode.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
              ],
              for (final line in cart)
                Card(
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: ProductIcon(line.product, size: 42),
                          title: Text(line.product.name),
                          subtitle: Text(
                            "${line.unit}  ·  ${line.overridePaise != null ? '₹${rupees(line.overridePaise!)}' : 'Auto price'}",
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: ready ? () => edit(line.product, line) : null,
                        ),
                        Row(
                          children: [
                            IconButton(
                              onPressed: ready && line.quantity > 1
                                  ? () => setState(() => line.quantity--)
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            Text('${line.quantity}', style: theme.textTheme.titleMedium),
                            IconButton(
                              onPressed: ready ? () => setState(() => line.quantity++) : null,
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Remove',
                              onPressed: ready ? () => setState(() => cart.remove(line)) : null,
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (cart.isNotEmpty) ...[
                const SizedBox(height: 18),
                TextFormField(
                  initialValue: discount,
                  enabled: ready,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Bill discount',
                    prefixText: '₹ ',
                    hintText: '0.00',
                  ),
                  onChanged: (v) => discount = v,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: tax,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Invoice type'),
                  items: const [
                    DropdownMenuItem(value: 'NORMAL', child: Text('Normal invoice')),
                    DropdownMenuItem(value: 'LOCAL', child: Text('GST · CGST & SGST')),
                    DropdownMenuItem(value: 'INTERSTATE', child: Text('GST · IGST')),
                  ],
                  onChanged: ready ? (v) => setState(() => tax = v!) : null,
                ),
                if (tax != 'NORMAL') ...[
                  const Notice('Test mode. Use only verified rates and seller details.'),
                  TextFormField(
                    initialValue: gstin,
                    onChanged: (v) => gstin = v,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'Your shop GSTIN'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: address,
                    onChanged: (v) => address = v,
                    decoration: const InputDecoration(labelText: 'Your shop address'),
                  ),
                ],
                const SizedBox(height: 12),
                const Text('Prices and available stock are checked on review.'),
              ],
            ],
            if (cart.isEmpty) ...[
              const Divider(height: 28),
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Previous invoices'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openInvoices(context),
              ),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: const Text('Outstanding payments'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openInvoices(context, outstanding: true),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LineDialog extends StatefulWidget {
  const _LineDialog({required this.product, required this.allowOverride, this.old});
  final Product product;
  final bool allowOverride;
  final CartLine? old;
  @override
  State<_LineDialog> createState() => _LineDialogState();
}

class _LineDialogState extends State<_LineDialog> {
  late String unit = widget.old?.unit ?? widget.product.baseUnit;
  late String qty = (widget.old?.quantity ?? 1).toString();
  late String price = widget.old?.overridePaise == null ? '' : rupees(widget.old!.overridePaise!);
  bool byTotal = false; // false = rate per unit, true = total price for full qty (e.g. 100 pan = ₹110)
  String? error;

  int? _unitOverride(int n) {
    final p = paise(price);
    if (p == null) return null;
    if (!byTotal) return p;
    return (p / n).round();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final parsedQty = int.tryParse(qty);
    final previewTotal = (parsedQty != null && parsedQty > 0 && price.isNotEmpty)
        ? _unitOverride(parsedQty)
        : null;
    return AlertDialog(
      scrollable: true,
      title: Text(p.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Stock  ·  ${p.stock} ${p.baseUnit}'),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: unit,
            decoration: const InputDecoration(labelText: 'Unit'),
            items: [
              for (final u in p.units)
                DropdownMenuItem(
                  value: u['unit'] as String,
                  child: Text("${u['unit']}  × ${u['factor']}"),
                ),
            ],
            onChanged: (v) => setState(() {
              unit = v!;
              price = '';
            }),
          ),
          const SizedBox(height: 14),
          TextFormField(
            initialValue: qty,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantity'),
            onChanged: (v) => setState(() => qty = v),
          ),
          if (widget.allowOverride) ...[
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Per unit')),
                ButtonSegment(value: true, label: Text('Total price')),
              ],
              selected: {byTotal},
              onSelectionChanged: (v) => setState(() => byTotal = v.first),
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: ValueKey('$unit-$byTotal'),
              initialValue: price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: byTotal ? 'Total price for qty (₹)' : 'Custom rate per unit (₹)',
                prefixText: '₹ ',
                hintText: byTotal ? 'e.g. 110 for 100 pan' : 'Auto',
              ),
              onChanged: (v) => setState(() => price = v),
            ),
            if (previewTotal != null && parsedQty != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Rate: ₹${rupees(previewTotal)} / $unit  ·  Total: ₹${rupees(previewTotal * parsedQty)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
          if (error != null) Notice(error!),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(qty);
            if (n == null ||
                n < 1 ||
                n > 2147483647 ||
                (price.isNotEmpty && paise(price) == null)) {
              setState(() => error = 'Check quantity and price.');
              return;
            }
            if (byTotal && price.isNotEmpty) {
              final totalP = paise(price)!;
              final unitP = (totalP / n).round();
              if (unitP * n != totalP) {
                setState(() => error = '₹${rupees(totalP)} ÷ $n is not an exact paise rate.');
                return;
              }
              Navigator.pop(context, CartLine(p, unit, n, unitP));
            } else {
              Navigator.pop(context, CartLine(p, unit, n, paise(price)));
            }
          },
          child: Text(widget.old == null ? 'Add' : 'Update'),
        ),
      ],
    );
  }
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen(this.summary, {super.key});
  final Json summary;
  @override
  State<ReviewScreen> createState() => _ReviewState();
}

class _ReviewState extends State<ReviewScreen> {
  String choice = 'CASH'; // CASH, UPI, BANK, CREDIT, CUSTOM
  String receivedMethod = 'CASH'; // used when choice == 'CUSTOM'
  String received = '';
  Json? selectedCustomer;

  @override
  Widget build(BuildContext context) {
    final data = widget.summary;
    final total = data['totalPaise'] as int;
    final customer = selectedCustomer ?? data['customer'] as Json?;
    final hasCustomer = customer != null;
    final isCustom = choice == 'CUSTOM';
    final isCredit = choice == 'CREDIT';
    final paid = isCredit
        ? 0
        : isCustom
        ? paise(received)
        : total;
    final actualMethod = isCustom ? receivedMethod : choice;
    final valid =
        paid != null &&
        paid <= total &&
        (paid > 0 || isCredit) &&
        ((!isCustom && !isCredit) || hasCustomer || paid == total);
    return Scaffold(
      appBar: AppBar(title: const Text('Review bill')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          InvoiceBody({...data, if (customer != null) 'customer': customer}),
          const Divider(height: 32),
          Card(
            elevation: 0,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(customer?['name'] ?? 'Walk-in customer'),
              subtitle: Text(
                customer != null
                    ? [customer['code'], ?customer['phone']].join(' · ')
                    : (isCustom || isCredit)
                    ? 'Required for Udhaar / partial payment'
                    : 'Optional — tap to add customer name on bill',
              ),
              trailing: customer != null && !isCustom && !isCredit && selectedCustomer != null
                  ? IconButton(
                      tooltip: 'Clear customer',
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => selectedCustomer = null),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: () async {
                final picked = await Navigator.push<Json>(
                  context,
                  MaterialPageRoute(builder: (_) => const CustomersScreen(pick: true)),
                );
                if (picked != null && mounted) setState(() => selectedCustomer = picked);
              },
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: choice,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Payment method'),
            items: const [
              DropdownMenuItem(value: 'CASH', child: Text('Cash (Full)')),
              DropdownMenuItem(value: 'UPI', child: Text('UPI (Full)')),
              DropdownMenuItem(value: 'BANK', child: Text('Bank transfer (Full)')),
              DropdownMenuItem(value: 'CUSTOM', child: Text('Custom / Partial (Udhaar)')),
              DropdownMenuItem(value: 'CREDIT', child: Text('Credit (Full Udhaar)')),
            ],
            onChanged: (m) => setState(() => choice = m!),
          ),
          if (isCustom) ...[
            const SizedBox(height: 12),
            TextFormField(
              initialValue: received,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount received now (₹)',
                prefixText: '₹ ',
                hintText: 'e.g. 10000 on 20000 bill',
              ),
              onChanged: (v) => setState(() => received = v),
            ),
            const SizedBox(height: 12),
            PaymentField(
              receivedMethod,
              changed: (v) => setState(() => receivedMethod = v),
            ),
          ],
          const SizedBox(height: 14),
          if (paid != null && paid <= total && (paid > 0 || isCredit))
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: total - paid > 0 ? Colors.red.shade50 : Colors.green.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: total - paid > 0 ? Colors.red.shade300 : Colors.green.shade300,
                ),
              ),
              child: Text(
                'Paid now: ₹${rupees(paid)}  ·  Remaining Udhaar: ₹${rupees(total - paid)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: total - paid > 0 ? Colors.red.shade900 : Colors.green.shade900,
                ),
              ),
            )
          else
            const Notice('Enter a valid amount received (0 to total).'),
          if ((isCustom || isCredit) && !hasCustomer && (paid ?? 0) < total)
            const Notice('Select a customer above to save remaining Udhaar.'),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: valid
                ? () => Navigator.pop(context, {
                      'method': actualMethod,
                      'paidPaise': paid,
                      if (selectedCustomer != null) 'customerId': selectedCustomer!['id'],
                    })
                : null,
            child: Text('Save invoice  ·  ₹${rupees(total)}'),
          ),
          const SizedBox(height: 12),
          const Text('Saving the invoice deducts stock and records the payment & Udhaar.'),
        ],
      ),
    );
  }
}
