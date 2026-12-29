import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';
import 'catalog.dart';
import 'domain.dart';
import 'l10n.dart';
import 'product_detail.dart';
import 'shared.dart';
import 'upi_qr.dart';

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
    final lang = ref.watch(langProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pick ? tr(lang, 'choose_customer') : tr(lang, 'customers')),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      floatingActionButton: ref.watch(apiProvider).user?.role == 'VIEWER'
          ? null
          : FloatingActionButton.extended(
              onPressed: create,
              icon: const Icon(Icons.add),
              label: Text(tr(lang, 'customer')),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: tr(lang, 'search_shop_phone'),
                prefixIcon: const Icon(Icons.search),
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
                      (c) => [c['name'], c['code'], c['ownerName'], c['phone'], c['address']]
                          .whereType<Object>()
                          .join(' ')
                          .toLowerCase()
                          .contains(q),
                    )
                    .toList();
                if (filtered.isEmpty) return Center(child: Text(tr(lang, 'no_customers')));
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 100),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final c = filtered[i];
                    final details = [
                      if ((c['ownerName'] ?? '').toString().trim().isNotEmpty) c['ownerName'].toString().trim(),
                      if ((c['phone'] ?? '').toString().trim().isNotEmpty) c['phone'].toString().trim(),
                      if ((c['address'] ?? '').toString().trim().isNotEmpty) c['address'].toString().trim(),
                      c['code'].toString(),
                    ];
                    return ListTile(
                      title: Text(c['name']),
                      subtitle: Text(details.join(' · ')),
                      trailing: Text("${tr(lang, 'due')} ${moneyTotal(c['outstandingPaise'])}"),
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
  String _autoCode(String name, String? phone) {
    final prefix = name
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '')
        .padRight(3, 'C');
    final shortPrefix = prefix.length > 6 ? prefix.substring(0, 6) : prefix;
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    final suffix = digits.length >= 4
        ? digits.substring(digits.length - 4)
        : const Uuid().v4().replaceAll('-', '').substring(0, 4).toUpperCase();
    return '$shortPrefix-$suffix';
  }

  Future<void> save() async {
    final name = (values['name'] ?? '').toString().trim();
    if (name.isEmpty) {
      setState(() => error = 'Enter shop / customer name.');
      return;
    }
    final limit = paise(creditLimit);
    final open = paise(opening);
    if (limit == null || open == null) {
      setState(() => error = 'Check credit limit or opening balance.');
      return;
    }
    final phone = values['phone']?.toString().trim();
    final owner = values['ownerName']?.toString().trim();
    final address = values['address']?.toString().trim();
    // Warn if an exact same shop name already exists so accounts never get confused.
    try {
      final existing = await ref.read(apiProvider).customers();
      final matches = existing
          .where((c) => c['name'].toString().trim().toLowerCase() == name.toLowerCase())
          .toList();
      if (matches.isNotEmpty && mounted) {
        final hasExtraId =
            (phone != null && phone.isNotEmpty) ||
            (owner != null && owner.isNotEmpty) ||
            (address != null && address.isNotEmpty);
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Same shop name already exists'),
            content: Text(
              hasExtraId
                  ? 'Another "$name" already exists (${matches.map((m) => m['phone'] ?? m['code']).join(', ')}). A unique ID will be created so both stay separate.'
                  : 'Another "$name" already exists (${matches.map((m) => m['phone'] ?? m['code']).join(', ')}). Recommended: add phone, owner name, or area to avoid confusion.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Go back & add details'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Create anyway'),
              ),
            ],
          ),
        );
        if (proceed != true || !mounted) return;
      }
    } catch (_) {}

    final rawCode = (values['code'] ?? '').toString().trim();
    final code = rawCode.isEmpty ? _autoCode(name, phone) : rawCode;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final customer = await ref.read(apiProvider).addCustomer({
        ...values,
        'name': name,
        'code': code,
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
          'name': 'Shop / customer name *',
          'phone': 'Phone (optional, recommended)',
          'ownerName': 'Owner name (optional)',
          'address': 'Area / address (optional)',
          'code': 'Retailer code (optional · auto-generated)',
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
    final lang = ref.watch(langProvider);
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
                  title: Text(tr(lang, 'outstanding_balance')),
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
                        label: Text(tr(lang, 'collect_payment')),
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
                      label: Text(tr(lang, 'invoices')),
                    ),
                  ),
                ],
              ),
              const Divider(height: 28),
              Text(tr(lang, 'ledger'), style: Theme.of(context).textTheme.titleMedium),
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
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.customer?['name'] ??
              (widget.outstanding
                  ? tr(lang, 'outstanding')
                  : widget.today
                  ? tr(lang, 'todays_invoices')
                  : tr(lang, 'invoices')),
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
              decoration: InputDecoration(
                hintText: tr(lang, 'search_invoice_hint'),
                prefixIcon: const Icon(Icons.search),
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
                    child: Text(widget.outstanding ? tr(lang, 'no_outstanding') : tr(lang, 'no_invoices')),
                  );
                return ListView(
                  children: [
                    if (snapshot.data!.length == 100) const ListTile(title: Text('Latest 100 invoices')),
                    for (final invoice in snapshot.data!)
                      ListTile(
                        title: Text(
                          "#${invoice['number']}  ·  ${invoice['details']['customer']?['name'] ?? tr(lang, 'walk_in')}${invoice['status'] == 'CANCELLED' ? '  (${tr(lang, 'cancelled')})' : ''}",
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
                                  ? tr(lang, 'cancelled')
                                  : invoice['duePaise'] == 0
                                  ? tr(lang, 'paid')
                                  : "${tr(lang, 'due')} ₹${rupees(invoice['duePaise'])}",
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
    _center('KAMLESH STORES', w),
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

String premiumBillMessage(Json invoice, AppLang lang) {
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final itemLines = rows(d['lines']);
  final totalPaise = (invoice['totalPaise'] as int?) ?? 0;
  final duePaise = (invoice['duePaise'] as int?) ?? 0;
  final paidPaise = totalPaise - duePaise;
  final discountPaise = (d['discountPaise'] as int?) ?? 0;
  final billDate = localDate(invoice['createdAt']).split('   ').first;
  final custName = customer?['name']?.toString() ?? tr(lang, 'walk_in');
  final statusText = invoice['status'] == 'CANCELLED'
      ? tr(lang, 'cancelled')
      : duePaise == 0
      ? tr(lang, 'paid_in_full')
      : paidPaise > 0
      ? tr(lang, 'partially_paid')
      : tr(lang, 'unpaid_credit');

  final header = switch (lang) {
    AppLang.gu => '🙏 *નમસ્તે $custName,*\n*કમલેશ સ્ટોર્સ* માંથી ખરીદી કરવા બદલ આભાર! ✨',
    AppLang.hi => '🙏 *नमस्ते $custName,*\n*कमलेश स्टोर्स* से खरीदारी करने के लिए धन्यवाद! ✨',
    AppLang.en => '🙏 *Namaste $custName,*\nThank you for shopping with *KAMLESH STORES*! ✨',
  };
  final itemsBlock = itemLines
      .asMap()
      .entries
      .map((e) {
        final l = e.value;
        final name = localizedProductName(l['name'].toString(), null, lang);
        return '▫️ *${e.key + 1}. $name*\n'
            '     ${l['quantity']} ${l['unit']}  ×  ₹${rupees(l['pricePaise'])}  =  *₹${rupees(l['amountPaise'])}*';
      })
      .join('\n\n');
  final footer = switch (lang) {
    AppLang.gu =>
      '🖼️ આપનું રંગીન *A4 બિલ* આ મેસેજ સાથે મોકલેલ છે.\n'
      'કોઈ પણ પૂછપરછ અથવા નવા ઓર્ડર માટે અમને મેસેજ કરો. ફરી પધારજો! 🙏\n'
      '— *ટીમ કમલેશ સ્ટોર્સ*',
    AppLang.hi =>
      '🖼️ आपका रंगीन *A4 बिल* इस मैसेज के साथ भेजा गया है।\n'
      'किसी भी सहायता या नए ऑर्डर के लिए संपर्क करें। फिर पधारें! 🙏\n'
      '— *टीम कमलेश स्टोर्स*',
    AppLang.en =>
      '🖼️ Your colorful *A4 Bill* is attached with this message.\n'
      'For any assistance or repeat orders, feel free to reply here. Visit again! 🙏\n'
      '— *Team Kamlesh Stores*',
  };

  return [
    header,
    '',
    '━━━━━━━━━━━━━━━━━━━━',
    '🧾 *${tr(lang, 'bill_no')}:* #${invoice['number']}  |  📅 $billDate',
    '👤 *${tr(lang, 'customer')}:* $custName',
    if (d['sellerGstin'] != null) '🏢 GSTIN: ${d['sellerGstin']}',
    '━━━━━━━━━━━━━━━━━━━━',
    itemsBlock,
    '━━━━━━━━━━━━━━━━━━━━',
    '${tr(lang, 'subtotal')}: ₹${rupees(d['subtotalPaise'])}',
    if (discountPaise > 0) '${tr(lang, 'discount')}: -₹${rupees(discountPaise)} 🎉',
    '*💰 ${tr(lang, 'net_payable')}: ₹${rupees(totalPaise)}*',
    '${tr(lang, 'amount_paid')}: ₹${rupees(paidPaise)}',
    if (duePaise > 0) '⚠️ *${tr(lang, 'balance_due')}: ₹${rupees(duePaise)}*',
    '✅ *${tr(lang, 'status_prefix')}:* $statusText',
    '━━━━━━━━━━━━━━━━━━━━',
    footer,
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
  const InvoiceBody(this.data, {super.key, this.invoiceMeta, this.lang = AppLang.en});
  final Json data;
  final Json? invoiceMeta;
  final AppLang lang;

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
        ? tr(lang, 'cancelled')
        : duePaise == null
        ? null
        : duePaise == 0
        ? tr(lang, 'paid_in_full')
        : paidPaise! > 0
        ? tr(lang, 'partially_paid')
        : tr(lang, 'unpaid_credit');
    final mono = TextStyle(
      fontFamily: lang == AppLang.en ? 'monospace' : null,
      color: Colors.black87,
      fontSize: 12,
    );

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
          // Store Header
          Text(
            tr(lang, 'app_name').toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: lang == AppLang.en ? 'monospace' : null,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: lang == AppLang.en ? 2.0 : 0.5,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            data['tax'] == 'NORMAL' ? tr(lang, 'bill_title_normal') : tr(lang, 'bill_title_gst'),
            textAlign: TextAlign.center,
            style: mono.copyWith(fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 0.5),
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
              billNo != null ? "${tr(lang, 'bill_no')}: #$billNo" : 'Preview Bill',
              createdAt != null ? localDate(createdAt).split('   ').first : '',
              size: 11.5,
            ),
          _ReceiptRow(
            "${tr(lang, 'cashier')}: ${data['cashier']}",
            "${data['mode']}",
            size: 11.5,
          ),
          const SizedBox(height: 2),
          Text(
            "${tr(lang, 'customer')}: ${customer?['name'] ?? tr(lang, 'walk_in')}",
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
              Expanded(flex: 5, child: Text(tr(lang, 'col_item'), style: mono.copyWith(fontWeight: FontWeight.bold))),
              SizedBox(
                width: 44,
                child: Text(tr(lang, 'col_qty'), textAlign: TextAlign.right, style: mono.copyWith(fontWeight: FontWeight.bold)),
              ),
              SizedBox(
                width: 68,
                child: Text(tr(lang, 'col_rate'), textAlign: TextAlign.right, style: mono.copyWith(fontWeight: FontWeight.bold)),
              ),
              SizedBox(
                width: 72,
                child: Text(tr(lang, 'col_amt'), textAlign: TextAlign.right, style: mono.copyWith(fontWeight: FontWeight.bold)),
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
                    localizedProductName(line['name'].toString(), null, lang),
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
          _ReceiptRow("${tr(lang, 'total_items')}: ${itemLines.length}", "${tr(lang, 'total_qty')}: $totalQty", size: 11.5),
          const _DashedDivider(),
          // Totals Summary
          _ReceiptRow(tr(lang, 'subtotal'), "₹${rupees(data['subtotalPaise'])}"),
          if (discount > 0)
            _ReceiptRow(tr(lang, 'discount'), "-₹${rupees(discount)}", color: Colors.green.shade800),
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
              tr(lang, 'net_payable'),
              '₹${rupees(totalPaise)}',
              bold: true,
              size: 16,
              color: Colors.black,
            ),
          ),
          const _DashedDivider(doubleLine: true),
          if (paidPaise != null && duePaise != null) ...[
            _ReceiptRow(tr(lang, 'amount_paid'), '₹${rupees(paidPaise)}', size: 12.5),
            _ReceiptRow(
              tr(lang, 'balance_due'),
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
                  "${tr(lang, 'status_prefix')}: $statusLabel",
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
            tr(lang, 'thank_you'),
            textAlign: TextAlign.center,
            style: mono.copyWith(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            tr(lang, 'policy'),
            textAlign: TextAlign.center,
            style: mono.copyWith(fontSize: 10, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

String _escHtml(Object? raw) => (raw ?? '')
    .toString()
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String invoiceHtml(Json invoice) {
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final itemLines = rows(d['lines']);
  final payments = rows(invoice['payments']);
  final totalQty = itemLines.fold<int>(0, (s, l) => s + ((l['quantity'] as num?)?.toInt() ?? 0));
  final totalPaise = (invoice['totalPaise'] as int?) ?? 0;
  final duePaise = (invoice['duePaise'] as int?) ?? 0;
  final paidPaise = totalPaise - duePaise;
  final discountPaise = (d['discountPaise'] as int?) ?? 0;
  final isGst = d['tax'] != 'NORMAL';
  final isCancelled = invoice['status'] == 'CANCELLED';
  final payStatus = isCancelled
      ? 'CANCELLED'
      : duePaise == 0
      ? 'PAID IN FULL'
      : paidPaise > 0
      ? 'PARTIALLY PAID'
      : 'UNPAID / CREDIT';
  final payMethods = payments.isEmpty
      ? 'CREDIT'
      : payments.map((p) => p['method'].toString()).toSet().join(' / ');
  final invDate = localDate(invoice['createdAt']).split('   ').first;
  final invTime = localDate(invoice['createdAt']).contains('   ')
      ? localDate(invoice['createdAt']).split('   ').last
      : '';

  final itemRows = StringBuffer();
  for (var i = 0; i < itemLines.length; i++) {
    final l = itemLines[i];
    itemRows.writeln('''
      <tr>
        <td class="c">${i + 1}</td>
        <td class="c">${_escHtml(l['hsn'] ?? '-')}</td>
        <td><strong>${_escHtml(l['name'])}</strong><br/><span class="muted">${_escHtml(l['unit'])}${l['hsn'] != null ? ' · GST ${rupees(l['bps'])}%' : ''}</span></td>
        <td class="r">${_escHtml(l['quantity'])}</td>
        <td class="r">${rupees(l['pricePaise'])}</td>
        <td class="r"><strong>${rupees(l['amountPaise'])}</strong></td>
      </tr>
    ''');
  }

  final gstTable = isGst
      ? '''
      <div class="section-title">GST BREAKUP DETAILS (AMOUNT IN Rs.)</div>
      <table class="grid">
        <thead>
          <tr>
            <th>TAX SUMMARY</th>
            <th class="r">TAXABLE AMT (Rs.)</th>
            <th class="r">CGST (Rs.)</th>
            <th class="r">SGST (Rs.)</th>
            <th class="r">IGST (Rs.)</th>
            <th class="r">TOTAL TAX (Rs.)</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>${_escHtml(d['tax'] == 'LOCAL' ? 'LOCAL (CGST + SGST)' : 'INTERSTATE (IGST)')}</td>
            <td class="r">${rupees(d['taxablePaise'])}</td>
            <td class="r">${rupees(d['cgstPaise'] ?? 0)}</td>
            <td class="r">${rupees(d['sgstPaise'] ?? 0)}</td>
            <td class="r">${rupees(d['igstPaise'] ?? 0)}</td>
            <td class="r"><strong>${rupees(d['taxPaise'] ?? 0)}</strong></td>
          </tr>
        </tbody>
      </table>
      '''
      : '';

  final paymentList = payments.isEmpty
      ? '<div class="muted">No payment recorded yet.</div>'
      : payments
            .map(
              (p) =>
                  '<div class="pay-row"><span>${_escHtml(p['method'])} (${_escHtml(localDate(p['createdAt']).split('   ').first)})</span><strong>Rs. ${rupees(p['amountPaise'])}</strong></div>',
            )
            .join();

  return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8"/>
<style>
  @page { size: A4; margin: 10mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
  body { margin: 0; font-family: Arial, Helvetica, sans-serif; font-size: 11px; color: #1a1a1a; background: #fff; }
  .sheet { border: 2px solid #0b4f3a; border-radius: 6px; overflow: hidden; }
  .header { display: table; width: 100%; border-bottom: 3px solid #c99a2e; background: #0b4f3a; color: #ffffff; }
  .header > div { display: table-cell; vertical-align: middle; padding: 12px 14px; }
  .brand-box { width: 30%; border-right: 1px solid rgba(255,255,255,0.22); }
  .brand-logo { font-size: 20px; font-weight: 900; color: #ffffff; letter-spacing: 0.6px; }
  .brand-sub { font-size: 8.5px; color: #f1d994; font-weight: bold; letter-spacing: 1.4px; margin-top: 2px; }
  .center-box { width: 42%; text-align: center; }
  .store-title { font-size: 15px; font-weight: bold; margin-bottom: 3px; color: #ffffff; }
  .center-box .muted { color: #dceee7; }
  .right-box { width: 28%; text-align: right; border-left: 1px solid rgba(255,255,255,0.22); }
  .right-box .muted { color: #dceee7; }
  .inv-badge { font-size: 12px; font-weight: bold; color: #f1d994; letter-spacing: 1px; }
  .inv-no { font-size: 15px; font-weight: bold; margin-top: 2px; color: #ffffff; }
  .meta { display: table; width: 100%; background: #f3f7f5; border-bottom: 1.5px solid #0b4f3a; }
  .meta > div { display: table-cell; width: 50%; padding: 9px 12px; vertical-align: top; }
  .meta > div:first-child { border-right: 1px solid #c9d8d2; }
  .kv { margin: 2.5px 0; color: #162a23; }
  .kv b { display: inline-block; min-width: 110px; color: #0b4f3a; }
  table.grid { width: 100%; border-collapse: collapse; }
  table.grid th, table.grid td { border: 1px solid #cbd8d3; padding: 7px 8px; vertical-align: top; }
  table.grid thead th { background: #e3efe9; font-size: 9.5px; text-transform: uppercase; letter-spacing: 0.4px; color: #0b4f3a; border-bottom: 1.5px solid #0b4f3a; }
  .c { text-align: center; }
  .r { text-align: right; }
  .muted { color: #52665f; font-size: 9.5px; }
  .summary-wrap { display: table; width: 100%; border-bottom: 1px solid #cbd8d3; }
  .summary-left { display: table-cell; width: 58%; padding: 10px 12px; vertical-align: top; }
  .summary-right { display: table-cell; width: 42%; border-left: 1px solid #cbd8d3; vertical-align: top; }
  .sum-row { display: table; width: 100%; padding: 5px 10px; border-bottom: 1px solid #e6eeeb; }
  .sum-row span { display: table-cell; }
  .sum-row span:last-child { text-align: right; }
  .payable { display: table; width: 100%; background: #0b4f3a; padding: 9px 11px; border-top: 2px solid #c99a2e; font-size: 13px; font-weight: bold; color: #ffffff; }
  .payable span { display: table-cell; }
  .payable span:last-child { text-align: right; }
  .boxes { display: table; width: 100%; padding: 10px 12px; }
  .box-cell { display: table-cell; width: 50%; vertical-align: top; }
  .box-cell:first-child { padding-right: 8px; }
  .box-cell:last-child { padding-left: 8px; }
  .dash-box { border: 1.5px dashed #555; border-radius: 10px; background: #f8f9f8; padding: 10px 12px; }
  .status-paid { border-color: #1b5e20; background: #f1f8e9; color: #1b5e20; }
  .status-due { border-color: #b71c1c; background: #ffebee; color: #b71c1c; }
  .pay-row { display: table; width: 100%; font-size: 10px; margin-top: 2px; }
  .pay-row span, .pay-row strong { display: table-cell; }
  .pay-row strong { text-align: right; }
  .section-title { font-size: 9.5px; font-weight: bold; padding: 8px 12px 4px; color: #1b5e20; letter-spacing: 0.5px; }
  .footer { background: #e8ece8; border-top: 1.5px solid #222; padding: 7px 12px; font-size: 9.5px; display: table; width: 100%; }
  .footer > div { display: table-cell; }
  .footer > div:last-child { text-align: right; }
  .terms { padding: 8px 12px; font-size: 9px; color: #444; }
  .thanks { text-align: center; font-weight: bold; font-size: 11px; color: #1b5e20; padding-bottom: 8px; letter-spacing: 0.8px; }
</style>
</head>
<body>
<div class="sheet">
  <div class="header">
    <div class="brand-box">
      <div class="brand-logo">KAMLESH STORES</div>
      <div class="brand-sub">WHOLESALE &amp; RETAIL</div>
    </div>
    <div class="center-box">
      <div class="store-title">Kamlesh Stores</div>
      <div class="muted">${_escHtml(d['sellerAddress'] ?? 'Wholesale Business')}</div>
      ${d['sellerGstin'] != null ? '<div class="muted"><strong>GSTIN:</strong> ${_escHtml(d['sellerGstin'])}</div>' : ''}
    </div>
    <div class="right-box">
      <div class="inv-badge">${isGst ? 'TAX INVOICE' : 'CASH MEMO'}</div>
      <div class="inv-no">Bill #${_escHtml(invoice['number'])}</div>
      <div class="muted">${_escHtml(d['mode'])}</div>
    </div>
  </div>

  <div class="meta">
    <div>
      <div class="kv"><b>INVOICE NUMBER:</b> #${_escHtml(invoice['number'])}</div>
      <div class="kv"><b>INVOICE DATE:</b> ${_escHtml(invDate)} ${invTime.isNotEmpty ? _escHtml(invTime) : ''}</div>
      <div class="kv"><b>PAYMENT MODE:</b> ${_escHtml(payMethods)}</div>
      <div class="kv"><b>TOTAL ITEMS:</b> ${itemLines.length} &nbsp;&nbsp; <b>TOTAL QTY:</b> $totalQty</div>
      <div class="kv"><b>CASHIER:</b> ${_escHtml(d['cashier'])}</div>
    </div>
    <div>
      <div class="kv"><b>CUSTOMER NAME:</b> ${_escHtml(customer?['name'] ?? 'Walk-in customer')}</div>
      ${customer?['phone'] != null ? '<div class="kv"><b>MOBILE NUMBER:</b> ${_escHtml(customer!['phone'])}</div>' : ''}
      <div class="kv"><b>DELIVERY MODE:</b> SHOP PICKUP</div>
      ${customer?['address'] != null ? '<div class="kv"><b>ADDRESS:</b> ${_escHtml(customer!['address'])}</div>' : ''}
      ${customer?['gstin'] != null ? '<div class="kv"><b>BUYER GSTIN:</b> ${_escHtml(customer!['gstin'])}</div>' : ''}
    </div>
  </div>

  <table class="grid">
    <thead>
      <tr>
        <th class="c" style="width:7%">SR NO.</th>
        <th class="c" style="width:12%">HSN</th>
        <th style="width:45%">ITEM(S) PURCHASED</th>
        <th class="r" style="width:8%">QTY</th>
        <th class="r" style="width:14%">RATE (Rs.)</th>
        <th class="r" style="width:14%">VALUE (Rs.)</th>
      </tr>
    </thead>
    <tbody>
      ${itemRows.toString()}
    </tbody>
  </table>

  <div class="summary-wrap">
    <div class="summary-left">
      <div class="muted" style="margin-bottom:4px"><strong>PAYMENT RECEIPTS</strong></div>
      $paymentList
    </div>
    <div class="summary-right">
      <div class="sum-row"><span>SUB TOTAL</span><span>Rs. ${rupees(d['subtotalPaise'])}</span></div>
      ${discountPaise > 0 ? '<div class="sum-row" style="color:#1b5e20"><span>DISCOUNT</span><span>-Rs. ${rupees(discountPaise)}</span></div>' : ''}
      ${isGst ? '<div class="sum-row"><span>TAXABLE VALUE</span><span>Rs. ${rupees(d['taxablePaise'])}</span></div>' : ''}
      ${d['tax'] == 'LOCAL' ? '<div class="sum-row"><span>CGST</span><span>Rs. ${rupees(d['cgstPaise'])}</span></div><div class="sum-row"><span>SGST</span><span>Rs. ${rupees(d['sgstPaise'])}</span></div>' : ''}
      ${d['tax'] == 'INTERSTATE' ? '<div class="sum-row"><span>IGST</span><span>Rs. ${rupees(d['igstPaise'])}</span></div>' : ''}
      <div class="payable"><span>AMOUNT PAYABLE:</span><span>Rs. ${rupees(totalPaise)}</span></div>
    </div>
  </div>

  $gstTable

  <div class="boxes">
    <div class="box-cell">
      <div class="dash-box">
        <div class="pay-row"><span>Total Bill Value:</span><strong>Rs. ${rupees(d['subtotalPaise'])}</strong></div>
        <div class="pay-row" style="color:#1b5e20"><span>Total Savings / Discount:</span><strong>Rs. ${rupees(discountPaise)}</strong></div>
      </div>
    </div>
    <div class="box-cell">
      <div class="dash-box ${isCancelled || duePaise > 0 ? 'status-due' : 'status-paid'}">
        <div style="text-align:center;font-weight:bold;font-size:12px;margin-bottom:4px">$payStatus</div>
        <div class="pay-row"><span>Amount Received:</span><strong>Rs. ${rupees(paidPaise)}</strong></div>
        <div class="pay-row"><span>Balance Due / Udhaar:</span><strong>Rs. ${rupees(duePaise)}</strong></div>
      </div>
    </div>
  </div>

  <div class="footer">
    <div><strong>KAMLESH STORES</strong>${d['sellerGstin'] != null ? ' &nbsp;|&nbsp; GSTIN: ${_escHtml(d['sellerGstin'])}' : ''}</div>
    <div>Invoice #${_escHtml(invoice['number'])}</div>
  </div>
  <div class="terms">
    Goods once sold will be exchanged as per shop policy. Subject to local jurisdiction. This is a computer generated invoice.
  </div>
  <div class="thanks">THANK YOU FOR SHOPPING WITH KAMLESH STORES!</div>
</div>
</body>
</html>
''';
}

String thermalInvoiceHtml(Json invoice) {
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final itemLines = rows(d['lines']);
  final payments = rows(invoice['payments']);
  final totalQty = itemLines.fold<int>(0, (s, l) => s + ((l['quantity'] as num?)?.toInt() ?? 0));
  final totalPaise = (invoice['totalPaise'] as int?) ?? 0;
  final duePaise = (invoice['duePaise'] as int?) ?? 0;
  final paidPaise = totalPaise - duePaise;
  final discountPaise = (d['discountPaise'] as int?) ?? 0;
  final isGst = d['tax'] != 'NORMAL';
  final isCancelled = invoice['status'] == 'CANCELLED';
  final payStatus = isCancelled
      ? 'CANCELLED'
      : duePaise == 0
      ? 'PAID IN FULL'
      : paidPaise > 0
      ? 'PARTIALLY PAID'
      : 'UNPAID / CREDIT';
  final itemRows = itemLines
      .asMap()
      .entries
      .map((e) {
        final l = e.value;
        return '''
        <tr>
          <td class="item">${e.key + 1}. <strong>${_escHtml(l['name'])}</strong><br/><span class="muted">${_escHtml(l['unit'])}${l['hsn'] != null ? ' · HSN ${_escHtml(l['hsn'])}' : ''}</span></td>
          <td class="r">${_escHtml(l['quantity'])}</td>
          <td class="r">${rupees(l['pricePaise'])}</td>
          <td class="r"><strong>${rupees(l['amountPaise'])}</strong></td>
        </tr>''';
      })
      .join();
  return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8"/>
<style>
  @page { size: 80mm auto; margin: 3mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
  body { margin: 0; font-family: Arial, Helvetica, sans-serif; font-size: 11px; color: #111; background: #fff; }
  .slip { border: 1.5px solid #1b5e20; padding: 8px; max-width: 78mm; margin: 0 auto; }
  .top { background: #0b4f3a; color: #fff; text-align: center; padding: 9px 6px; border-radius: 4px; border-bottom: 2.5px solid #c99a2e; }
  .top h1 { margin: 0; font-size: 17px; letter-spacing: 1px; }
  .top div { font-size: 9.5px; margin-top: 2px; }
  .meta { padding: 6px 2px; border-bottom: 1.5px dashed #555; font-size: 10px; line-height: 1.45; }
  table { width: 100%; border-collapse: collapse; margin-top: 6px; }
  th { background: #e8f5e9; border-top: 1px solid #1b5e20; border-bottom: 1px solid #1b5e20; padding: 4px 3px; font-size: 9.5px; text-align: left; }
  td { border-bottom: 1px dotted #aaa; padding: 4px 3px; vertical-align: top; font-size: 10px; }
  .r { text-align: right; white-space: nowrap; }
  .muted { color: #555; font-size: 8.5px; }
  .row { display: table; width: 100%; padding: 2px 2px; font-size: 10.5px; }
  .row span { display: table-cell; }
  .row span:last-child { text-align: right; }
  .net { background: #e8f5e9; border-top: 1.5px solid #1b5e20; border-bottom: 1.5px solid #1b5e20; padding: 6px 4px; margin: 6px 0; font-weight: bold; font-size: 13px; color: #1b5e20; }
  .badge { text-align: center; font-weight: bold; padding: 4px; border-radius: 4px; margin-top: 6px; font-size: 10.5px; border: 1.5px dashed ${isCancelled || duePaise > 0 ? '#b71c1c' : '#1b5e20'}; color: ${isCancelled || duePaise > 0 ? '#b71c1c' : '#1b5e20'}; background: ${isCancelled || duePaise > 0 ? '#ffebee' : '#f1f8e9'}; }
  .save { text-align: center; font-weight: bold; color: #1b5e20; background: #e8f5e9; padding: 4px; margin-top: 6px; font-size: 10px; border-radius: 4px; }
  .foot { text-align: center; font-size: 9.5px; margin-top: 8px; padding-top: 6px; border-top: 1px dashed #666; }
</style>
</head>
<body>
<div class="slip">
  <div class="top">
    <h1>KAMLESH STORES</h1>
    <div>${isGst ? 'TAX INVOICE (GST)' : 'CASH MEMO / SHOP BILL'} · ${_escHtml(d['mode'])}</div>
    ${d['sellerGstin'] != null ? '<div>GSTIN: ${_escHtml(d['sellerGstin'])}</div>' : ''}
  </div>
  <div class="meta">
    <div><strong>Bill No:</strong> #${_escHtml(invoice['number'])} &nbsp;|&nbsp; <strong>Date:</strong> ${_escHtml(localDate(invoice['createdAt']))}</div>
    <div><strong>Cashier:</strong> ${_escHtml(d['cashier'])}</div>
    <div><strong>Customer:</strong> ${_escHtml(customer?['name'] ?? 'Walk-in customer')}${customer?['phone'] != null ? ' (${_escHtml(customer!['phone'])})' : ''}</div>
  </div>
  <table>
    <thead>
      <tr>
        <th>ITEM</th>
        <th class="r">QTY</th>
        <th class="r">RATE</th>
        <th class="r">AMT</th>
      </tr>
    </thead>
    <tbody>$itemRows</tbody>
  </table>
  <div class="row" style="margin-top:4px;font-size:9.5px;color:#444"><span>Items: ${itemLines.length}</span><span>Total Qty: $totalQty</span></div>
  <div class="row"><span>Subtotal</span><span>Rs. ${rupees(d['subtotalPaise'])}</span></div>
  ${discountPaise > 0 ? '<div class="row" style="color:#1b5e20"><span>Discount</span><span>-Rs. ${rupees(discountPaise)}</span></div>' : ''}
  ${isGst ? '<div class="row"><span>Tax (GST)</span><span>Rs. ${rupees(d['taxPaise'] ?? 0)}</span></div>' : ''}
  <div class="row net"><span>NET PAYABLE</span><span>Rs. ${rupees(totalPaise)}</span></div>
  ${payments.map((p) => '<div class="row" style="font-size:9.5px"><span>Paid (${_escHtml(p['method'])})</span><span>Rs. ${rupees(p['amountPaise'])}</span></div>').join()}
  <div class="row"><span><strong>Total Paid</strong></span><span><strong>Rs. ${rupees(paidPaise)}</strong></span></div>
  <div class="row"><span><strong>Balance / Udhaar</strong></span><span><strong>Rs. ${rupees(duePaise)}</strong></span></div>
  <div class="badge">STATUS: $payStatus</div>
  ${discountPaise > 0 ? '<div class="save">*** YOU SAVED Rs. ${rupees(discountPaise)} ***</div>' : ''}
  <div class="foot"><strong>THANK YOU! VISIT AGAIN!</strong><br/>Have a great day!</div>
</div>
</body>
</html>
''';
}

String receiptHtml(Json invoice, {AppLang lang = AppLang.en}) {
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final itemLines = rows(d['lines']);
  final payments = rows(invoice['payments']);
  final totalQty = itemLines.fold<int>(0, (s, l) => s + ((l['quantity'] as num?)?.toInt() ?? 0));
  final totalPaise = (invoice['totalPaise'] as int?) ?? 0;
  final duePaise = (invoice['duePaise'] as int?) ?? 0;
  final paidPaise = totalPaise - duePaise;
  final discountPaise = (d['discountPaise'] as int?) ?? 0;
  final isGst = d['tax'] != 'NORMAL';
  final isCancelled = invoice['status'] == 'CANCELLED';
  final statusLabel = isCancelled
      ? tr(lang, 'cancelled')
      : duePaise == 0
      ? tr(lang, 'paid_in_full')
      : paidPaise > 0
      ? tr(lang, 'partially_paid')
      : tr(lang, 'unpaid_credit');
  final statusBg = isCancelled || duePaise > 0 ? '#fef2f2' : '#ecfdf5';
  final statusFg = isCancelled || duePaise > 0 ? '#b91c1c' : '#065f46';
  final statusBd = isCancelled || duePaise > 0 ? '#fca5a5' : '#6ee7b7';
  final billDate = localDate(invoice['createdAt']).split('   ').first;
  final billTime = localDate(invoice['createdAt']).contains('   ')
      ? localDate(invoice['createdAt']).split('   ').last
      : '';
  final itemRows = itemLines
      .asMap()
      .entries
      .map((e) {
        final l = e.value;
        return '''
        <tr>
          <td class="item">
            <div class="iname">${_escHtml(l['name'])}</div>
            <div class="isub">${_escHtml(l['unit'])}${l['hsn'] != null ? ' · HSN ${_escHtml(l['hsn'])} (${rupees(l['bps'])}%)' : ''}</div>
          </td>
          <td class="num">${_escHtml(l['quantity'])}</td>
          <td class="num">${rupees(l['pricePaise'])}</td>
          <td class="num amt">${rupees(l['amountPaise'])}</td>
        </tr>''';
      })
      .join();

  return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1.0"/>
<style>
  @page { size: auto; margin: 4mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
  html, body { margin: 0; padding: 0; background: #ffffff; font-family: Arial, Helvetica, sans-serif; color: #111827; }
  .wrap { width: 100%; padding: 14px; background: #ffffff; }
  .card { width: 100%; border: 1.5px solid #e5e7eb; border-radius: 12px; overflow: hidden; background: #ffffff; }
  .brand { background: #0b4f3a; color: #ffffff; padding: 18px 16px 14px; text-align: center; border-bottom: 3px solid #c99a2e; }
  .brand h1 { margin: 0; font-size: 21px; font-weight: 800; letter-spacing: 1.8px; }
  .brand .tag { margin-top: 4px; font-size: 10px; letter-spacing: 1.6px; color: #f1d994; font-weight: 700; }
  .brand .addr { margin-top: 4px; font-size: 10px; opacity: 0.85; }
  .body { padding: 14px 16px 16px; }
  .meta-box { background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 8px; padding: 10px 12px; margin-bottom: 12px; }
  .mrow { width: 100%; display: table; font-size: 11px; margin: 2.5px 0; }
  .mrow span { display: table-cell; }
  .mrow .k { color: #64748b; width: 42%; font-weight: 600; }
  .mrow .v { text-align: right; color: #0f172a; font-weight: 600; }
  table.items { width: 100%; border-collapse: collapse; margin-top: 4px; }
  table.items thead th { font-size: 10px; letter-spacing: 0.6px; color: #475569; text-transform: uppercase; border-top: 1.5px solid #cbd5e1; border-bottom: 1.5px solid #cbd5e1; padding: 8px 4px; text-align: left; }
  table.items thead th.num { text-align: right; }
  table.items tbody td { padding: 9px 4px; border-bottom: 1px dashed #e2e8f0; vertical-align: top; }
  .iname { font-size: 12.5px; font-weight: 700; color: #0f172a; }
  .isub { font-size: 10px; color: #64748b; margin-top: 2px; }
  .num { text-align: right; font-size: 12px; color: #1e293b; white-space: nowrap; }
  .amt { font-weight: 700; color: #0f172a; }
  .count-bar { display: table; width: 100%; font-size: 10.5px; color: #475569; padding: 8px 2px; border-bottom: 1px solid #cbd5e1; }
  .count-bar span { display: table-cell; }
  .count-bar span:last-child { text-align: right; }
  .totals { padding: 8px 2px 4px; }
  .trow { display: table; width: 100%; font-size: 12px; margin: 4px 0; color: #334155; }
  .trow span { display: table-cell; }
  .trow span:last-child { text-align: right; font-weight: 600; }
  .net-box { background: #111827; color: #ffffff; border-radius: 8px; padding: 11px 12px; margin: 10px 0 8px; display: table; width: 100%; }
  .net-box span { display: table-cell; vertical-align: middle; font-size: 13px; font-weight: 700; letter-spacing: 0.6px; }
  .net-box span:last-child { text-align: right; font-size: 17px; font-weight: 800; }
  .status { background: $statusBg; border: 1.5px solid $statusBd; color: $statusFg; text-align: center; padding: 7px 10px; border-radius: 8px; font-size: 11.5px; font-weight: 800; letter-spacing: 0.8px; margin-top: 10px; }
  .save { background: #ecfdf5; color: #065f46; border-radius: 6px; text-align: center; padding: 6px 8px; font-size: 11px; font-weight: 700; margin-top: 8px; }
  .pays { margin-top: 8px; padding-top: 6px; border-top: 1px dashed #cbd5e1; }
  .foot { text-align: center; margin-top: 14px; padding-top: 10px; border-top: 1px solid #e2e8f0; }
  .foot .ty { font-size: 12px; font-weight: 800; color: #0f5132; letter-spacing: 0.8px; }
  .foot .pol { font-size: 9.5px; color: #64748b; margin-top: 4px; line-height: 1.4; }
</style>
</head>
<body>
<div class="wrap">
  <div class="card">
    <div class="brand">
      <h1>${_escHtml(tr(lang, 'app_name').toUpperCase())}</h1>
      <div class="tag">${_escHtml(isGst ? tr(lang, 'bill_title_gst') : tr(lang, 'bill_title_normal'))}</div>
      ${d['sellerGstin'] != null ? '<div class="addr">GSTIN: ${_escHtml(d['sellerGstin'])}</div>' : ''}
      ${d['sellerAddress'] != null ? '<div class="addr">${_escHtml(d['sellerAddress'])}</div>' : ''}
    </div>
    <div class="body">
      <div class="meta-box">
        <div class="mrow"><span class="k">${_escHtml(tr(lang, 'bill_no'))}</span><span class="v">#${_escHtml(invoice['number'])}</span></div>
        <div class="mrow"><span class="k">DATE &amp; TIME</span><span class="v">${_escHtml(billDate)}${billTime.isNotEmpty ? ' · ${_escHtml(billTime)}' : ''}</span></div>
        <div class="mrow"><span class="k">BILLING MODE</span><span class="v">${_escHtml(d['mode'])}</span></div>
        <div class="mrow"><span class="k">${_escHtml(tr(lang, 'cashier'))}</span><span class="v">${_escHtml(d['cashier'])}</span></div>
        <div class="mrow"><span class="k">${_escHtml(tr(lang, 'customer'))}</span><span class="v">${_escHtml(customer?['name'] ?? tr(lang, 'walk_in'))}</span></div>
        ${customer?['phone'] != null ? '<div class="mrow"><span class="k">MOBILE</span><span class="v">${_escHtml(customer!['phone'])}</span></div>' : ''}
      </div>

      <table class="items">
        <thead>
          <tr>
            <th style="width:48%;">${_escHtml(tr(lang, 'col_item'))}</th>
            <th class="num" style="width:12%;">${_escHtml(tr(lang, 'col_qty'))}</th>
            <th class="num" style="width:20%;">${_escHtml(tr(lang, 'col_rate'))}</th>
            <th class="num" style="width:20%;">${_escHtml(tr(lang, 'col_amt'))}</th>
          </tr>
        </thead>
        <tbody>$itemRows</tbody>
      </table>

      <div class="count-bar">
        <span>${_escHtml(tr(lang, 'total_items'))}: <strong>${itemLines.length}</strong></span>
        <span>${_escHtml(tr(lang, 'total_qty'))}: <strong>$totalQty</strong></span>
      </div>

      <div class="totals">
        <div class="trow"><span>${_escHtml(tr(lang, 'subtotal'))}</span><span>&#8377;${rupees(d['subtotalPaise'])}</span></div>
        ${discountPaise > 0 ? '<div class="trow" style="color:#065f46;"><span>${_escHtml(tr(lang, 'discount'))}</span><span>-&#8377;${rupees(discountPaise)}</span></div>' : ''}
        ${isGst ? '<div class="trow"><span>Taxable Value</span><span>&#8377;${rupees(d['taxablePaise'])}</span></div>' : ''}
        ${d['tax'] == 'LOCAL' ? '<div class="trow"><span>CGST</span><span>&#8377;${rupees(d['cgstPaise'])}</span></div><div class="trow"><span>SGST</span><span>&#8377;${rupees(d['sgstPaise'])}</span></div>' : ''}
        ${d['tax'] == 'INTERSTATE' ? '<div class="trow"><span>IGST</span><span>&#8377;${rupees(d['igstPaise'])}</span></div>' : ''}
      </div>

      <div class="net-box">
        <span>${_escHtml(tr(lang, 'net_payable'))}</span>
        <span>&#8377;${rupees(totalPaise)}</span>
      </div>

      <div class="totals">
        <div class="trow"><span>${_escHtml(tr(lang, 'amount_paid'))}</span><span>&#8377;${rupees(paidPaise)}</span></div>
        <div class="trow" style="color:$statusFg;"><span>${_escHtml(tr(lang, 'balance_due'))}</span><span>&#8377;${rupees(duePaise)}</span></div>
      </div>

      ${payments.isNotEmpty ? '<div class="pays">${payments.map((p) => '<div class="trow" style="font-size:10.5px;color:#475569;"><span>Paid via ${_escHtml(p['method'])}</span><span>&#8377;${rupees(p['amountPaise'])}</span></div>').join()}</div>' : ''}

      <div class="status">${_escHtml(tr(lang, 'status_prefix'))}: ${_escHtml(statusLabel)}</div>
      ${discountPaise > 0 ? '<div class="save">YOU SAVED &#8377;${rupees(discountPaise)} ON THIS BILL</div>' : ''}

      <div class="foot">
        <div class="ty">${_escHtml(tr(lang, 'thank_you'))}</div>
        <div class="pol">${_escHtml(tr(lang, 'policy'))}</div>
      </div>
    </div>
  </div>
</div>
</body>
</html>
''';
}

class InvoiceScreen extends ConsumerStatefulWidget {
  const InvoiceScreen(this.invoice, {super.key});
  final Json invoice;
  @override
  ConsumerState<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends ConsumerState<InvoiceScreen> {
  late Json invoice = widget.invoice;
  AppLang billLang = AppLang.en; // Default bill language = English; user can toggle to GU/HI
  Map<String, String> localizedNames = {};

  Future<void> switchBillLang(AppLang next) async {
    setState(() => billLang = next);
    if (next == AppLang.en) return;
    final api = ref.read(apiProvider);
    final updated = Map<String, String>.from(localizedNames);
    for (final line in rows(invoice['details']['lines'])) {
      final pid = line['productId']?.toString();
      if (pid == null) continue;
      try {
        final p = await api.product(pid);
        updated[pid] = localizedProductName(line['name'].toString(), p.aliases, next);
      } catch (_) {}
    }
    if (mounted) setState(() => localizedNames = updated);
  }

  Json get localizedInvoice {
    if (billLang == AppLang.en || localizedNames.isEmpty) return invoice;
    final details = Map<String, dynamic>.from(invoice['details'] as Json);
    details['lines'] = [
      for (final l in rows(details['lines']))
        {
          ...l,
          if (localizedNames[l['productId']?.toString()] != null)
            'name': localizedNames[l['productId'].toString()]!,
        },
    ];
    return {...invoice, 'details': details};
  }

  Future<String?> _askPhone(String? existing, AppLang lang) async {
    final ctrl = TextEditingController(text: existing ?? '');
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          lang == AppLang.gu
              ? 'ગ્રાહકનો મોબાઇલ નંબર'
              : lang == AppLang.hi
              ? 'ग्राहक का मोबाइल नंबर'
              : 'Customer mobile number',
        ),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Mobile number',
            hintText: '9876543210',
            prefixText: '+91 ',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(lang, 'cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendWhatsAppBill() async {
    final target = localizedInvoice;
    final existingPhone = (target['details']?['customer']?['phone'])?.toString().trim();
    String? phone = existingPhone;
    if (phone == null || phone.isEmpty) {
      phone = await _askPhone(existingPhone, billLang);
      if (phone == null) return;
    }
    try {
      const channel = MethodChannel('yash_stores/invoices');
      await channel.invokeMethod('sendWhatsAppBill', {
        'html': invoiceHtml(target),
        'text': premiumBillMessage(target, billLang),
        'phone': phone,
        'fileName': 'Kamlesh_Stores_Bill_${target['number']}.png',
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open WhatsApp.')));
      }
    }
  }

  Future<void> _sendWhatsAppPdf() async {
    final target = localizedInvoice;
    final existingPhone = (target['details']?['customer']?['phone'])?.toString().trim();
    String? phone = existingPhone;
    if (phone == null || phone.isEmpty) {
      phone = await _askPhone(existingPhone, billLang);
      if (phone == null) return;
    }
    try {
      const channel = MethodChannel('yash_stores/invoices');
      await channel.invokeMethod('sendWhatsAppPdf', {
        'html': invoiceHtml(target),
        'text': premiumBillMessage(target, billLang),
        'phone': phone,
        'fileName': 'Kamlesh_Stores_Bill_${target['number']}.pdf',
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open WhatsApp.')));
      }
    }
  }

  Future<void> _sendWhatsAppText() async {
    final target = localizedInvoice;
    final existingPhone = (target['details']?['customer']?['phone'])?.toString().trim();
    String? phone = existingPhone;
    if (phone == null || phone.isEmpty) {
      phone = await _askPhone(existingPhone, billLang);
      if (phone == null) return;
    }
    try {
      const channel = MethodChannel('yash_stores/invoices');
      await channel.invokeMethod('sendWhatsAppText', {
        'phone': phone,
        'text': premiumBillMessage(target, billLang),
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open WhatsApp.')));
      }
    }
  }

  Future<void> _sendSms() async {
    final target = localizedInvoice;
    final existingPhone = (target['details']?['customer']?['phone'])?.toString().trim();
    String? phone = existingPhone;
    if (phone == null || phone.isEmpty) {
      phone = await _askPhone(existingPhone, billLang);
      if (phone == null) return;
    }
    try {
      const channel = MethodChannel('yash_stores/invoices');
      await channel.invokeMethod('sendSms', {
        'phone': phone,
        'text': premiumBillMessage(target, billLang).replaceAll('*', ''),
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open SMS app.')));
      }
    }
  }

  Future<void> send(String action) async {
    final target = localizedInvoice;
    try {
      const channel = MethodChannel('yash_stores/invoices');
      switch (action) {
        case 'printReceipt':
          await channel.invokeMethod('printThermal', receiptHtml(target, lang: billLang));
        case 'printA4':
          await channel.invokeMethod('printHtml', invoiceHtml(target));
        case 'printThermal':
          await channel.invokeMethod('printThermal', thermalInvoiceHtml(target));
        case 'shareReceiptPdf':
          await channel.invokeMethod('sharePdfThermal', receiptHtml(target, lang: billLang));
        case 'shareA4Pdf':
          await channel.invokeMethod('sharePdfA4', invoiceHtml(target));
        case 'shareThermalPdf':
          await channel.invokeMethod('sharePdfThermal', thermalInvoiceHtml(target));
        case 'shareReceiptImage':
          await channel.invokeMethod('shareThermalImage', receiptHtml(target, lang: billLang));
        case 'shareA4Image':
          await channel.invokeMethod('shareImage', invoiceHtml(target));
        case 'shareThermalImage':
          await channel.invokeMethod('shareThermalImage', thermalInvoiceHtml(target));
        case 'shareText':
          await channel.invokeMethod('share', invoiceText(target));
        default:
          await channel.invokeMethod('printThermal', receiptHtml(target, lang: billLang));
      }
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
    final lang = ref.watch(langProvider);
    final cancelled = invoice['status'] == 'CANCELLED';
    return Scaffold(
      appBar: AppBar(
        title: Text("${tr(lang, 'bill_no')} #${invoice['number']}"),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Print or save PDF',
            icon: const Icon(Icons.print_outlined),
            onSelected: send,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'printReceipt', child: Text('Print Receipt (Exact Same Format)')),
              PopupMenuItem(value: 'printA4', child: Text('Print A4 Colorful Bill (PDF)')),
              PopupMenuItem(value: 'printThermal', child: Text('Print Shop Slip (80mm PDF)')),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: 'Share invoice',
            icon: const Icon(Icons.share_outlined),
            onSelected: send,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'shareReceiptPdf', child: Text('Share Receipt PDF (Same Format)')),
              PopupMenuItem(value: 'shareA4Pdf', child: Text('Share A4 Bill PDF')),
              PopupMenuItem(value: 'shareThermalPdf', child: Text('Share Shop Slip PDF (80mm)')),
              PopupMenuItem(value: 'shareText', child: Text('Share as Text')),
            ],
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
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SegmentedButton<AppLang>(
              segments: [
                for (final l in AppLang.values)
                  ButtonSegment(value: l, label: Text(l.nativeName)),
              ],
              selected: {billLang},
              onSelectionChanged: (v) => switchBillLang(v.first),
            ),
          ),
          Text(localDate(invoice['createdAt'])),
          const SizedBox(height: 12),
          InvoiceBody(localizedInvoice['details'], invoiceMeta: localizedInvoice, lang: billLang),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
              foregroundColor: Colors.white,
            ),
            onPressed: _sendWhatsAppBill,
            icon: const Icon(Icons.send_outlined),
            label: Text(
              billLang == AppLang.gu
                  ? 'WhatsApp પર રંગીન બિલ + મેસેજ મોકલો'
                  : billLang == AppLang.hi
                  ? 'WhatsApp पर रंगीन बिल + मैसेज भेजें'
                  : 'Send Bill Image + Msg on WhatsApp',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sendWhatsAppPdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('A4 PDF'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sendWhatsAppText,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Text'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sendSms,
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('SMS'),
                ),
              ),
            ],
          ),
          const Divider(height: 28),
          for (final r in rows(invoice['payments']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text("${r['method']}  ·  ₹${rupees(r['amountPaise'])}"),
              subtitle: Text(localDate(r['createdAt'])),
            ),
          Text(
            cancelled
                ? tr(lang, 'cancelled')
                : invoice['duePaise'] == 0
                ? tr(lang, 'paid_in_full')
                : "${tr(lang, 'balance_due')} ₹${rupees(invoice['duePaise'])}",
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          if (!cancelled && invoice['duePaise'] > 0 && user?.role != 'VIEWER')
            FilledButton(onPressed: collect, child: Text(tr(lang, 'collect_payment'))),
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
  Widget build(BuildContext context) {
    final amt = paise(value) ?? 0;
    return AlertDialog(
      scrollable: true,
      title: const Text('Collect payment'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            initialValue: value,
            onChanged: (v) => setState(() => value = v),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Received', prefixText: '₹ '),
          ),
          const SizedBox(height: 16),
          PaymentField(method, changed: (v) => setState(() => method = v)),
          if (method == 'UPI' && amt > 0 && amt <= widget.invoice['duePaise']) ...[
            const SizedBox(height: 12),
            UpiQrCard(amountPaise: amt, note: "Invoice #${widget.invoice['number']}"),
          ],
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
}
