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

part 'invoice_html.dart';
part 'invoice_a4.dart';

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
          Container(height: 4, color: const Color(0xFF098687)),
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
          Container(height: 4, color: const Color(0xFF098687)),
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
        ? const Color(0xFFA52739)
        : (duePaise ?? 0) > 0
        ? const Color(0xFF934114)
        : const Color(0xFF006958);
    final tint = isCancelled
        ? const Color(0xFFFFF0F1)
        : (duePaise ?? 0) > 0
        ? const Color(0xFFFFF1E6)
        : const Color(0xFFE3F7F0);
    const rule = Divider(height: 22, color: Color(0xFFDCE6EC));
    const note = TextStyle(fontSize: 12, color: Color(0xFF52687A), height: 1.45);
    const bodyInk = Color(0xFF102C46);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFDCE6EC)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF091E38), Color(0xFF0D3356), Color(0xFF005D69)],
                stops: [0.0, 0.53, 1.0],
              ),
              border: Border(bottom: BorderSide(color: Color(0xFF1FC7B5), width: 4)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const StoreMark(size: 46, onInvoice: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(lang, 'app_name'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 21,
                              letterSpacing: -.45,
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
                              color: Color(0xFF9CF5E6),
                              letterSpacing: .9,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (billNo != null)
                      Text(
                        '#$billNo',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
                if (data['sellerGstin'] != null) ...[
                  const SizedBox(height: 9),
                  Text(
                    "${b.t('gstin_code')}  ${data['sellerGstin']}",
                    style: note.copyWith(color: const Color(0xFFC9E8F1)),
                  ),
                ],
                if (data['sellerAddress'] != null)
                  Text(
                    data['sellerAddress'].toString(),
                    style: note.copyWith(color: const Color(0xFFC9E8F1)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (billNo != null || createdAt != null)
                  _ReceiptRow(
                    "${tr(lang, 'bill_no')} #$billNo",
                    createdAt == null ? '' : localDate(createdAt),
                    size: 12,
                    color: bodyInk,
                  ),
                _ReceiptRow(
                  "${tr(lang, 'cashier')} · ${data['cashier']}",
                  b.mode(data['mode']),
                  size: 12,
                  color: bodyInk,
                ),
                rule,
                Text(tr(lang, 'customer'), style: note),
                Text(
                  customer?['name'] ?? tr(lang, 'walk_in'),
                  style: const TextStyle(color: bodyInk, fontSize: 16, fontWeight: FontWeight.w700),
                ),
                if (customer?['phone'] != null) Text(customer!['phone'], style: note),
                if (customer?['address'] != null) Text(customer!['address'], style: note),
                if (customer?['gstin'] != null)
                  Text("${b.t('buyer_gstin')}  ${customer!['gstin']}", style: note),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: const BoxDecoration(
                    color: Color(0xFFE7F3F4),
                    border: Border(left: BorderSide(color: Color(0xFF0B9C94), width: 3)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          "${tr(lang, 'col_item')}  (${itemLines.length})",
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF15565E),
                            letterSpacing: .6,
                          ),
                        ),
                      ),
                      Text(
                        tr(lang, 'col_amt'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF15565E),
                          letterSpacing: .6,
                        ),
                      ),
                    ],
                  ),
                ),
                for (var idx = 0; idx < itemLines.length; idx++) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                    decoration: BoxDecoration(
                      color: idx.isOdd ? const Color(0xFFF7FAFC) : Colors.white,
                      border: const Border(bottom: BorderSide(color: Color(0xFFDCE6EC))),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ReceiptRow(
                          b.product(itemLines[idx]),
                          "₹${_billAmount(itemLines[idx]['amountPaise'])}",
                          bold: true,
                          size: 14,
                          color: bodyInk,
                        ),
                        Text(
                          "1 ${b.unit(itemLines[idx]['unit'])} · ₹${_billAmount(itemLines[idx]['pricePaise'])} × ${itemLines[idx]['quantity']} = ₹${_billAmount(itemLines[idx]['amountPaise'])}",
                          style: note,
                        ),
                        if (itemLines[idx]['hsn'] != null)
                          Text(_taxLine(itemLines[idx], b), style: note),
                      ],
                    ),
                  ),
                ],
                _ReceiptRow(tr(lang, 'total_qty'), '$totalQty', color: bodyInk, size: 12),
                const SizedBox(height: 12),
                _ReceiptRow(
                  tr(lang, 'subtotal'),
                  "₹${_billAmount(data['subtotalPaise'])}",
                  color: bodyInk,
                ),
                if (discount > 0)
                  _ReceiptRow(
                    tr(lang, 'discount'),
                    "-₹${_billAmount(discount)}",
                    color: const Color(0xFF04766B),
                  ),
                if (data['tax'] != 'NORMAL')
                  _ReceiptRow(
                    b.t('taxable'),
                    "₹${_billAmount(data['taxablePaise'])}",
                    color: bodyInk,
                  ),
                if (data['tax'] == 'LOCAL') ...[
                  _ReceiptRow(
                    b.t('cgst_label'),
                    "₹${_billAmount(data['cgstPaise'])}",
                    color: bodyInk,
                  ),
                  _ReceiptRow(
                    b.t('sgst_label'),
                    "₹${_billAmount(data['sgstPaise'])}",
                    color: bodyInk,
                  ),
                ],
                if (data['tax'] == 'INTERSTATE')
                  _ReceiptRow(
                    b.t('igst_label'),
                    "₹${_billAmount(data['igstPaise'])}",
                    color: bodyInk,
                  ),
                const SizedBox(height: 10),
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B2741),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Container(width: 4, height: 42, color: const Color(0xFF14C2AE)),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                          child: _ReceiptRow(
                            tr(lang, 'net_payable'),
                            '₹${_billAmount(totalPaise)}',
                            bold: true,
                            size: 17,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (paidPaise != null && duePaise != null) ...[
                  const SizedBox(height: 10),
                  for (final payment in rows(invoiceMeta?['payments']))
                    _ReceiptRow(
                      b.payment(payment['method']),
                      '₹${_billAmount(payment['amountPaise'])}',
                      color: bodyInk,
                      size: 12,
                    ),
                  _ReceiptRow(
                    tr(lang, 'amount_paid'),
                    '₹${_billAmount(paidPaise)}',
                    color: bodyInk,
                  ),
                  _ReceiptRow(
                    tr(lang, 'balance_due'),
                    '₹${_billAmount(duePaise)}',
                    bold: true,
                    color: tone,
                  ),
                  if (statusLabel != null)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        statusLabel,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: tone,
                          fontSize: 12.5,
                          letterSpacing: .6,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
                rule,
                Text(
                  tr(lang, 'thank_you'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: bodyInk),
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
          Container(height: 4, color: const Color(0xFF098687)),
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
        backgroundColor: const Color(0xff0b2741),
        foregroundColor: Colors.white,
        titleTextStyle: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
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
                    Text(
                      'WhatsApp',
                      style: TextStyle(color: jade, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(shortBillMessage(invoice, lang), key: const Key('captionPreview')),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: jade,
                    foregroundColor: Colors.white,
                  ),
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
