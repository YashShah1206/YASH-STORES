import 'brand.dart';
import 'l10n.dart';
import 'bill_language.dart';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'domain.dart';
import 'invoices.dart';
import 'product_detail.dart';
import 'shared.dart';

class BusinessDashboardScreen extends ConsumerStatefulWidget {
  const BusinessDashboardScreen({super.key});
  @override
  ConsumerState<BusinessDashboardScreen> createState() => _BusinessDashboardState();
}

class _BusinessDashboardState extends ConsumerState<BusinessDashboardScreen> {
  String period = 'today';
  late Future<Json> data = ref.read(apiProvider).dashboard(period: period);
  void reload() => setState(() {
    data = ref.read(apiProvider).dashboard(period: period);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Business dashboard'),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                for (final e in {
                  'today': 'Today',
                  'yesterday': 'Yesterday',
                  'week': 'This week',
                  'month': 'This month',
                  'year': 'This year',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: period == e.key,
                      onSelected: (_) {
                        period = e.key;
                        reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<Json>(
              future: data,
              builder: (ctx, state) {
                if (state.hasError) return Retry(state.error!, reload);
                if (!state.hasData) return const Center(child: CircularProgressIndicator());
                final d = state.data!;
                Widget tile(String label, String value) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(label),
                        Text(value, style: theme.textTheme.titleMedium),
                      ],
                    ),
                  ),
                );
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    StorePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Net sales',
                            style: TextStyle(fontWeight: FontWeight.w600, color: brass),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "₹${rupees(d['netSalesPaise'])}",
                            style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    tile('Sales', "₹${rupees(d['salesPaise'])}"),
                    tile('Sales returns', "₹${rupees(d['salesReturnsPaise'])}"),

                    if (d['purchasesPaise'] != null)
                      tile('Purchases', "₹${rupees(d['purchasesPaise'])}"),
                    if (d['grossProfitPaise'] != null)
                      tile('Gross profit', "₹${rupees(d['grossProfitPaise'])}"),
                    if (d['expensesPaise'] != null)
                      tile('Expenses', "₹${rupees(d['expensesPaise'])}"),
                    if (d['netProfitPaise'] != null)
                      tile('Net profit', "₹${rupees(d['netProfitPaise'])}"),
                    if (d['inventoryValuePaise'] != null)
                      tile('Inventory value', moneyTotal(d['inventoryValuePaise'])),
                    tile('Customer outstanding', moneyTotal(d['customerOutstandingPaise'])),
                    if (d['supplierOutstandingPaise'] != null)
                      tile('Supplier outstanding', moneyTotal(d['supplierOutstandingPaise'])),
                    tile(
                      'Products (low / out)',
                      "${d['totalProducts']} (${d['lowStockCount']} / ${d['outOfStockCount']})",
                    ),
                    const SizedBox(height: 12),
                    Text(d['accountingNote'] ?? '', style: theme.textTheme.bodySmall),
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

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<ReportsScreen> {
  String type = 'daily';
  String period = 'month';
  late Future<Json> data = ref.read(apiProvider).report(type, period: period);
  void reload() => setState(() {
    data = ref.read(apiProvider).report(type, period: period);
  });

  Future<void> exportFile(String format) async {
    try {
      final bytes = await ref.read(apiProvider).exportReport(type, format, period: period);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Generated ${type.toUpperCase()} $format (${bytes.length} bytes).')),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final privileged = ref.watch(apiProvider).user?.canEdit ?? false;
    final types = [
      'daily',
      'weekly',
      'monthly',
      'yearly',
      'products',
      'customers',
      if (privileged) 'purchases',
      if (privileged) 'expenses',
      if (privileged) 'profit',
      'stock',
      'movements',
      'payments',
      'outstanding',
      if (privileged) 'users',
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports & exports'),
        actions: [
          IconButton(
            tooltip: 'Export CSV (Excel)',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => exportFile('csv'),
          ),
          IconButton(
            tooltip: 'Export PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => exportFile('pdf'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'Report'),
                    items: [
                      for (final t in types)
                        DropdownMenuItem(value: t, child: Text(t.toUpperCase())),
                    ],
                    onChanged: (v) {
                      type = v!;
                      reload();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: period,
                    decoration: const InputDecoration(labelText: 'Period'),
                    items: const [
                      DropdownMenuItem(value: 'today', child: Text('Today')),
                      DropdownMenuItem(value: 'yesterday', child: Text('Yesterday')),
                      DropdownMenuItem(value: 'week', child: Text('This week')),
                      DropdownMenuItem(value: 'month', child: Text('This month')),
                      DropdownMenuItem(value: 'year', child: Text('This year')),
                    ],
                    onChanged: (v) {
                      period = v!;
                      reload();
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<Json>(
              future: data,
              builder: (ctx, state) {
                if (state.hasError) return Retry(state.error!, reload);
                if (!state.hasData) return const Center(child: CircularProgressIndicator());
                final d = state.data!;
                final headers = (d['headers'] as List).cast<String>();
                final reportRows = (d['rows'] as List).cast<List>();
                if (reportRows.isEmpty)
                  return const Center(child: Text('No records for this period'));
                return ListView.builder(
                  itemCount: reportRows.length,
                  itemBuilder: (_, i) {
                    final r = reportRows[i];
                    return ListTile(
                      title: Text(r.first.toString()),
                      subtitle: Text(
                        [
                          for (var c = 1; c < r.length && c < headers.length; c++)
                            '${headers[c]}: ${r[c]}',
                        ].join('  ·  '),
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

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsState();
}

class _NotificationsState extends ConsumerState<NotificationsScreen> {
  late Future<List<Json>> alerts = ref.read(apiProvider).notifications();
  void reload() => setState(() {
    alerts = ref.read(apiProvider).notifications();
  });

  Future<void> openPrefs() async {
    final current = await ref.read(apiProvider).notificationPrefs();
    if (!mounted) return;
    final state = Json.of(current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Notification preferences'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in {
                'lowStock': 'Low-stock alerts',
                'outOfStock': 'Out-of-stock alerts',
                'customerReminders': 'Customer payment reminders',
                'supplierReminders': 'Supplier payment reminders',
                'syncFailures': 'Sync failure alerts',
                'dailySummary': 'Daily sales summary',
              }.entries)
                SwitchListTile(
                  title: Text(e.value),
                  value: state[e.key] == true,
                  onChanged: (v) => setLocal(() => state[e.key] = v),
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
    await ref.read(apiProvider).saveNotificationPrefs({
      for (final k in [
        'lowStock',
        'outOfStock',
        'customerReminders',
        'supplierReminders',
        'syncFailures',
        'dailySummary',
      ])
        k: state[k] == true,
    });
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notifications'),
      actions: [
        IconButton(tooltip: 'Preferences', icon: const Icon(Icons.tune), onPressed: openPrefs),
        IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: reload),
      ],
    ),
    body: FutureBuilder<List<Json>>(
      future: alerts,
      builder: (ctx, state) {
        if (state.hasError) return Retry(state.error!, reload);
        if (!state.hasData) return const Center(child: CircularProgressIndicator());
        if (state.data!.isEmpty) return const Center(child: Text('All caught up!'));
        return ListView.builder(
          itemCount: state.data!.length,
          itemBuilder: (_, i) {
            final a = state.data![i];
            return ListTile(
              leading: Icon(
                a['severity'] == 'high' ? Icons.error_outline : Icons.notifications_outlined,
                color: a['severity'] == 'high' ? Theme.of(context).colorScheme.error : null,
              ),
              title: Text(a['title']),
              subtitle: Text(a['body']),
            );
          },
        );
      },
    ),
  );
}

class SmartToolsScreen extends ConsumerStatefulWidget {
  const SmartToolsScreen({super.key});
  @override
  ConsumerState<SmartToolsScreen> createState() => _SmartToolsState();
}

class _SmartToolsState extends ConsumerState<SmartToolsScreen> {
  final voiceCtrl = TextEditingController();
  List<Json> voiceResults = [];
  List<Json> imageMatches = [];
  bool busy = false;
  String? error;

  @override
  void dispose() {
    voiceCtrl.dispose();
    super.dispose();
  }

  Future<void> runVoice() async {
    if (voiceCtrl.text.trim().length < 2) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await ref.read(apiProvider).voiceParse(voiceCtrl.text.trim());
      if (mounted) setState(() => voiceResults = rows(res['items']));
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> runCameraMatch(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 75,
      );
      if (file == null) return;
      setState(() {
        busy = true;
        error = null;
      });
      final b64 = base64Encode(await file.readAsBytes());
      final res = await ref.read(apiProvider).matchImage(b64);
      if (mounted) setState(() => imageMatches = rows(res['matches']));
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Smart tools')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Voice billing parser', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: voiceCtrl,
          decoration: const InputDecoration(
            hintText: 'e.g. Add five boxes of Masala and two bags of Rice',
            prefixIcon: Icon(Icons.mic_outlined),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: busy ? null : runVoice,
          icon: const Icon(Icons.search),
          label: const Text('Parse & match products'),
        ),
        for (final item in voiceResults)
          Card(
            child: ListTile(
              title: Text("${item['quantity']} × ${item['query']} (${item['unitHint'] ?? 'base'})"),
              subtitle: Text(
                rows(item['matches']).isEmpty
                    ? 'No confident match found'
                    : rows(item['matches'])
                          .map(
                            (m) =>
                                "${BillLanguage(ref.watch(langProvider)).product(m)} [${BillLanguage(ref.watch(langProvider)).unit(m['matchedUnit'])}]",
                          )
                          .join(', '),
              ),
              trailing: item['confident'] == true
                  ? const Icon(Icons.check_circle_outline)
                  : const Icon(Icons.help_outline),
            ),
          ),
        const Divider(height: 32),
        Text(
          'Camera product match (local fingerprint)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => runCameraMatch(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Camera'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => runCameraMatch(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
        for (final m in imageMatches)
          ListTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                base64Decode(m['thumb']),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              ),
            ),
            title: Text(BillLanguage(ref.watch(langProvider)).product(m)),
            subtitle: Text("SKU ${m['sku']}  ·  Confidence ${(m['confidence'] * 100).round()}%"),
            onTap: () async {
              final p = await ref.read(apiProvider).product(m['productId']);
              if (context.mounted) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetail(p)));
              }
            },
          ),
        if (error != null) Notice(error!),
      ],
    ),
  );
}

class SyncHistoryScreen extends ConsumerStatefulWidget {
  const SyncHistoryScreen({super.key});
  @override
  ConsumerState<SyncHistoryScreen> createState() => _SyncHistoryState();
}

class _SyncHistoryState extends ConsumerState<SyncHistoryScreen> {
  late Future<List<Json>> data = ref.read(apiProvider).syncHistory();
  void reload() => setState(() {
    data = ref.read(apiProvider).syncHistory();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Multi-device sync history'),
      actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
    ),
    body: FutureBuilder<List<Json>>(
      future: data,
      builder: (ctx, state) {
        if (state.hasError) return Retry(state.error!, reload);
        if (!state.hasData) return const Center(child: CircularProgressIndicator());
        if (state.data!.isEmpty) return const Center(child: Text('No sync events recorded'));
        return ListView.builder(
          itemCount: state.data!.length,
          itemBuilder: (_, i) {
            final row = state.data![i];
            return ListTile(
              leading: Icon(
                row['status'] == 'SYNCED' ? Icons.cloud_done_outlined : Icons.sync_problem_outlined,
              ),
              title: Text("${row['status']}  ·  ${row['device']}"),
              subtitle: Text(
                "${row['message'] ?? row['invoiceId']}\n${localDate(row['createdAt'])}",
              ),
            );
          },
        );
      },
    ),
  );
}
