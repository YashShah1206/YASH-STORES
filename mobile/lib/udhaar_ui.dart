import 'brand.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'domain.dart';
import 'invoices.dart';
import 'l10n.dart';
import 'shared.dart';

class UdhaarDashboardScreen extends ConsumerStatefulWidget {
  const UdhaarDashboardScreen({super.key});
  @override
  ConsumerState<UdhaarDashboardScreen> createState() => _UdhaarDashboardState();
}

class _UdhaarDashboardState extends ConsumerState<UdhaarDashboardScreen> {
  late Future<Json> data = ref.read(apiProvider).outstandingDashboard();
  String q = '';
  void reload() => setState(() {
    data = ref.read(apiProvider).outstandingDashboard();
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = ref.watch(langProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(lang, 'udhaar')),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      body: FutureBuilder<Json>(
        future: data,
        builder: (ctx, state) {
          if (state.hasError) return Retry(state.error!, reload);
          if (!state.hasData) return const Center(child: CircularProgressIndicator());
          final d = state.data!;
          final ageing = d['ageing'] as Json;
          final customers = rows(d['customers'])
              .where((c) => [c['name'], c['code'], c['phone']].join(' ').toLowerCase().contains(q))
              .toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              StorePanel(
                shop: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(lang, 'total_cust_outstanding'),
                      style: const TextStyle(color: brass, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      moneyTotal(d['totalOutstandingPaise']),
                      style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      "${tr(lang, 'overdue')}  ₹${rupees(d['totalOverduePaise'])}",
                      style: const TextStyle(color: brass, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      "${tr(lang, 'unpaid')}  ${d['unpaidInvoicesCount']}  ·  ${tr(lang, 'partial')}  ${d['partialInvoicesCount']}",
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(tr(lang, 'ageing_breakdown'), style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in {
                    '0-30d': ageing['d0_30'],
                    '31-60d': ageing['d31_60'],
                    '61-90d': ageing['d61_90'],
                    '90+d': ageing['d90_plus'],
                  }.entries)
                    Chip(label: Text('${e.key}: ₹${rupees(e.value as int)}')),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: tr(lang, 'search_cust_due'),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              if (customers.isEmpty) ListTile(title: Text(tr(lang, 'no_outstanding_bal'))),
              for (final c in customers)
                Card(
                  child: ListTile(
                    title: Text(c['name']),
                    subtitle: Text([c['code'], ?c['phone']].join(' · ')),
                    trailing: Text(
                      moneyTotal(c['outstandingPaise']),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.error,
                      ),
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => CustomerDetailScreen(c)),
                      );
                      if (mounted) reload();
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
