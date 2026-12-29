import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';
import 'catalog.dart';
import 'domain.dart';
import 'product_detail.dart';
import 'shared.dart';

String moneyTotal(String raw) {
  final value = raw.padLeft(3, '0');
  return '₹${value.substring(0, value.length - 2)}.${value.substring(value.length - 2)}';
}

class PaymentField extends StatelessWidget {
  const PaymentField(this.method, {required this.changed, this.credit = false, super.key});
  final String method;
  final bool credit;
  final ValueChanged<String> changed;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: method,
    decoration: const InputDecoration(labelText: 'Payment method'),
    items: [
      const DropdownMenuItem(value: 'CASH', child: Text('Cash')),
      const DropdownMenuItem(value: 'UPI', child: Text('UPI')),
      const DropdownMenuItem(value: 'BANK', child: Text('Bank transfer')),
      if (credit) const DropdownMenuItem(value: 'CREDIT', child: Text('Credit')),
    ],
    onChanged: (v) => changed(v!),
  );
}

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key, this.pick = false});
  final bool pick;
  @override
  ConsumerState<CustomersScreen> createState() => _CustomersState();
}

class _CustomersState extends ConsumerState<CustomersScreen> {
  late Future<List<Json>> data = ref.read(apiProvider).customers();
  String q = '';
  void reload() => setState(() => data = ref.read(apiProvider).customers());
  Future<void> create() async {
    final customer = await showDialog<Json>(context: context, builder: (_) => const _NewCustomer());
    if (!mounted || customer == null) return;
    if (widget.pick) {
      Navigator.pop(context, customer);
    } else {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pick ? 'Choose customer' : 'Customers'),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      floatingActionButton: ref.watch(apiProvider).user?.role == 'VIEWER'
          ? null
          : FloatingActionButton.extended(
              onPressed: create,
              icon: const Icon(Icons.add),
              label: const Text('Customer'),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Shop, code or phone',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Json>>(
              future: data,
              builder: (context, state) {
                if (state.hasError) return Retry(state.error!, reload);
                if (!state.hasData) return const Center(child: CircularProgressIndicator());
                final filtered = state.data!
                    .where(
                      (c) => [c['name'], c['code'], c['phone']].join(' ').toLowerCase().contains(q),
                    )
                    .toList();
                if (filtered.isEmpty) return const Center(child: Text('No customers found'));
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 100),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final c = filtered[i];
                    return ListTile(
                      title: Text(c['name']),
                      subtitle: Text([c['code'], ?c['phone']].join(' · ')),
                      trailing: Text("Due ${moneyTotal(c['outstandingPaise'])}"),
                      onTap: () async {
                        if (widget.pick) {
                          Navigator.pop(context, c);
                          return;
                        }
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => CustomerDetailScreen(c)),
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

class _NewCustomer extends ConsumerStatefulWidget {
  const _NewCustomer();
  @override
  ConsumerState<_NewCustomer> createState() => _NewCustomerState();
}

class _NewCustomerState extends ConsumerState<_NewCustomer> {
  final values = <String, dynamic>{};
  String creditLimit = '0';
  String opening = '0';
  String? error;
  bool saving = false;
  Future<void> save() async {
    final limit = paise(creditLimit);
    final open = paise(opening);
    if (limit == null || open == null) {
      setState(() => error = 'Check credit limit or opening balance.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final customer = await ref.read(apiProvider).addCustomer({
        ...values,
        if (values['gstin'] != null) 'gstin': values['gstin'].toString().toUpperCase(),
        if (limit > 0) 'creditLimitPaise': limit,
        if (open > 0) 'openingBalancePaise': open,
      });
      if (mounted) Navigator.pop(context, customer);
    } catch (e) {
      if (mounted)
        setState(() {
          saving = false;
          error = errorText(e);
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('New customer'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final e in {
          'name': 'Shop name',
          'code': 'Retailer code',
          'ownerName': 'Owner name (optional)',
          'phone': 'Phone (optional)',
          'address': 'Address (optional)',
          'gstin': 'GSTIN (optional)',
        }.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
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
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextFormField(
            initialValue: creditLimit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Credit limit (0 = no limit)', prefixText: '₹ '),
            onChanged: (v) => creditLimit = v,
          ),
        ),
        TextFormField(
          initialValue: opening,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Opening balance', prefixText: '₹ '),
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

class CustomerDetailScreen extends ConsumerStatefulWidget {
  const CustomerDetailScreen(this.customer, {super.key});
  final Json customer;
  @override
  ConsumerState<CustomerDetailScreen> createState() => _CustomerDetailState();
}

class _CustomerDetailState extends ConsumerState<CustomerDetailScreen> {
  late Json customer = widget.customer;
  late Future<Json> ledger = ref.read(apiProvider).customerLedger(customer['id']);
  void reload() => setState(() => ledger = ref.read(apiProvider).customerLedger(customer['id']));

  Future<void> collectPayment() async {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String method = 'CASH';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Collect customer payment'),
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
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Record')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final amt = paise(amountCtrl.text);
    if (amt == null || amt <= 0) return;
    try {
      await ref.read(apiProvider).collectCustomerPayment(customer['id'], {
        'id': const Uuid().v4(),
        'amountPaise': amt,
        'method': method,
        if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
      });
      ref.invalidate(summaryProvider);
      if (mounted) reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canRecord = ref.watch(apiProvider).user?.role != 'VIEWER';
    return Scaffold(
      appBar: AppBar(
        title: Text(customer['name']),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: reload)],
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
                  title: const Text('Outstanding balance'),
                  subtitle: Text([customer['code'], ?customer['ownerName'], ?customer['phone']].join(' · ')),
                  trailing: Text(moneyTotal(data['balancePaise']), style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (canRecord)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: collectPayment,
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Collect payment'),
                      ),
                    ),
                  if (canRecord) const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await openInvoices(context, customer: customer);
                        if (mounted) reload();
                      },
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('Invoices'),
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
                    e['debitPaise'] > 0 ? "+₹${rupees(e['debitPaise'])}" : "-₹${rupees(e['creditPaise'])}",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: e['debitPaise'] > 0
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

Future<void> openInvoices(
  BuildContext context, {
  Json? customer,
  bool outstanding = false,
  bool today = false,
}) async {
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => _InvoiceList(customer: customer, outstanding: outstanding, today: today),
    ),
  );
}

class _InvoiceList extends ConsumerStatefulWidget {
  const _InvoiceList({this.customer, required this.outstanding, required this.today});
  final bool today;
  final Json? customer;
  final bool outstanding;
  @override
  ConsumerState<_InvoiceList> createState() => _InvoiceListState();
}

class _InvoiceListState extends ConsumerState<_InvoiceList> {
  String q = '';
  late Future<List<Json>> data = load();
  Future<List<Json>> load() => ref
      .read(apiProvider)
      .invoices(
        customerId: widget.customer?['id'],
        outstanding: widget.outstanding,
        today: widget.today,
        q: q,
      );
  void reload() => setState(() => data = load());
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.customer?['name'] ??
            (widget.outstanding
                ? 'Outstanding'
                : widget.today
                ? "Today's invoices"
                : 'Invoices'),
      ),
      actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            onChanged: (v) {
              q = v;
              reload();
            },
            decoration: const InputDecoration(
              hintText: 'Invoice # or customer',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Json>>(
            future: data,
      builder: (ctx, snapshot) {
        if (snapshot.hasError) return Retry(snapshot.error!, reload);
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        if (snapshot.data!.isEmpty)
          return Center(
            child: Text(widget.outstanding ? 'No outstanding invoices' : 'No invoices yet'),
          );
        return ListView(
          children: [
            if (snapshot.data!.length == 100) const ListTile(title: Text('Latest 100 invoices')),
            for (final invoice in snapshot.data!)
              ListTile(
                title: Text(
                  "#${invoice['number']}  ·  ${invoice['details']['customer']?['name'] ?? 'Walk-in'}${invoice['status'] == 'CANCELLED' ? '  (CANCELLED)' : ''}",
                ),
                subtitle: Text(
                  "${localDate(invoice['createdAt'])}\n${invoice['details']['cashier']}",
                ),
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      "₹${rupees(invoice['totalPaise'])}",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      invoice['status'] == 'CANCELLED'
                          ? 'Cancelled'
                          : invoice['duePaise'] == 0
                          ? 'Paid'
                          : "Due ₹${rupees(invoice['duePaise'])}",
                    ),
                  ],
                ),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => InvoiceScreen(invoice)),
                  );
                  if (mounted) reload();
                },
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

String _padRight(String s, int width) =>
    s.length >= width ? s.substring(0, width) : s.padRight(width);
String _padLeft(String s, int width) =>
    s.length >= width ? s.substring(0, width) : s.padLeft(width);
String _center(String s, int width) {
  if (s.length >= width) return s;
  final left = (width - s.length) ~/ 2;
  return ' ' * left + s;
}

String invoiceText(Json invoice) {
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final itemLines = rows(d['lines']);
  final totalQty = itemLines.fold<int>(0, (s, l) => s + ((l['quantity'] as num?)?.toInt() ?? 0));
  const w = 40;
  final sep = '-' * w;
  final dbl = '=' * w;
  final paid = (invoice['totalPaise'] as int) - (invoice['duePaise'] as int);
  final status = invoice['status'] == 'CANCELLED'
      ? 'CANCELLED'
      : invoice['duePaise'] == 0
      ? 'PAID'
      : paid > 0
      ? 'PARTIALLY PAID'
      : 'UNPAID / CREDIT';
  return [
    _center('YASH STORES', w),
    _center(d['tax'] == 'NORMAL' ? 'CASH MEMO / BILL' : 'TAX INVOICE (GST)', w),
    if (d['sellerGstin'] != null) _center("GSTIN: ${d['sellerGstin']}", w),
    if (d['sellerAddress'] != null) _center(d['sellerAddress'].toString(), w),
    dbl,
    "Bill No : #${invoice['number']}".padRight(20) + localDate(invoice['createdAt']).split('   ').first,
    "Cashier : ${d['cashier']}  (${d['mode']})",
    "Customer: ${customer?['name'] ?? 'Walk-in customer'}",
    if (customer?['phone'] != null) "Phone   : ${customer!['phone']}",
    if (customer?['gstin'] != null) "GSTIN   : ${customer!['gstin']}",
    sep,
    _padRight('ITEM', 18) + _padLeft('QTY', 6) + _padLeft('RATE', 8) + _padLeft('AMT', 8),
    sep,
    for (final l in itemLines) ...[
      l['name'].toString(),
      _padRight("  ${l['unit']}", 18) +
          _padLeft("${l['quantity']}", 6) +
          _padLeft(rupees(l['pricePaise']), 8) +
          _padLeft(rupees(l['amountPaise']), 8),
      if (l['hsn'] != null)
        "  HSN ${l['hsn']} GST ${rupees(l['bps'])}% Tax Rs.${rupees(l['taxPaise'])}",
    ],
    sep,
    "Items: ${itemLines.length}".padRight(20) + _padLeft("Total Qty: $totalQty", 20),
    sep,
    _padRight('Subtotal', 24) + _padLeft("Rs.${rupees(d['subtotalPaise'])}", 16),
    if ((d['discountPaise'] as int) > 0)
      _padRight('Discount / Savings', 24) + _padLeft("-Rs.${rupees(d['discountPaise'])}", 16),
    if (d['tax'] != 'NORMAL')
      _padRight('Taxable Value', 24) + _padLeft("Rs.${rupees(d['taxablePaise'])}", 16),
    if (d['tax'] == 'LOCAL') ...[
      _padRight('CGST', 24) + _padLeft("Rs.${rupees(d['cgstPaise'])}", 16),
      _padRight('SGST', 24) + _padLeft("Rs.${rupees(d['sgstPaise'])}", 16),
    ],
    if (d['tax'] == 'INTERSTATE')
      _padRight('IGST', 24) + _padLeft("Rs.${rupees(d['igstPaise'])}", 16),
    dbl,
    _padRight('NET PAYABLE', 20) + _padLeft("Rs.${rupees(invoice['totalPaise'])}", 20),
    dbl,
    for (final r in rows(invoice['payments']))
      _padRight("Paid (${r['method']})", 24) + _padLeft("Rs.${rupees(r['amountPaise'])}", 16),
    _padRight('Total Paid', 24) + _padLeft("Rs.${rupees(paid)}", 16),
    _padRight('Balance / Udhaar', 24) + _padLeft("Rs.${rupees(invoice['duePaise'])}", 16),
    _center("STATUS: $status", w),
    if ((d['discountPaise'] as int) > 0) ...[
      sep,
      _center("*** YOU SAVED Rs.${rupees(d['discountPaise'])} ***", w),
    ],
    sep,
    _center('*** THANK YOU! VISIT AGAIN ***', w),
    _center('Have a great day!', w),
  ].join('\n');
}

List<String> totals(Json d) => [
  "Subtotal  ₹${rupees(d['subtotalPaise'])}",
  "Discount  ₹${rupees(d['discountPaise'])}",
  if (d['tax'] != 'NORMAL') "Taxable  ₹${rupees(d['taxablePaise'])}",
  if (d['tax'] == 'LOCAL') "CGST  ₹${rupees(d['cgstPaise'])}    SGST  ₹${rupees(d['sgstPaise'])}",
  if (d['tax'] == 'INTERSTATE') "IGST  ₹${rupees(d['igstPaise'])}",
];

class _DashedDivider extends StatelessWidget {
  const _DashedDivider({this.doubleLine = false});
  final bool doubleLine;
  @override
  Widget build(BuildContext context) {
    final text = doubleLine ? '=' * 52 : '-' * 52;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.clip,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          letterSpacing: 0.5,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow(this.label, this.value, {this.bold = false, this.color, this.size = 13});
  final String label;
  final String value;
  final bool bold;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: size,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: color ?? Colors.black87,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: size,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            color: color ?? Colors.black87,
          ),
        ),
      ],
    ),
  );
}

class InvoiceBody extends StatelessWidget {
  const InvoiceBody(this.data, {super.key, this.invoiceMeta});
  final Json data;
  final Json? invoiceMeta;

  @override
  Widget build(BuildContext context) {
    final itemLines = rows(data['lines']);
    final totalQty = itemLines.fold<int>(0, (s, l) => s + ((l['quantity'] as num?)?.toInt() ?? 0));
    final discount = (data['discountPaise'] as int?) ?? 0;
    final totalPaise = (data['totalPaise'] as int?) ?? 0;
    final customer = data['customer'] as Json?;
    final billNo = invoiceMeta?['number'];
    final createdAt = invoiceMeta?['createdAt'] as String?;
    final duePaise = invoiceMeta?['duePaise'] as int?;
    final paidPaise = duePaise != null ? totalPaise - duePaise : null;
    final isCancelled = invoiceMeta?['status'] == 'CANCELLED';
    final statusLabel = isCancelled
        ? 'CANCELLED'
        : duePaise == null
        ? null
        : duePaise == 0
        ? 'PAID IN FULL'
        : paidPaise! > 0
        ? 'PARTIALLY PAID'
        : 'UNPAID / CREDIT';
    const mono = TextStyle(fontFamily: 'monospace', color: Colors.black87, fontSize: 12);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Store Header (DMart / Mall style)
          const Text(
            'YASH STORES',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.0,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            data['tax'] == 'NORMAL' ? 'CASH MEMO / WHOLESALE BILL' : 'TAX INVOICE (GST)',
            textAlign: TextAlign.center,
            style: mono.copyWith(fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1.0),
          ),
          if (data['sellerGstin'] != null)
            Text('GSTIN: ${data['sellerGstin']}', textAlign: TextAlign.center, style: mono.copyWith(fontSize: 11)),
          if (data['sellerAddress'] != null)
            Text(
              data['sellerAddress'].toString(),
              textAlign: TextAlign.center,
              style: mono.copyWith(fontSize: 11, color: Colors.black54),
            ),
          const _DashedDivider(doubleLine: true),
          // Bill Meta
          if (billNo != null || createdAt != null)
            _ReceiptRow(
              billNo != null ? 'Bill No: #$billNo' : 'Preview Bill',
              createdAt != null ? localDate(createdAt).split('   ').first : '',
              size: 11.5,
            ),
          _ReceiptRow(
            "Cashier: ${data['cashier']}",
            "${data['mode']}",
            size: 11.5,
          ),
          const SizedBox(height: 2),
          Text(
            "Customer: ${customer?['name'] ?? 'Walk-in customer'}",
            style: mono.copyWith(fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          if (customer?['phone'] != null)
            Text("Phone: ${customer!['phone']}", style: mono.copyWith(fontSize: 11)),
          if (customer?['gstin'] != null)
            Text("Buyer GSTIN: ${customer!['gstin']}", style: mono.copyWith(fontSize: 11)),
          const _DashedDivider(),
          // Column Headers
          Row(
            children: [
              Expanded(flex: 5, child: Text('ITEM', style: mono.copyWith(fontWeight: FontWeight.bold))),
              SizedBox(
                width: 44,
                child: Text('QTY', textAlign: TextAlign.right, style: mono.copyWith(fontWeight: FontWeight.bold)),
              ),
              SizedBox(
                width: 68,
                child: Text('RATE', textAlign: TextAlign.right, style: mono.copyWith(fontWeight: FontWeight.bold)),
              ),
              SizedBox(
                width: 72,
                child: Text('AMT', textAlign: TextAlign.right, style: mono.copyWith(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const _DashedDivider(),
          // Line Items
          for (final line in itemLines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line['name'].toString(),
                    style: mono.copyWith(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Text(
                          line['hsn'] != null
                              ? "${line['unit']} · HSN ${line['hsn']} (${rupees(line['bps'])}%)"
                              : "${line['unit']}",
                          style: mono.copyWith(fontSize: 11, color: Colors.black54),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text('${line['quantity']}', textAlign: TextAlign.right, style: mono),
                      ),
                      SizedBox(
                        width: 68,
                        child: Text(rupees(line['pricePaise']), textAlign: TextAlign.right, style: mono),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          rupees(line['amountPaise']),
                          textAlign: TextAlign.right,
                          style: mono.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const _DashedDivider(),
          _ReceiptRow('Total Items: ${itemLines.length}', 'Total Qty: $totalQty', size: 11.5),
          const _DashedDivider(),
          // Totals Summary
          _ReceiptRow('Subtotal', "₹${rupees(data['subtotalPaise'])}"),
          if (discount > 0)
            _ReceiptRow('Discount', "-₹${rupees(discount)}", color: Colors.green.shade800),
          if (data['tax'] != 'NORMAL')
            _ReceiptRow('Taxable Value', "₹${rupees(data['taxablePaise'])}"),
          if (data['tax'] == 'LOCAL') ...[
            _ReceiptRow('CGST', "₹${rupees(data['cgstPaise'])}"),
            _ReceiptRow('SGST', "₹${rupees(data['sgstPaise'])}"),
          ],
          if (data['tax'] == 'INTERSTATE')
            _ReceiptRow('IGST', "₹${rupees(data['igstPaise'])}"),
          const _DashedDivider(doubleLine: true),
          // Net Payable Highlight
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            color: Colors.grey.shade100,
            child: _ReceiptRow(
              'NET PAYABLE',
              '₹${rupees(totalPaise)}',
              bold: true,
              size: 16,
              color: Colors.black,
            ),
          ),
          const _DashedDivider(doubleLine: true),
          if (paidPaise != null && duePaise != null) ...[
            _ReceiptRow('Amount Paid', '₹${rupees(paidPaise)}', size: 12.5),
            _ReceiptRow(
              'Balance / Udhaar',
              '₹${rupees(duePaise)}',
              bold: duePaise > 0,
              color: duePaise > 0 ? Colors.red.shade800 : Colors.green.shade800,
              size: 12.5,
            ),
            const SizedBox(height: 6),
            if (statusLabel != null)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isCancelled || duePaise > 0 ? Colors.red.shade700 : Colors.green.shade700,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'STATUS: $statusLabel',
                  textAlign: TextAlign.center,
                  style: mono.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isCancelled || duePaise > 0 ? Colors.red.shade800 : Colors.green.shade800,
                  ),
                ),
              ),
          ],
          if (discount > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              color: Colors.green.shade50,
              child: Text(
                '*** YOU SAVED ₹${rupees(discount)} ON THIS BILL ***',
                textAlign: TextAlign.center,
                style: mono.copyWith(fontWeight: FontWeight.bold, color: Colors.green.shade900, fontSize: 11.5),
              ),
            ),
          ],
          const _DashedDivider(),
          Text(
            '*** THANK YOU! VISIT AGAIN ***',
            textAlign: TextAlign.center,
            style: mono.copyWith(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            'Goods once sold will be exchanged as per shop policy.',
            textAlign: TextAlign.center,
            style: mono.copyWith(fontSize: 10, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class InvoiceScreen extends ConsumerStatefulWidget {
  const InvoiceScreen(this.invoice, {super.key});
  final Json invoice;
  @override
  ConsumerState<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends ConsumerState<InvoiceScreen> {
  late Json invoice = widget.invoice;
  Future<void> send(String action) async {
    try {
      await const MethodChannel('yash_stores/invoices').invokeMethod(action, invoiceText(invoice));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open Android print or share.')));
    }
  }

  Future<void> collect() async {
    final result = await showDialog<Json>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Collect(invoice),
    );
    if (result != null && mounted) {
      ref.invalidate(summaryProvider);
      setState(() => invoice = result);
    }
  }

  Future<void> cancel() async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel invoice?'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(labelText: 'Reason for cancellation'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel bill')),
        ],
      ),
    );
    if (ok != true || !mounted || reasonCtrl.text.trim().isEmpty) return;
    try {
      final updated = await ref.read(apiProvider).cancelInvoice(invoice['id'], reasonCtrl.text.trim());
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      if (mounted) setState(() => invoice = updated);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> returnItems() async {
    final lines = rows(invoice['details']['lines']);
    if (lines.isEmpty) return;
    final first = lines.first;
    final qtyCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController(text: 'Customer return');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Return ${first['name']}"),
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
      await ref.read(apiProvider).returnSale(invoice['id'], {
        'id': const Uuid().v4(),
        'reason': reasonCtrl.text.trim(),
        'lines': [
          {'productId': first['productId'], 'unit': first['unit'], 'quantity': q},
        ],
      });
      final fresh = await ref.read(apiProvider).invoices(q: '${invoice['number']}');
      final updated = fresh.where((i) => i['id'] == invoice['id']).firstOrNull;
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      if (updated != null && mounted) setState(() => invoice = updated);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(apiProvider).user;
    final cancelled = invoice['status'] == 'CANCELLED';
    return Scaffold(
      appBar: AppBar(
        title: Text("Invoice #${invoice['number']}"),
        actions: [
          IconButton(
            tooltip: 'Print or save PDF',
            icon: const Icon(Icons.print_outlined),
            onPressed: () => send('print'),
          ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => send('share'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (cancelled)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                "CANCELLED: ${invoice['cancelReason'] ?? ''}",
                style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.bold),
              ),
            ),
          Text(localDate(invoice['createdAt'])),
          const SizedBox(height: 12),
          InvoiceBody(invoice['details'], invoiceMeta: invoice),
          const Divider(height: 32),
          for (final r in rows(invoice['payments']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text("${r['method']}  ·  ₹${rupees(r['amountPaise'])}"),
              subtitle: Text(localDate(r['createdAt'])),
            ),
          Text(
            cancelled
                ? 'Cancelled'
                : invoice['duePaise'] == 0
                ? 'Paid in full'
                : "Balance ₹${rupees(invoice['duePaise'])}",
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          if (!cancelled && invoice['duePaise'] > 0 && user?.role != 'VIEWER')
            FilledButton(onPressed: collect, child: const Text('Collect payment')),
          if (!cancelled && user?.role != 'VIEWER') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: returnItems,
              icon: const Icon(Icons.assignment_return_outlined),
              label: const Text('Sales return'),
            ),
          ],
          if (!cancelled && (user?.canEdit ?? false) && rows(invoice['returns']).isEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: cancel,
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('Cancel invoice'),
            ),
          ],
        ],
      ),
    );
  }
}

class _Collect extends ConsumerStatefulWidget {
  const _Collect(this.invoice);
  final Json invoice;
  @override
  ConsumerState<_Collect> createState() => _CollectState();
}

class _CollectState extends ConsumerState<_Collect> {
  late String value = rupees(widget.invoice['duePaise']);
  final id = const Uuid().v4();
  String method = 'CASH';
  String? error;
  bool busy = false;
  Future<void> submit() async {
    final amount = paise(value);
    if (amount == null || amount <= 0 || amount > widget.invoice['duePaise']) {
      setState(() => error = 'Check the amount due.');
      return;
    }
    setState(() => busy = true);
    try {
      final updated = await ref.read(apiProvider).collect(widget.invoice['id'], {
        'amountPaise': amount,
        'method': method,
        'id': id,
      });
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          error = errorText(e);
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Collect payment'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          initialValue: value,
          onChanged: (v) => value = v,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Received', prefixText: '₹ '),
        ),
        const SizedBox(height: 16),
        PaymentField(method, changed: (v) => method = v),
        if (error != null) Notice(error!),
      ],
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: busy ? null : submit, child: const Text('Record')),
    ],
  );
}
