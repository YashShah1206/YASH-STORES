import 'brand.dart';
import 'bill_language.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';
import 'catalog.dart';
import 'domain.dart';
import 'l10n.dart';
import 'product_detail.dart';
import 'invoices.dart';
import 'billing_camera.dart';
import 'billing_voice.dart';
import 'shared.dart';
import 'upi_qr.dart';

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
    final same = cart.where((l) => l.product.id == p.id && l.unit == line.unit).firstOrNull;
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
      MaterialPageRoute(builder: (_) => BillingVoiceScreen(onAdd: addLineToCart)),
    );
  }

  Future<void> add() async {
    final allowOverride = ref.read(apiProvider).user!.canEdit;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (ctx) => _MultiAddScreen(
          initialCount: cart.length,
          allowOverride: allowOverride,
          onAdd: (line) => addLineToCart(line),
          cartCount: () => cart.length,
        ),
      ),
    );
    if (mounted) setState(() {});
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
        MaterialPageRoute(
          builder: (_) {
            final aliases = {for (final line in cart) line.product.id: line.product.aliases};
            return ReviewScreen({
              ...summary,
              'lines': [
                for (final line in rows(summary['lines']))
                  {
                    ...line,
                    if (aliases[line['productId']]?.isNotEmpty == true)
                      'aliases': aliases[line['productId']],
                  },
              ],
            });
          },
        ),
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
    final lang = ref.watch(langProvider);
    final canSell = ref.watch(apiProvider).user?.role != 'VIEWER';
    final ready = !busy && pending == null && !blocked && canSell;
    return PopScope(
      canPop: !busy && (cart.isEmpty || pending != null),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr(lang, 'nav_billing')),
          leading: BackButton(onPressed: leave),
          actions: [
            if (cart.isEmpty)
              IconButton(
                tooltip: tr(lang, 'invoices'),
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
                    label: Text(
                      "${tr(lang, 'review_bill')}  ·  ${cart.length} ${tr(lang, 'lines')}",
                    ),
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
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  leading: const TileIcon(Icons.storefront_rounded),
                  title: Text(customer?['name'] ?? tr(lang, 'walk_in')),
                  subtitle: Text(
                    customer == null ? tr(lang, 'walk_in_hint') : 'Code  ·  ${customer!['code']}',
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
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'WHOLESALE', label: Text(tr(lang, 'wholesale'))),
                  ButtonSegment(value: 'SELLING', label: Text(tr(lang, 'selling'))),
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
                      label: Text(tr(lang, 'add_product')),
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
                const SizedBox(height: 20),
                StorePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(Icons.shopping_bag_outlined, size: 28, color: brass),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        tr(lang, 'start_new_bill'),
                        style: theme.textTheme.titleLarge!.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr(lang, 'start_bill_hint'),
                        style: const TextStyle(
                          color: Colors.white,
                          height: 1.4,
                          shadows: [Shadow(color: ink, blurRadius: 5)],
                        ),
                      ),
                    ],
                  ),
                ),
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
                          title: Text(
                            localizedProductName(line.product.name, line.product.aliases, lang),
                          ),
                          subtitle: Text(
                            "${BillLanguage(lang).unit(line.unit)}  ·  ${line.overridePaise != null ? '₹${rupees(line.overridePaise!)}' : tr(lang, 'auto_price')}",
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
                              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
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
              const SizedBox(height: 18),
              TileGroup([
                ListTile(
                  leading: const TileIcon(Icons.receipt_long_outlined),
                  title: const Text('Previous invoices'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openInvoices(context),
                ),
                ListTile(
                  leading: const TileIcon(Icons.account_balance_wallet_outlined),
                  title: const Text('Outstanding payments'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openInvoices(context, outstanding: true),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

class _MultiAddScreen extends ConsumerStatefulWidget {
  const _MultiAddScreen({
    required this.initialCount,
    required this.allowOverride,
    required this.onAdd,
    required this.cartCount,
  });
  final int initialCount;
  final bool allowOverride;
  final String? Function(CartLine line) onAdd;
  final int Function() cartCount;
  @override
  ConsumerState<_MultiAddScreen> createState() => _MultiAddState();
}

class _MultiAddState extends ConsumerState<_MultiAddScreen> {
  late int count = widget.initialCount;

  Future<void> pick(Product p) async {
    final line = await showDialog<CartLine>(
      context: context,
      builder: (_) => _LineDialog(product: p, allowOverride: widget.allowOverride),
    );
    if (line == null || !mounted) return;
    final err = widget.onAdd(line);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    setState(() => count = widget.cartCount());
    final lang = ref.read(langProvider);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1400),
          content: Text(
            'Added ${localizedProductName(p.name, p.aliases, lang)} · ${line.quantity} ${BillLanguage(lang).unit(line.unit)} ($count in bill)',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(count > 0 ? 'Add products ($count in bill)' : 'Add products'),
        actions: [
          if (count > 0)
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
        ],
      ),
      bottomNavigationBar: count > 0
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text('Done  ·  $count item${count == 1 ? '' : 's'} in bill'),
                ),
              ),
            )
          : null,
      body: CatalogScreen(select: pick),
    );
  }
}

class _LineDialog extends ConsumerStatefulWidget {
  const _LineDialog({required this.product, required this.allowOverride, this.old});
  final Product product;
  final bool allowOverride;
  final CartLine? old;
  @override
  ConsumerState<_LineDialog> createState() => _LineDialogState();
}

class _LineDialogState extends ConsumerState<_LineDialog> {
  late String unit = widget.old?.unit ?? widget.product.baseUnit;
  late String qty = (widget.old?.quantity ?? 1).toString();
  late String price = widget.old?.overridePaise == null ? '' : rupees(widget.old!.overridePaise!);
  bool byTotal =
      false; // false = rate per unit, true = total price for full qty (e.g. 100 pan = ₹110)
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
    final lang = ref.watch(langProvider);
    final b = BillLanguage(lang);
    final parsedQty = int.tryParse(qty);
    final previewTotal = (parsedQty != null && parsedQty > 0 && price.isNotEmpty)
        ? _unitOverride(parsedQty)
        : null;
    return AlertDialog(
      scrollable: true,
      title: Text(localizedProductName(p.name, p.aliases, lang)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("${b.t('nav_stock')}  ·  ${p.stock} ${b.unit(p.baseUnit)}"),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: unit,
            decoration: InputDecoration(labelText: b.t('unit')),
            items: [
              for (final u in p.units)
                DropdownMenuItem(
                  value: u['unit'] as String,
                  child: Text("${b.unit(u['unit'])}  × ${u['factor']}"),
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
            decoration: InputDecoration(labelText: b.t('quantity')),
            onChanged: (v) => setState(() => qty = v),
          ),
          if (widget.allowOverride) ...[
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(b.t('per_unit'))),
                ButtonSegment(value: true, label: Text(b.t('total_price'))),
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
                labelText: byTotal ? b.t('total_price') : b.t('per_unit'),
                prefixText: '₹ ',
                hintText: byTotal ? null : b.t('auto_price'),
              ),
              onChanged: (v) => setState(() => price = v),
            ),
            if (previewTotal != null && parsedQty != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  "${b.t('col_rate')} ₹${rupees(previewTotal)} / ${b.unit(unit)}  ·  ${b.t('total_price')} ₹${rupees(previewTotal * parsedQty)}",
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
          if (error != null) Notice(error!),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(b.t('cancel'))),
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
          child: Text(b.t(widget.old == null ? 'add' : 'update')),
        ),
      ],
    );
  }
}

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen(this.summary, {super.key});
  final Json summary;
  @override
  ConsumerState<ReviewScreen> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<ReviewScreen> {
  String choice = 'CASH'; // CASH, UPI, BANK, CREDIT, CUSTOM
  String receivedMethod = 'CASH'; // used when choice == 'CUSTOM'
  String received = '';
  Json? selectedCustomer;

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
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
      appBar: AppBar(title: Text(tr(lang, 'review_bill'))),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          InvoiceBody({...data, if (customer != null) 'customer': customer}, lang: lang),
          SectionLabel(tr(lang, 'payment_method')),
          Card(
            elevation: 0,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: const TileIcon(Icons.person_outline),
              title: Text(customer?['name'] ?? tr(lang, 'walk_in')),
              subtitle: Text(
                customer != null
                    ? [customer['code'], ?customer['phone']].join(' · ')
                    : (isCustom || isCredit)
                    ? tr(lang, 'required_udhaar_hint')
                    : tr(lang, 'optional_customer_hint'),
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
            decoration: InputDecoration(labelText: tr(lang, 'payment_method')),
            items: [
              DropdownMenuItem(value: 'CASH', child: Text(tr(lang, 'pay_cash_full'))),
              DropdownMenuItem(value: 'UPI', child: Text(tr(lang, 'pay_upi_full'))),
              DropdownMenuItem(value: 'BANK', child: Text(tr(lang, 'pay_bank_full'))),
              DropdownMenuItem(value: 'CUSTOM', child: Text(tr(lang, 'pay_custom'))),
              DropdownMenuItem(value: 'CREDIT', child: Text(tr(lang, 'pay_credit'))),
            ],
            onChanged: (m) => setState(() => choice = m!),
          ),
          if (isCustom) ...[
            const SizedBox(height: 12),
            TextFormField(
              initialValue: received,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: tr(lang, 'amount_received_now'),
                prefixText: '₹ ',
                hintText: 'e.g. 10000',
              ),
              onChanged: (v) => setState(() => received = v),
            ),
            const SizedBox(height: 12),
            PaymentField(receivedMethod, changed: (v) => setState(() => receivedMethod = v)),
          ],
          if (actualMethod == 'UPI' && paid != null && paid > 0 && paid <= total) ...[
            const SizedBox(height: 12),
            UpiQrCard(amountPaise: paid, note: 'Kamlesh Stores Bill'),
          ],
          const SizedBox(height: 14),
          if (paid != null && paid <= total && (paid > 0 || isCredit))
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: total - paid > 0 ? const Color(0xffFFF1DB) : const Color(0xffDDF7EE),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: total - paid > 0 ? const Color(0xffEDCE94) : seaGlass),
              ),
              child: Text(
                "${tr(lang, 'paid_now')}: ₹${rupees(paid)}  ·  ${tr(lang, 'remaining_udhaar')}: ₹${rupees(total - paid)}",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: total - paid > 0 ? const Color(0xff79460C) : jade,
                ),
              ),
            )
          else
            const Notice('Enter a valid amount received (0 to total).'),
          if ((isCustom || isCredit) && !hasCustomer && (paid ?? 0) < total)
            Notice(tr(lang, 'required_udhaar_hint')),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: valid
                ? () => Navigator.pop(context, {
                    'method': actualMethod,
                    'paidPaise': paid,
                    if (selectedCustomer != null) 'customerId': selectedCustomer!['id'],
                  })
                : null,
            child: Text("${tr(lang, 'save_invoice')}  ·  ₹${rupees(total)}"),
          ),
          const SizedBox(height: 12),
          const Text('Saving the invoice deducts stock and records the payment & Udhaar.'),
        ],
      ),
    );
  }
}
