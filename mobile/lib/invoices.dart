import 'bill_language.dart';
import 'bill_recipient.dart';
import 'brand.dart';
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

// Keep input fields machine-readable. Only display amounts use Indian grouping.
String _displayAmount(String paise) {
  final negative = paise.startsWith('-');
  final digits = (negative ? paise.substring(1) : paise).padLeft(3, '0');
  final whole = digits.substring(0, digits.length - 2);
  final output = StringBuffer(negative ? '-' : '');
  for (var i = 0; i < whole.length; i++) {
    final left = whole.length - i;
    if (i > 0 && left >= 3 && left.isOdd) output.write(',');
    output.write(whole[i]);
  }
  return '$output.${digits.substring(digits.length - 2)}';
}

String _billAmount(int value) => _displayAmount(value.toString());
String moneyTotal(String raw) => '₹${_displayAmount(raw)}';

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
  void reload() => setState(() {
    data = ref.read(apiProvider).customers();
  });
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
                      (c) => [
                        c['name'],
                        c['code'],
                        c['ownerName'],
                        c['phone'],
                        c['address'],
                      ].whereType<Object>().join(' ').toLowerCase().contains(q),
                    )
                    .toList();
                if (filtered.isEmpty) return Center(child: Text(tr(lang, 'no_customers')));
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 100),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final c = filtered[i];
                    final details = [
                      if ((c['ownerName'] ?? '').toString().trim().isNotEmpty)
                        c['ownerName'].toString().trim(),
                      if ((c['phone'] ?? '').toString().trim().isNotEmpty)
                        c['phone'].toString().trim(),
                      if ((c['address'] ?? '').toString().trim().isNotEmpty)
                        c['address'].toString().trim(),
                      c['code'].toString(),
                    ];
                    return RecordTile(
                      icon: Icons.storefront_rounded,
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
    final prefix = name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '').padRight(3, 'C');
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
            decoration: const InputDecoration(
              labelText: 'Credit limit (0 = no limit)',
              prefixText: '₹ ',
            ),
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
  void reload() => setState(() {
    ledger = ref.read(apiProvider).customerLedger(customer['id']);
  });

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
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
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
                  subtitle: Text(
                    [customer['code'], ?customer['ownerName'], ?customer['phone']].join(' · '),
                  ),
                  trailing: Text(
                    moneyTotal(data['balancePaise']),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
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
                    e['debitPaise'] > 0
                        ? "+₹${rupees(e['debitPaise'])}"
                        : "-₹${rupees(e['creditPaise'])}",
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
  void reload() => setState(() {
    data = load();
  });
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
                    child: Text(
                      widget.outstanding ? tr(lang, 'no_outstanding') : tr(lang, 'no_invoices'),
                    ),
                  );
                return ListView(
                  children: [
                    if (snapshot.data!.length == 100)
                      const ListTile(title: Text('Latest 100 invoices')),
                    for (final invoice in snapshot.data!)
                      RecordTile(
                        icon: Icons.receipt_long_rounded,
                        title: Text(
                          "#${invoice['number']}  ·  ${invoice['details']['customer']?['name'] ?? tr(lang, 'walk_in')}${invoice['status'] == 'CANCELLED' ? '  (${tr(lang, 'cancelled')})' : ''}",
                        ),
                        subtitle: Text(
                          "${localDate(invoice['createdAt'])}\n${invoice['details']['cashier']}",
                        ),
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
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

String invoiceText(Json invoice, {AppLang lang = AppLang.en}) {
  final b = BillLanguage(lang);
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final lines = rows(d['lines']);
  final total = invoice['totalPaise'] as int;
  final due = invoice['duePaise'] as int;
  final divider = '─' * 22;
  return [
    b.brand,
    b.title(d),
    if (d['sellerGstin'] != null) "${b.t('gstin_code')}  ${d['sellerGstin']}",
    if (d['sellerAddress'] != null) d['sellerAddress'].toString(),
    divider,
    "${b.t('bill_no')} #${invoice['number']}  ·  ${localDate(invoice['createdAt'])}",
    "${b.t('cashier')}  ${d['cashier']}  ·  ${b.mode(d['mode'])}",
    "${b.t('customer')}  ${customer?['name'] ?? b.t('walk_in')}",
    if (customer?['phone'] != null) "${b.t('phone_label')}  ${customer!['phone']}",
    if (customer?['address'] != null) "${b.t('address')}  ${customer!['address']}",
    if (customer?['gstin'] != null) "${b.t('buyer_gstin')}  ${customer!['gstin']}",
    divider,
    for (final entry in lines.asMap().entries) ...[
      "${entry.key + 1}. ${b.product(entry.value)}",
      "   1 ${b.unit(entry.value['unit'])}  ₹${_billAmount(entry.value['pricePaise'])} × ${entry.value['quantity']} = ₹${_billAmount(entry.value['amountPaise'])}",
      if (entry.value['hsn'] != null) _taxLine(entry.value, b),
    ],
    divider,
    "${b.t('total_items')}  ${lines.length}  ·  ${b.t('total_qty')}  ${lines.fold<int>(0, (n, l) => n + (l['quantity'] as int))}",
    ..._summaryText(d, b),
    "${b.t('net_payable')}  ₹${_billAmount(total)}",
    divider,
    for (final p in rows(invoice['payments']))
      "${b.payment(p['method'])}  ₹${_billAmount(p['amountPaise'])}",
    "${b.t('amount_paid')}  ₹${_billAmount(total - due)}",
    "${b.t('balance_due')}  ₹${_billAmount(due)}",
    "${b.t('status_prefix')}  ${b.status(invoice)}",
    divider,
    b.t('thank_you'),
    b.t('policy'),
  ].join('\n');
}

String _taxLine(Json line, BillLanguage b) =>
    "${b.t('hsn_code')} ${line['hsn']}  ·  ${b.t('gst_code')} ${rupees(line['bps'])}%";

List<String> _summaryText(Json d, BillLanguage b) => [
  "${b.t('subtotal')}  ₹${_billAmount(d['subtotalPaise'])}",
  if ((d['discountPaise'] ?? 0) > 0) "${b.t('discount')}  -₹${_billAmount(d['discountPaise'])}",
  if (d['tax'] != 'NORMAL') "${b.t('taxable')}  ₹${_billAmount(d['taxablePaise'])}",
  if (d['tax'] == 'LOCAL') ...[
    "${b.t('cgst_label')}  ₹${_billAmount(d['cgstPaise'])}",
    "${b.t('sgst_label')}  ₹${_billAmount(d['sgstPaise'])}",
  ],
  if (d['tax'] == 'INTERSTATE') "${b.t('igst_label')}  ₹${_billAmount(d['igstPaise'])}",
];

String shortBillMessage(Json invoice, AppLang lang) {
  if (invoice['status'] == 'CANCELLED') {
    return "${tr(lang, 'app_name')} · ${tr(lang, 'bill_no')} #${invoice['number']} · ${tr(lang, 'cancelled')}";
  }
  return tr(lang, 'thank_you');
}

String premiumBillMessage(Json invoice, AppLang lang) {
  final b = BillLanguage(lang);
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final itemLines = rows(d['lines']);
  final totalPaise = (invoice['totalPaise'] as int?) ?? 0;
  final duePaise = (invoice['duePaise'] as int?) ?? 0;
  final paidPaise = totalPaise - duePaise;
  final billDate = localDate(invoice['createdAt']).split('   ').first;
  final custName = customer?['name']?.toString() ?? tr(lang, 'walk_in');
  final statusText = b.status(invoice);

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
              final name = b.product(l);
              return '▫️ *${e.key + 1}. $name*\n'
                  '     1 ${b.unit(l['unit'])}  ₹${_billAmount(l['pricePaise'])} × ${l['quantity']} = *₹${_billAmount(l['amountPaise'])}*';
            })
            .join('\n\n');
  final footer = switch (lang) {
    AppLang.gu =>
      'કોઈ પણ પૂછપરછ અથવા નવા ઓર્ડર માટે અમને મેસેજ કરો. ફરી પધારજો! 🙏\n'
          '— *ટીમ કમલેશ સ્ટોર્સ*',
    AppLang.hi =>
      'किसी भी सहायता या नए ऑर्डर के लिए संपर्क करें। फिर पधारें! 🙏\n'
          '— *टीम कमलेश स्टोर्स*',
    AppLang.en =>
      'For any assistance or repeat orders, feel free to reply here. Visit again! 🙏\n'
          '— *Team Kamlesh Stores*',
  };

  return [
    header,
    '',
    '━━━━━━━━━━━━━━━━━━━━',
    '🧾 *${tr(lang, 'bill_no')}:* #${invoice['number']}  |  📅 $billDate',
    '👤 *${tr(lang, 'customer')}:* $custName',
    if (d['sellerGstin'] != null) '🏢 ${b.t('gstin_code')}: ${d['sellerGstin']}',
    '━━━━━━━━━━━━━━━━━━━━',
    itemsBlock,
    '━━━━━━━━━━━━━━━━━━━━',
    ..._summaryText(d, b),
    '*💰 ${tr(lang, 'net_payable')}: ₹${_billAmount(totalPaise)}*',
    '${tr(lang, 'amount_paid')}: ₹${_billAmount(paidPaise)}',
    if (duePaise > 0) '⚠️ *${tr(lang, 'balance_due')}: ₹${_billAmount(duePaise)}*',
    '✅ *${tr(lang, 'status_prefix')}:* $statusText',
    '━━━━━━━━━━━━━━━━━━━━',
    footer,
  ].join('\n');
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow(this.label, this.value, {this.bold = false, this.color, this.size = 13});
  final String label, value;
  final bool bold;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: size,
      color: color ?? ink,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: style.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class InvoiceBody extends StatelessWidget {
  const InvoiceBody(this.data, {super.key, this.invoiceMeta, this.lang = AppLang.en});
  final Json data;
  final Json? invoiceMeta;
  final AppLang lang;

  @override
  Widget build(BuildContext context) {
    final b = BillLanguage(lang);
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
    final tone = isCancelled
        ? const Color(0xffA52739)
        : (duePaise ?? 0) > 0
        ? const Color(0xff8B5013)
        : jade;
    const rule = Divider(height: 24, color: Color(0xffE2E8F0));
    const note = TextStyle(fontSize: 12, color: Color(0xff475569), height: 1.5);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xffCBD5E1)),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(bottom: BorderSide(color: Color(0xFF1E293B), width: 2)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const StoreMark(size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(lang, 'app_name'),
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                              letterSpacing: -.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr(
                              lang,
                              data['tax'] == 'NORMAL' ? 'bill_title_normal' : 'bill_title_gst',
                            ),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF475569),
                              letterSpacing: .8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (data['sellerGstin'] != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    "${b.t('gstin_code')}  ${data['sellerGstin']}",
                    style: note.copyWith(color: const Color(0xFF334155), fontWeight: FontWeight.w600),
                  ),
                ],
                if (data['sellerAddress'] != null)
                  Text(
                    data['sellerAddress'].toString(),
                    style: note.copyWith(color: const Color(0xFF64748B)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (billNo != null || createdAt != null)
                  _ReceiptRow(
                    "${tr(lang, 'bill_no')} #$billNo",
                    createdAt == null ? '' : localDate(createdAt),
                    size: 12,
                  ),
                _ReceiptRow(
                  "${tr(lang, 'cashier')} · ${data['cashier']}",
                  b.mode(data['mode']),
                  size: 12,
                ),
                rule,
                Text(tr(lang, 'customer'), style: note),
                Text(
                  customer?['name'] ?? tr(lang, 'walk_in'),
                  style: const TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w700),
                ),
                if (customer?['phone'] != null) Text(customer!['phone'], style: note),
                if (customer?['address'] != null) Text(customer!['address'], style: note),
                if (customer?['gstin'] != null)
                  Text("${b.t('buyer_gstin')}  ${customer!['gstin']}", style: note),
                rule,
                _ReceiptRow(
                  "${tr(lang, 'total_items')} · ${itemLines.length}",
                  "${tr(lang, 'total_qty')} · $totalQty",
                  size: 12,
                  color: jade,
                ),
                for (final line in itemLines) ...[
                  const SizedBox(height: 6),
                  _ReceiptRow(
                    b.product(line),
                    "₹${_billAmount(line['amountPaise'])}",
                    bold: true,
                    size: 14,
                  ),
                  Text(
                    "1 ${b.unit(line['unit'])}  ₹${_billAmount(line['pricePaise'])} × ${line['quantity']} = ₹${_billAmount(line['amountPaise'])}",
                    style: note,
                  ),
                  if (line['hsn'] != null) Text(_taxLine(line, b), style: note),
                ],
                rule,
                _ReceiptRow(tr(lang, 'subtotal'), "₹${_billAmount(data['subtotalPaise'])}"),
                if (discount > 0)
                  _ReceiptRow(tr(lang, 'discount'), "-₹${_billAmount(discount)}", color: jade),
                if (data['tax'] != 'NORMAL')
                  _ReceiptRow(b.t('taxable'), "₹${_billAmount(data['taxablePaise'])}"),
                if (data['tax'] == 'LOCAL') ...[
                  _ReceiptRow(b.t('cgst_label'), "₹${_billAmount(data['cgstPaise'])}"),
                  _ReceiptRow(b.t('sgst_label'), "₹${_billAmount(data['sgstPaise'])}"),
                ],
                if (data['tax'] == 'INTERSTATE')
                  _ReceiptRow(b.t('igst_label'), "₹${_billAmount(data['igstPaise'])}"),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                  decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(12)),
                  child: _ReceiptRow(
                    tr(lang, 'net_payable'),
                    '₹${_billAmount(totalPaise)}',
                    bold: true,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
                if (paidPaise != null && duePaise != null) ...[
                  const SizedBox(height: 10),
                  _ReceiptRow(tr(lang, 'amount_paid'), '₹${_billAmount(paidPaise)}'),
                  _ReceiptRow(
                    tr(lang, 'balance_due'),
                    '₹${_billAmount(duePaise)}',
                    bold: true,
                    color: tone,
                  ),
                  if (statusLabel != null)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tone.withValues(alpha: .09),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        statusLabel,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: tone, fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                ],
                rule,
                Text(
                  tr(lang, 'thank_you'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: jade),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(lang, 'policy'),
                  textAlign: TextAlign.center,
                  style: note.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _billMark =
    '<svg viewBox="0 0 86 86" width="54" height="54" xmlns="http://www.w3.org/2000/svg"><path fill="#F8D58E" d="M19 19L32 13L32 65L19 71Z"/><path fill="#FFDF9B" d="M36 33L54 14L70 14L42 44L36 50Z"/><path fill="#E5AB52" d="M45 45L71 71L53 71L36 53Z"/><path fill="#7CD9C2" d="M55 42L63 34L71 42L63 50Z"/></svg>';

String _escHtml(Object? raw) => (raw ?? '')
    .toString()
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String invoiceHtml(Json invoice, {AppLang lang = AppLang.en}) {
  final b = BillLanguage(lang);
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
  final payStatus = b.status(invoice);
  final payMethods = payments.isEmpty
      ? b.payment('CREDIT')
      : payments.map((p) => b.payment(p['method'])).toSet().join(' / ');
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
        <td><strong>${_escHtml(b.product(l))}</strong><br/><span class="muted">1 ${_escHtml(b.unit(l['unit']))} · ₹${_billAmount(l['pricePaise'])} × ${_escHtml(l['quantity'])} = ₹${_billAmount(l['amountPaise'])}${l['hsn'] != null ? ' · ${b.t('hsn_code')} ${_escHtml(l['hsn'])} (${rupees(l['bps'])}%)' : ''}</span></td>
        <td class="r">${_escHtml(l['quantity'])}</td>
        <td class="r">${_billAmount(l['pricePaise'])}</td>
        <td class="r"><strong>${_billAmount(l['amountPaise'])}</strong></td>
      </tr>
    ''');
  }

  final gstTable = isGst
      ? '''
      <div class="section-title">${b.t('tax_split')}</div>
      <table class="grid">
        <thead>
          <tr>
            <th>${b.t('tax_summary')}</th>
            <th class="r">${b.t('taxable')}</th>
            <th class="r">${b.t('cgst_label')}</th>
            <th class="r">${b.t('sgst_label')}</th>
            <th class="r">${b.t('igst_label')}</th>
            <th class="r">${b.t('total_tax')}</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>${_escHtml(b.t(d['tax'] == 'LOCAL' ? 'tax_local' : 'tax_interstate'))}</td>
            <td class="r">${_billAmount(d['taxablePaise'])}</td>
            <td class="r">${_billAmount(d['cgstPaise'] ?? 0)}</td>
            <td class="r">${_billAmount(d['sgstPaise'] ?? 0)}</td>
            <td class="r">${_billAmount(d['igstPaise'] ?? 0)}</td>
            <td class="r"><strong>${_billAmount(d['taxPaise'] ?? 0)}</strong></td>
          </tr>
        </tbody>
      </table>
      '''
      : '';

  final paymentList = payments.isEmpty
      ? '<div class="muted">${b.t('no_payment')}</div>'
      : payments
            .map(
              (p) =>
                  '<div class="pay-row"><span>${_escHtml(b.payment(p['method']))} (${_escHtml(localDate(p['createdAt']).split('   ').first)})</span><strong>₹${_billAmount(p['amountPaise'])}</strong></div>',
            )
            .join();

  return '''
<!DOCTYPE html>
<html lang="${lang.code}">
<head>
<meta charset="UTF-8"/>
<style>
  @page { size: A4; margin: 10mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  body { margin:0; color:#0F172A; font:13px/1.45 Arial, sans-serif; font-variant-numeric:tabular-nums; overflow-wrap:anywhere; background:#FFFFFF }
  .sheet { border:1px solid #CBD5E1; border-radius:4px; }
  .header, .meta, .summary-wrap, .boxes, .footer { display:table; width:100%; table-layout:fixed; }
  .header { background:#F8FAFC; color:#0F172A; border-bottom:2.5px solid #1E293B; padding:20px 22px; }
  .header>div,.meta>div,.summary-left,.summary-right,.box-cell,.footer>div {display:table-cell;vertical-align:top}
  .header>div {vertical-align:middle}
  .brand-box { width:68px; }
  .store-title { font-weight:800;font-size:24px;letter-spacing:-.5px;color:#0F172A; }
  .muted {font-size:11px;color:#475569}
  .header .muted {color:#64748B}
  .right-box {width:30%;text-align:right}
  .inv-badge,.section-title {font-size:10.5px;font-weight:bold;letter-spacing:1.3px;color:#334155}
  .inv-no {font-size:20px;font-weight:800;color:#0F172A}
  .meta {padding:16px 22px; background:#FFFFFF; border-bottom:1px solid #E2E8F0}
  .meta>div {width:50%;padding-right:10px}
  .meta>div+div {border-left:1px solid #E2E8F0;padding-left:20px}
  .kv {font-size:12px;padding:2px 0;color:#1E293B}
  .kv b {font-size:10px;letter-spacing:.3px;color:#64748B}
  table.grid {border-collapse:collapse;width:100%;table-layout:fixed;}
  .grid th {text-align:left;font-size:10px;letter-spacing:.5px;color:#FFFFFF;background:#1E293B;text-transform:uppercase}
  .grid th,.grid td {padding:10px 8px;border-bottom:1px solid #E2E8F0}
  .grid tbody tr:nth-child(even) {background:#F8FAFC}
  .grid .c {text-align:center} .grid .r {text-align:right}
  .grid td {font-size:12px;vertical-align:top;color:#0F172A}
  .grid td.r {font-size:12.5px}
  tr, .summary-wrap, .boxes, .footer, .pay-row, .terms { break-inside:avoid; page-break-inside:avoid; }
  .summary-wrap {padding:16px 22px}
  .summary-left {width:53%;padding-right:18px}
  .sum-row,.pay-row,.payable {display:table;width:100%;font-size:12px;padding:4px 0}
  .sum-row span,.pay-row span,.pay-row strong,.payable span {display:table-cell}
  .sum-row span:last-child,.pay-row strong,.payable span:last-child {text-align:right;font-weight:700}
  .payable {margin-top:8px;background:#0F172A;color:#FFFFFF;border-radius:6px;padding:10px 12px;font-weight:bold}
  .payable span:last-child {color:#FFFFFF;font-size:16px}
  .section-title {color:#334155;padding:0 22px 8px}
  .boxes {padding:6px 22px 18px}
  .box-cell {vertical-align:middle;width:50%}
  .dash-box {background:#F8FAFC;border:1px solid #E2E8F0;border-radius:8px;padding:12px 14px}
  .box-cell:first-child {padding-right:12px}
  .status-paid {background:#ECFDF5;border-color:#A7F3D0;color:#065F46}
  .status-due {background:#FEF2F2;border-color:#FECACA;color:#991B1B}
  .footer {border-top:1px solid #E2E8F0;padding:12px 22px;font-size:11px;color:#334155}
  .footer>div:last-child {text-align:right}
  .terms,.thanks {text-align:center;font-size:10px;color:#64748B;padding:0 15px 8px}
  .thanks {font-weight:700;color:#1E293B;padding-bottom:16px;letter-spacing:.6px}
  html[lang="gu"] body,html[lang="hi"] body{font-family:"Noto Sans Gujarati","Noto Sans Devanagari","Nirmala UI",sans-serif;line-height:1.55}
  html:not([lang="en"]) body *{letter-spacing:normal;text-transform:none}
  html:not([lang="en"]) th{line-height:1.55;white-space:normal}
  tr,.totals,.status,.net-box {break-inside:avoid}
</style>
</head>
<body>
<div class="sheet">
  <div class="header">
    <div class="brand-box">
      $_billMark
    </div>
    <div class="center-box">
      <div class="store-title">${b.brand}</div>
      <div class="muted">${_escHtml(d['sellerAddress'] ?? b.t('store_type'))}</div>
      ${d['sellerGstin'] != null ? '<div class="muted"><strong>${b.t('gstin_code')}:</strong> ${_escHtml(d['sellerGstin'])}</div>' : ''}
    </div>
    <div class="right-box">
      <div class="inv-badge">${b.title(d)}</div>
      <div class="inv-no">${b.t('invoice')} #${_escHtml(invoice['number'])}</div>
      <div class="muted">${_escHtml(b.mode(d['mode']))}</div>
    </div>
  </div>

  <div class="meta">
    <div>
      <div class="kv"><b>${b.t('bill_no')}:</b> #${_escHtml(invoice['number'])}</div>
      <div class="kv"><b>${b.t('invoice_date')}:</b> ${_escHtml(invDate)} ${invTime.isNotEmpty ? _escHtml(invTime) : ''}</div>
      <div class="kv"><b>${b.t('payment_method')}:</b> ${_escHtml(payMethods)}</div>
      <div class="kv"><b>${b.t('total_items')}:</b> ${itemLines.length} &nbsp;&nbsp; <b>${b.t('total_qty')}:</b> $totalQty</div>
      <div class="kv"><b>${b.t('cashier')}:</b> ${_escHtml(d['cashier'])}</div>
    </div>
    <div>
      <div class="kv"><b>${b.t('customer')}:</b> ${_escHtml(customer?['name'] ?? b.t('walk_in'))}</div>
      ${customer?['phone'] != null ? '<div class="kv"><b>${b.t('phone_label')}:</b> ${_escHtml(customer!['phone'])}</div>' : ''}

      ${customer?['address'] != null ? '<div class="kv"><b>${b.t('address')}:</b> ${_escHtml(customer!['address'])}</div>' : ''}
      ${customer?['gstin'] != null ? '<div class="kv"><b>${b.t('buyer_gstin')}:</b> ${_escHtml(customer!['gstin'])}</div>' : ''}
    </div>
  </div>

  <table class="grid">
    <thead>
      <tr>
        <th class="c" style="width:7%">${b.t('serial')}</th>
        <th class="c" style="width:12%">${b.t('hsn_code')}</th>
        <th style="width:45%">${b.t('col_item')}</th>
        <th class="r" style="width:8%">${b.t('col_qty')}</th>
        <th class="r" style="width:14%">${b.t('col_rate')}</th>
        <th class="r" style="width:14%">${b.t('col_amt')}</th>
      </tr>
    </thead>
    <tbody>
      ${itemRows.toString()}
    </tbody>
  </table>

  <div class="summary-wrap">
    <div class="summary-left">
      <div class="muted" style="margin-bottom:4px"><strong>${b.t('payment_receipts')}</strong></div>
      $paymentList
    </div>
    <div class="summary-right">
      <div class="sum-row"><span>${b.t('subtotal')}</span><span>₹${_billAmount(d['subtotalPaise'])}</span></div>
      ${discountPaise > 0 ? '<div class="sum-row" style="color:#006B5F"><span>${b.t('discount')}</span><span>-₹${_billAmount(discountPaise)}</span></div>' : ''}
      ${isGst ? '<div class="sum-row"><span>${b.t('taxable')}</span><span>₹${_billAmount(d['taxablePaise'])}</span></div>' : ''}
      ${d['tax'] == 'LOCAL' ? '<div class="sum-row"><span>${b.t('cgst_label')}</span><span>₹${_billAmount(d['cgstPaise'])}</span></div><div class="sum-row"><span>${b.t('sgst_label')}</span><span>₹${_billAmount(d['sgstPaise'])}</span></div>' : ''}
      ${d['tax'] == 'INTERSTATE' ? '<div class="sum-row"><span>${b.t('igst_label')}</span><span>₹${_billAmount(d['igstPaise'])}</span></div>' : ''}
      <div class="payable"><span>${b.t('invoice_total')}</span><span>₹${_billAmount(totalPaise)}</span></div>
    </div>
  </div>

  $gstTable

  <div class="boxes">
    <div class="box-cell">
      <div class="dash-box">
        <div class="pay-row"><span>${b.t('subtotal')}:</span><strong>₹${_billAmount(d['subtotalPaise'])}</strong></div>
        <div class="pay-row" style="color:#006B5F"><span>${b.t('savings')}:</span><strong>₹${_billAmount(discountPaise)}</strong></div>
      </div>
    </div>
    <div class="box-cell">
      <div class="dash-box ${isCancelled || duePaise > 0 ? 'status-due' : 'status-paid'}">
        <div style="text-align:center;font-weight:bold;font-size:12px;margin-bottom:4px">$payStatus</div>
        <div class="pay-row"><span>${b.t('amount_paid')}:</span><strong>₹${_billAmount(paidPaise)}</strong></div>
        <div class="pay-row"><span>${b.t('balance_due')}:</span><strong>₹${_billAmount(duePaise)}</strong></div>
      </div>
    </div>
  </div>

  <div class="footer">
    <div><strong>${b.brand}</strong>${d['sellerGstin'] != null ? ' &nbsp;|&nbsp; ${b.t('gstin_code')}: ${_escHtml(d['sellerGstin'])}' : ''}</div>
    <div>${b.t('invoice')} #${_escHtml(invoice['number'])}</div>
  </div>
  <div class="terms">
    ${b.t('policy')} ${b.t('terms')}
  </div>
  <div class="thanks">${b.t('thank_you')}</div>
</div>
</body>
</html>
''';
}

String thermalInvoiceHtml(Json invoice, {AppLang lang = AppLang.en}) {
  final b = BillLanguage(lang);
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
  final payStatus = b.status(invoice);
  final itemRows = itemLines.asMap().entries.map((e) {
    final l = e.value;
    return '''
        <tr>
          <td class="item">${e.key + 1}. <strong>${_escHtml(b.product(l))}</strong><br/><span class="muted">1 ${_escHtml(b.unit(l['unit']))} · ₹${_billAmount(l['pricePaise'])} × ${_escHtml(l['quantity'])} = ₹${_billAmount(l['amountPaise'])}${l['hsn'] != null ? ' · ${b.t('hsn_code')} ${_escHtml(l['hsn'])}' : ''}</span></td>
          <td class="r">${_escHtml(l['quantity'])}</td>
          <td class="r">${_billAmount(l['pricePaise'])}</td>
          <td class="r"><strong>${_billAmount(l['amountPaise'])}</strong></td>
        </tr>''';
  }).join();
  return '''
<!DOCTYPE html>
<html lang="${lang.code}">
<head>
<meta charset="UTF-8"/>
<style>
  @page { size: 80mm auto; margin: 3mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
  body { margin: 0; font-family: Arial, sans-serif; font-size: 11px; color: #111; background: #fff; }
  tr,.net,.badge {break-inside:avoid} td{overflow-wrap:anywhere} .slip { border: 1px solid #CBD5E1; padding: 10px; max-width: 78mm; margin: 0 auto; background: #fff; }
  .top { background: #F8FAFC; color: #0F172A; text-align: center; padding: 10px 6px; border-bottom: 2px solid #1E293B; }
  .top svg {width:32px;height:32px} .top h1 { margin: 4px 0 0; font-size: 16px; letter-spacing: 0.5px; font-weight: 800; color: #0F172A; }
  .top div { font-size: 9.5px; margin-top: 2px; color: #475569; }
  .meta { padding: 6px 2px; border-bottom: 1px dashed #94A3B8; font-size: 10px; line-height: 1.45; color: #1E293B; }
  table { width: 100%; border-collapse: collapse; margin-top: 6px; }
  th { background: #1E293B; color: #FFFFFF; padding: 5px 4px; font-size: 9px; text-align: left; letter-spacing: .3px; }
  td { border-bottom: 1px dotted #CBD5E1; padding: 5px 3px; vertical-align: top; font-size: 10px; color: #0F172A; }
  .r { text-align: right; white-space: nowrap; }
  .muted { color: #64748B; font-size: 8.5px; }
  .row { display: table; width: 100%; padding: 2px 2px; font-size: 10.5px; color: #1E293B; }
  .row span { display: table-cell; }
  .row span:last-child { text-align: right; }
  .net { background: #0F172A; color: #FFFFFF; padding: 7px 6px; margin: 6px 0; font-weight: bold; font-size: 13px; border-radius: 4px; }
  .badge { text-align: center; font-weight: bold; padding: 5px; border-radius: 4px; margin-top: 6px; font-size: 10px; border: 1px solid ${isCancelled || duePaise > 0 ? '#FECACA' : '#A7F3D0'}; color: ${isCancelled || duePaise > 0 ? '#991B1B' : '#065F46'}; background: ${isCancelled || duePaise > 0 ? '#FEF2F2' : '#ECFDF5'}; }
  .save { text-align: center; font-weight: bold; color: #065F46; background: #ECFDF5; padding: 4px; margin-top: 6px; font-size: 10px; border-radius: 4px; }
  .foot { text-align: center; font-size: 9.5px; margin-top: 8px; padding-top: 6px; border-top: 1px dashed #94A3B8; color: #475569; }
  html[lang="gu"] body,html[lang="hi"] body{font-family:"Noto Sans Gujarati","Noto Sans Devanagari","Nirmala UI",sans-serif;line-height:1.55}
  html:not([lang="en"]) body *{letter-spacing:normal;text-transform:none}
  html:not([lang="en"]) th{line-height:1.55;white-space:normal}
  tr,.totals,.status,.net-box {break-inside:avoid}
</style>
</head>
<body>
<div class="slip">
  <div class="top">
    $_billMark<h1>${b.brand}</h1>
    <div>${b.title(d)} · ${_escHtml(b.mode(d['mode']))}</div>
    ${d['sellerGstin'] != null ? '<div>${b.t('gstin_code')}: ${_escHtml(d['sellerGstin'])}</div>' : ''}
  </div>
  <div class="meta">
    ${d['sellerAddress'] != null ? '<div>${_escHtml(d['sellerAddress'])}</div>' : ''}
    ${customer?['gstin'] != null ? '<div>${b.t('buyer_gstin')}  ${_escHtml(customer!['gstin'])}</div>' : ''}
    <div><strong>${b.t('bill_no')}:</strong> #${_escHtml(invoice['number'])} &nbsp;|&nbsp; <strong>${b.t('invoice_date')}:</strong> ${_escHtml(localDate(invoice['createdAt']))}</div>
    <div><strong>${b.t('cashier')}:</strong> ${_escHtml(d['cashier'])}</div>
    <div><strong>${b.t('customer')}:</strong> ${_escHtml(customer?['name'] ?? b.t('walk_in'))}${customer?['phone'] != null ? ' (${_escHtml(customer!['phone'])})' : ''}</div>
  </div>
  <table>
    <thead>
      <tr>
        <th>${b.t('col_item')}</th>
        <th class="r">${b.t('col_qty')}</th>
        <th class="r">${b.t('col_rate')}</th>
        <th class="r">${b.t('col_amt')}</th>
      </tr>
    </thead>
    <tbody>$itemRows</tbody>
  </table>
  <div class="row" style="margin-top:4px;font-size:9.5px;color:#444"><span>${b.t('total_items')}: ${itemLines.length}</span><span>${b.t('total_qty')}: $totalQty</span></div>
  <div class="row"><span>${b.t('subtotal')}</span><span>₹${_billAmount(d['subtotalPaise'])}</span></div>
  ${discountPaise > 0 ? '<div class="row" style="color:#006B5F"><span>${b.t('discount')}</span><span>-₹${_billAmount(discountPaise)}</span></div>' : ''}
  ${isGst ? '<div class="row"><span>${b.t('taxable')}</span><span>₹${_billAmount(d['taxablePaise'])}</span></div>' : ''}
  ${d['tax'] == 'LOCAL' ? '<div class="row"><span>${b.t('cgst_label')}</span><span>₹${_billAmount(d['cgstPaise'])}</span></div><div class="row"><span>${b.t('sgst_label')}</span><span>₹${_billAmount(d['sgstPaise'])}</span></div>' : ''}
  ${d['tax'] == 'INTERSTATE' ? '<div class="row"><span>${b.t('igst_label')}</span><span>₹${_billAmount(d['igstPaise'])}</span></div>' : ''}
  <div class="row net"><span>${b.t('net_payable')}</span><span>₹${_billAmount(totalPaise)}</span></div>
  ${payments.map((p) => '<div class="row" style="font-size:9.5px"><span>${b.t('amount_paid')} (${_escHtml(b.payment(p['method']))})</span><span>₹${_billAmount(p['amountPaise'])}</span></div>').join()}
  <div class="row"><span><strong>${b.t('amount_paid')}</strong></span><span><strong>₹${_billAmount(paidPaise)}</strong></span></div>
  <div class="row"><span><strong>${b.t('balance_due')}</strong></span><span><strong>₹${_billAmount(duePaise)}</strong></span></div>
  <div class="badge">${b.t('status_prefix')}: $payStatus</div>
  ${discountPaise > 0 ? '<div class="save">${b.t('savings')} · ₹${_billAmount(discountPaise)}</div>' : ''}
  <div class="foot"><strong>${b.t('thank_you')}</strong><br/>${b.t('policy')}</div>
</div>
</body>
</html>
''';
}

String receiptHtml(Json invoice, {AppLang lang = AppLang.en}) {
  final b = BillLanguage(lang);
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
  final statusLabel = b.status(invoice);
  final statusBg = isCancelled || duePaise > 0 ? '#fef2f2' : '#ecfdf5';
  final statusFg = isCancelled || duePaise > 0 ? '#b91c1c' : '#065f46';
  final statusBd = isCancelled || duePaise > 0 ? '#fca5a5' : '#6ee7b7';
  final billDate = localDate(invoice['createdAt']).split('   ').first;
  final billTime = localDate(invoice['createdAt']).contains('   ')
      ? localDate(invoice['createdAt']).split('   ').last
      : '';
  final itemRows = itemLines.asMap().entries.map((e) {
    final l = e.value;
    return '''
        <tr>
          <td class="item">
            <div class="iname">${_escHtml(b.product(l))}</div>
            <div class="isub">${_escHtml(b.unit(l['unit']))}${l['hsn'] != null ? ' · ${b.t('hsn_code')} ${_escHtml(l['hsn'])} (${rupees(l['bps'])}%)' : ''}</div>
          </td>
          <td class="num">${_escHtml(l['quantity'])}</td>
          <td class="num">${_billAmount(l['pricePaise'])}</td>
          <td class="num amt">${_billAmount(l['amountPaise'])}</td>
        </tr>''';
  }).join();

  return '''
<!DOCTYPE html>
<html lang="${lang.code}">
<head>
<meta charset="UTF-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1.0"/>
<style>
  @page { size: auto; margin: 4mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
  html, body { margin: 0; padding: 0; background: #ffffff; font-family: Arial, sans-serif; color: #111827; }
  tr,.net-box,.status {break-inside:avoid} .iname,.mrow .v {overflow-wrap:anywhere} .wrap { width: 100%; padding: 14px; background: #ffffff; }
  .card { width: 100%; border: 1.5px solid #e5e7eb; border-radius: 12px; overflow: hidden; background: #ffffff; }
  .brand { background: #0B343A; color: #ffffff; padding: 18px 16px 14px; text-align: center; border-bottom: 3px solid #F8D58E; }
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
  .net-box { background: #0B343A; color: #ffffff; border-radius: 8px; padding: 11px 12px; margin: 10px 0 8px; display: table; width: 100%; }
  .net-box span { display: table-cell; vertical-align: middle; font-size: 13px; font-weight: 700; letter-spacing: 0.6px; }
  .net-box span:last-child { text-align: right; font-size: 17px; font-weight: 800; }
  .status { background: $statusBg; border: 1.5px solid $statusBd; color: $statusFg; text-align: center; padding: 7px 10px; border-radius: 8px; font-size: 11.5px; font-weight: 800; letter-spacing: 0.8px; margin-top: 10px; }
  .save { background: #ecfdf5; color: #065f46; border-radius: 6px; text-align: center; padding: 6px 8px; font-size: 11px; font-weight: 700; margin-top: 8px; }
  .pays { margin-top: 8px; padding-top: 6px; border-top: 1px dashed #cbd5e1; }
  .foot { text-align: center; margin-top: 14px; padding-top: 10px; border-top: 1px solid #e2e8f0; }
  .foot .ty { font-size: 12px; font-weight: 800; color: #0f5132; letter-spacing: 0.8px; }
  .foot .pol { font-size: 9.5px; color: #64748b; margin-top: 4px; line-height: 1.4; }
  html[lang="gu"] body,html[lang="hi"] body{font-family:"Noto Sans Gujarati","Noto Sans Devanagari","Nirmala UI",sans-serif;line-height:1.55}
  html:not([lang="en"]) body *{letter-spacing:normal;text-transform:none}
  html:not([lang="en"]) th{line-height:1.55;white-space:normal}
  tr,.totals,.status,.net-box {break-inside:avoid}
</style>
</head>
<body>
<div class="wrap">
  <div class="card">
    <div class="brand">
      $_billMark<h1>${_escHtml(tr(lang, 'app_name'))}</h1>
      <div class="tag">${_escHtml(isGst ? tr(lang, 'bill_title_gst') : tr(lang, 'bill_title_normal'))}</div>
      ${d['sellerGstin'] != null ? '<div class="addr">${b.t('gstin_code')}: ${_escHtml(d['sellerGstin'])}</div>' : ''}
      ${d['sellerAddress'] != null ? '<div class="addr">${_escHtml(d['sellerAddress'])}</div>' : ''}
    </div>
    <div class="body">
      <div class="meta-box">
        <div class="mrow"><span class="k">${_escHtml(tr(lang, 'bill_no'))}</span><span class="v">#${_escHtml(invoice['number'])}</span></div>
        <div class="mrow"><span class="k">${b.t('bill_time')}</span><span class="v">${_escHtml(billDate)}${billTime.isNotEmpty ? ' · ${_escHtml(billTime)}' : ''}</span></div>
        <div class="mrow"><span class="k">${b.t('bill_mode')}</span><span class="v">${_escHtml(b.mode(d['mode']))}</span></div>
        <div class="mrow"><span class="k">${_escHtml(tr(lang, 'cashier'))}</span><span class="v">${_escHtml(d['cashier'])}</span></div>
        <div class="mrow"><span class="k">${_escHtml(tr(lang, 'customer'))}</span><span class="v">${_escHtml(customer?['name'] ?? tr(lang, 'walk_in'))}</span></div>
        ${customer?['phone'] != null ? '<div class="mrow"><span class="k">${b.t('phone_label')}</span><span class="v">${_escHtml(customer!['phone'])}</span></div>' : ''}
        ${customer?['address'] != null ? '<div class="mrow"><span class="k">${b.t('address')}</span><span class="v">${_escHtml(customer!['address'])}</span></div>' : ''}
        ${customer?['gstin'] != null ? '<div class="mrow"><span class="k">${b.t('buyer_gstin')}</span><span class="v">${_escHtml(customer!['gstin'])}</span></div>' : ''}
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
        <div class="trow"><span>${_escHtml(tr(lang, 'subtotal'))}</span><span>&#8377;${_billAmount(d['subtotalPaise'])}</span></div>
        ${discountPaise > 0 ? '<div class="trow" style="color:#065f46;"><span>${_escHtml(tr(lang, 'discount'))}</span><span>-&#8377;${_billAmount(discountPaise)}</span></div>' : ''}
        ${isGst ? '<div class="trow"><span>${b.t('taxable')}</span><span>&#8377;${_billAmount(d['taxablePaise'])}</span></div>' : ''}
        ${d['tax'] == 'LOCAL' ? '<div class="trow"><span>${b.t('cgst_label')}</span><span>&#8377;${_billAmount(d['cgstPaise'])}</span></div><div class="trow"><span>${b.t('sgst_label')}</span><span>&#8377;${_billAmount(d['sgstPaise'])}</span></div>' : ''}
        ${d['tax'] == 'INTERSTATE' ? '<div class="trow"><span>${b.t('igst_label')}</span><span>&#8377;${_billAmount(d['igstPaise'])}</span></div>' : ''}
      </div>

      <div class="net-box">
        <span>${_escHtml(tr(lang, 'net_payable'))}</span>
        <span>&#8377;${_billAmount(totalPaise)}</span>
      </div>

      <div class="totals">
        <div class="trow"><span>${_escHtml(tr(lang, 'amount_paid'))}</span><span>&#8377;${_billAmount(paidPaise)}</span></div>
        <div class="trow" style="color:$statusFg;"><span>${_escHtml(tr(lang, 'balance_due'))}</span><span>&#8377;${_billAmount(duePaise)}</span></div>
      </div>

      ${payments.isNotEmpty ? '<div class="pays">${payments.map((p) => '<div class="trow" style="font-size:10.5px;color:#475569;"><span>${b.t('payment_method')} · ${_escHtml(b.payment(p['method']))}</span><span>&#8377;${_billAmount(p['amountPaise'])}</span></div>').join()}</div>' : ''}

      <div class="status">${_escHtml(tr(lang, 'status_prefix'))}: ${_escHtml(statusLabel)}</div>
      ${discountPaise > 0 ? '<div class="save">${b.t('savings')} · ₹${_billAmount(discountPaise)}</div>' : ''}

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
  late AppLang billLang;
  final _aliases = <String, List<String>>{};
  bool _fetching = false;
  bool get _translating => billLang != AppLang.en && _fetching;
  bool get _locked => _sharing || _translating;

  @override
  void initState() {
    super.initState();
    billLang = ref.read(langProvider);
    if (billLang != AppLang.en) _loadAliases();
  }

  void switchBillLang(AppLang next) {
    setState(() => billLang = next);
    if (next != AppLang.en && !_fetching) _loadAliases();
  }

  // Load each product once per invoice. Store raw aliases so a late response
  // can never replace a Gujarati name with the previous Hindi selection.
  Future<void> _loadAliases() async {
    final ids = rows(invoice['details']['lines'])
        .map((line) => line['productId'])
        .whereType<String>()
        .toSet()
        .where((id) => !_aliases.containsKey(id))
        .toList();
    if (ids.isEmpty) return;
    _fetching = true;
    final api = ref.read(apiProvider);
    final timer = Stopwatch()..start();
    try {
      for (var i = 0; i < ids.length && mounted && timer.elapsed.inSeconds < 6; i += 5) {
        await Future.wait(
          ids.skip(i).take(5).map((id) async {
            try {
              final p = await api.product(id).timeout(const Duration(seconds: 4));
              _aliases[id] = p.aliases;
            } catch (_) {
              // The posted name remains available when the catalogue is unreachable.
            }
          }),
        );
      }
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  Json get localizedInvoice {
    if (billLang == AppLang.en || _aliases.isEmpty) return invoice;
    final d = invoice['details'] as Json;
    return {
      ...invoice,
      'details': <String, dynamic>{
        ...d,
        'lines': <Json>[
          for (final line in rows(d['lines']))
            {
              ...line,
              if (_aliases.containsKey(line['productId'])) 'aliases': _aliases[line['productId']],
            },
        ],
      },
    };
  }

  static const _shareChannel = MethodChannel('yash_stores/invoices');
  String? _enteredPhone;
  bool _sharing = false;
  String get _storedPhone => invoice['details']?['customer']?['phone']?.toString().trim() ?? '';
  String? get _recipient => _enteredPhone ?? billPhone(_storedPhone);

  Future<String?> _chooseRecipient({bool sms = false, bool edit = false}) async {
    final current = _recipient;
    final phone = await showDialog<String>(
      context: context,
      builder: (_) => BillRecipient(
        initial: current == null ? _storedPhone : '+$current',
        lang: billLang,
        sms: sms,
        edit: edit,
      ),
    );
    if (phone != null && mounted) setState(() => _enteredPhone = phone);
    return phone;
  }

  Future<void> _openBill(BillShare format) async {
    if (_locked) return;
    final sms = format == BillShare.sms;
    final phone = _recipient ?? await _chooseRecipient(sms: sms);
    if (!mounted || phone == null || _locked) return;
    final target = localizedInvoice;
    final file = format == BillShare.pdf || format == BillShare.image;
    setState(() => _sharing = true);
    try {
      final message = file || format == BillShare.summary
          ? shortBillMessage(target, billLang)
          : premiumBillMessage(target, billLang);
      final method = switch (format) {
        BillShare.pdf => 'sendWhatsAppPdf',
        BillShare.image => 'sendWhatsAppBill',
        BillShare.text || BillShare.summary => 'sendWhatsAppText',
        BillShare.sms => 'sendSms',
      };
      await _shareChannel.invokeMethod<void>(method, {
        'phone': phone,
        'text': sms ? message.replaceAll('*', '') : message,
        if (format == BillShare.pdf) 'copyCaption': true,
        if (file) ...{
          'html': invoiceHtml(target, lang: billLang),
          'fileName':
              "Kamlesh_Stores_Bill_${target['number']}.${format == BillShare.pdf ? 'pdf' : 'png'}",
        },
      });
    } catch (e) {
      if (!mounted) return;
      final code = e is PlatformException ? e.code : null;
      final label = switch (code) {
        'PHONE' => 'invalid_mobile',
        'NO_WHATSAPP' => 'wa_missing',
        'COPY' => 'wa_copy_failed',
        'PDF' || 'IMAGE' || 'TIMEOUT' => 'wa_file_fail',
        _ => 'wa_fail',
      };
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(sms ? 'Could not open SMS app.' : tr(billLang, label))),
        );
    } finally {
      if (mounted) setState(() => _sharing = false);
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
          await channel.invokeMethod('printHtml', invoiceHtml(target, lang: billLang));
        case 'printThermal':
          await channel.invokeMethod('printThermal', thermalInvoiceHtml(target, lang: billLang));
        case 'shareReceiptPdf':
          await channel.invokeMethod('sharePdfThermal', receiptHtml(target, lang: billLang));
        case 'shareA4Pdf':
          await channel.invokeMethod('sharePdfA4', invoiceHtml(target, lang: billLang));
        case 'shareThermalPdf':
          await channel.invokeMethod('sharePdfThermal', thermalInvoiceHtml(target, lang: billLang));
        case 'shareReceiptImage':
          await channel.invokeMethod('shareThermalImage', receiptHtml(target, lang: billLang));
        case 'shareA4Image':
          await channel.invokeMethod('shareImage', invoiceHtml(target, lang: billLang));
        case 'shareThermalImage':
          await channel.invokeMethod(
            'shareThermalImage',
            thermalInvoiceHtml(target, lang: billLang),
          );
        case 'shareText':
          await channel.invokeMethod('share', invoiceText(target, lang: billLang));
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
      final updated = await ref
          .read(apiProvider)
          .cancelInvoice(invoice['id'], reasonCtrl.text.trim());
      ref.invalidate(productsProvider);
      ref.invalidate(summaryProvider);
      if (mounted) setState(() => invoice = updated);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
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
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(apiProvider).user;
    final lang = billLang;
    final b = BillLanguage(lang);
    final cancelled = invoice['status'] == 'CANCELLED';
    return Scaffold(
      appBar: AppBar(
        title: Text("${tr(lang, 'bill_no')} #${invoice['number']}"),
        actions: [
          PopupMenuButton<String>(
            tooltip: b.t('print_bill'),
            icon: const Icon(Icons.print_outlined),
            enabled: !_locked,
            onSelected: send,
            itemBuilder: (_) => [
              PopupMenuItem(value: 'printReceipt', child: Text(b.t('print_receipt'))),
              PopupMenuItem(value: 'printA4', child: Text(b.t('print_a4'))),
              PopupMenuItem(value: 'printThermal', child: Text(b.t('print_thermal'))),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: b.t('share_bill'),
            icon: const Icon(Icons.share_outlined),
            enabled: !_locked,
            onSelected: send,
            itemBuilder: (_) => [
              PopupMenuItem(value: 'shareReceiptPdf', child: Text(b.t('receipt_pdf'))),
              PopupMenuItem(value: 'shareA4Pdf', child: Text(b.t('a4_pdf'))),
              PopupMenuItem(value: 'shareThermalPdf', child: Text(b.t('thermal_pdf'))),
              PopupMenuItem(value: 'shareText', child: Text(b.t('share_text'))),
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
                "${b.t('cancelled')}: ${invoice['cancelReason'] ?? ''}",
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SegmentedButton<AppLang>(
              showSelectedIcon: false,
              segments: [
                for (final l in AppLang.values) ButtonSegment(value: l, label: Text(l.nativeName)),
              ],
              selected: {billLang},
              onSelectionChanged: _sharing ? null : (v) => switchBillLang(v.first),
            ),
          ),

          if (_translating) ...[
            const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(b.t('load_bill')),
            ),
          ],
          InvoiceBody(localizedInvoice['details'], invoiceMeta: localizedInvoice, lang: billLang),
          const SizedBox(height: 14),
          if (_recipient != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('+$_recipient', textDirection: TextDirection.ltr),
              leading: const TileIcon(Icons.phone_outlined),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _sharing ? null : () => _chooseRecipient(edit: true),
            ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: jade.withValues(alpha: .07),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.chat_outlined, color: jade, size: 18),
                    SizedBox(width: 8),
                    Text('WhatsApp', style: TextStyle(color: jade, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(shortBillMessage(invoice, lang), key: const Key('captionPreview')),
                const SizedBox(height: 12),
                FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: jade, foregroundColor: Colors.white),
            key: const Key('whatsappPdf'),
            onPressed: _locked ? null : () => _openBill(BillShare.pdf),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(tr(billLang, 'whatsapp_pdf'), textAlign: TextAlign.center),
                ),
                const SizedBox(height: 8),
                Text(b.t('wa_paste'), style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('whatsappSummary'),
                  onPressed: _locked ? null : () => _openBill(BillShare.summary),
                  icon: const Icon(Icons.send_outlined),
                  label: Text(b.t('wa_summary')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const Key('whatsappText'),
                onPressed: _locked ? null : () => _openBill(BillShare.text),
                icon: const Icon(Icons.chat_outlined),
                label: Text(tr(billLang, 'wa_text')),
              ),
              OutlinedButton.icon(
                key: const Key('whatsappImage'),
                onPressed: _locked ? null : () => _openBill(BillShare.image),
                icon: const Icon(Icons.image_outlined),
                label: Text(tr(billLang, 'wa_image')),
              ),
              OutlinedButton.icon(
                onPressed: _locked ? null : () => _openBill(BillShare.sms),
                icon: const Icon(Icons.sms_outlined),
                label: const Text('SMS'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_sharing) const LinearProgressIndicator(),
          Text(
            tr(billLang, _sharing ? 'share_wait' : 'wa_hint'),
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const Divider(height: 28),
          for (final r in rows(invoice['payments']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text("${b.payment(r['method'])}  ·  ₹${_billAmount(r['amountPaise'])}"),
              subtitle: Text(localDate(r['createdAt'])),
            ),
          Text(
            cancelled
                ? tr(lang, 'cancelled')
                : invoice['duePaise'] == 0
                ? tr(lang, 'paid_in_full')
                : "${tr(lang, 'balance_due')} ₹${_billAmount(invoice['duePaise'])}",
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
              label: Text(b.t('sale_return')),
            ),
          ],
          if (!cancelled && (user?.canEdit ?? false) && rows(invoice['returns']).isEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: cancel,
              icon: const Icon(Icons.cancel_outlined),
              label: Text(b.t('cancel_invoice')),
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
