import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'catalog.dart';
import 'domain.dart';
import 'l10n.dart';
import 'management.dart';
import 'product_form.dart';
import 'product_detail.dart';
import 'shared.dart';
import 'billing.dart';
import 'invoices.dart';
import 'operations_ui.dart';
import 'smart_ui.dart';
import 'udhaar_ui.dart';
import 'upi_qr.dart';

void showSection(BuildContext context, String title, Widget body) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: body,
      ),
    ),
  );
}

class Overview extends ConsumerWidget {
  const Overview({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lang = ref.watch(langProvider);
    final user = ref.watch(apiProvider).user!;
    final summary = ref.watch(summaryProvider);
    void stock(String type) =>
        showSection(context, 'Inventory', CatalogScreen(inventory: true, initialStock: type));
    return summary.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Retry(e, () => ref.invalidate(summaryProvider)),
      data: (data) {
        final value = data['valuePaise'] as String?;
        final total = data['total'] as int;
        final low = data['low'] as int;
        final out = data['out'] as int;
        Widget metric(String label, int count, IconData icon, Color color, VoidCallback tap) {
          return Expanded(
            child: Material(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: tap,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: color),
                      const SizedBox(height: 12),
                      Text(
                        '$count',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(label, style: theme.textTheme.labelLarge),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () => ref.refresh(summaryProvider.future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: [
              Text(
                '${tr(lang, 'hello')}, ${user.name}',
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(tr(lang, 'shop_overview'), style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 20),
              Material(
                color: const Color(0xff074d46),
                borderRadius: BorderRadius.circular(23),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.go('/stock'),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.inventory_2_outlined, color: Colors.white),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                value == null ? tr(lang, 'active_products') : tr(lang, 'inventory_at_cost'),
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            const Icon(Icons.arrow_outward, color: Colors.white),
                          ],
                        ),
                        const SizedBox(height: 18),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            value == null ? '$total' : moneyTotal(value),
                            style: theme.textTheme.headlineLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            if (total == 0)
                              Expanded(child: Container(height: 7, color: Colors.white24)),
                            for (final bar in [
                              (total - low - out, const Color(0xff88e8c3)),
                              (low, const Color(0xffffc466)),
                              (out, const Color(0xffff9487)),
                            ])
                              if (bar.$1 > 0)
                                Expanded(
                                  flex: bar.$1,
                                  child: Container(height: 7, color: bar.$2),
                                ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '$total active  ·  ${total - out} in stock',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  metric(
                    tr(lang, 'low_stock'),
                    low,
                    Icons.trending_down_rounded,
                    const Color(0xffb77712),
                    () => stock('low'),
                  ),
                  const SizedBox(width: 12),
                  metric(
                    tr(lang, 'out_of_stock'),
                    out,
                    Icons.remove_shopping_cart_outlined,
                    theme.colorScheme.error,
                    () => stock('out'),
                  ),
                ],
              ),
              if (data['sales'] != null) ...[
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(tr(lang, 'todays_sales')),
                  subtitle: Text("${data['bills']} bills"),
                  trailing: Text(moneyTotal(data['sales']), style: theme.textTheme.titleMedium),
                  onTap: () => openInvoices(context, today: true),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text(tr(lang, 'customer_dues')),
                  trailing: Text(moneyTotal(data['unpaid']), style: theme.textTheme.titleMedium),
                  onTap: () => openInvoices(context, outstanding: true),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                tr(lang, 'quick_actions'),
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              if (user.role != 'VIEWER') ...[
                FilledButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const BillingScreen()),
                  ),
                  icon: const Icon(Icons.point_of_sale_rounded),
                  label: Text(tr(lang, 'new_bill')),
                ),
                const SizedBox(height: 8),
              ],
              if (user.canEdit)
                OutlinedButton.icon(
                  onPressed: () async {
                    final saved = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(builder: (_) => const ProductForm()),
                    );
                    if (saved == true && context.mounted) {
                      ref.invalidate(summaryProvider);
                      ref.invalidate(productsProvider);
                      context.go('/products');
                    }
                  },
                  icon: const Icon(Icons.add),
                  label: Text(tr(lang, 'add_product')),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.storefront_outlined),
                title: Text(tr(lang, 'customers')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CustomersScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.local_shipping_outlined),
                title: Text(tr(lang, 'suppliers')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SuppliersScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.shopping_bag_outlined),
                title: Text(tr(lang, 'purchases')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PurchasesScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_outlined),
                title: Text(tr(lang, 'expenses')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ExpensesScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(tr(lang, 'udhaar')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const UdhaarDashboardScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.analytics_outlined),
                title: Text(tr(lang, 'dashboard')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BusinessDashboardScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.assessment_outlined),
                title: Text(tr(lang, 'reports')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ReportsScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.auto_awesome_outlined),
                title: Text(tr(lang, 'smart_tools')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SmartToolsScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.search),
                title: Text(tr(lang, 'look_up_product')),
                subtitle: Text(tr(lang, 'look_up_sub')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/products'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.category_outlined),
                title: Text(tr(lang, 'categories')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ManagementScreen(team: false)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    final lang = ref.watch(langProvider);
    final user = api.user!;
    Widget tile(String title, IconData icon, Widget page) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(user.name),
            subtitle: Text('@${user.username}  ·  ${user.role}'),
          ),
        ),
        const SizedBox(height: 12),
        tile(tr(lang, 'categories'), Icons.category_outlined, const ManagementScreen(team: false)),
        if (user.owner) tile(tr(lang, 'team'), Icons.group_outlined, const ManagementScreen(team: true)),
        tile(tr(lang, 'customers'), Icons.storefront_outlined, const CustomersScreen()),
        ListTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: Text(tr(lang, 'invoices')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openInvoices(context),
        ),
        tile(tr(lang, 'suppliers'), Icons.local_shipping_outlined, const SuppliersScreen()),
        tile(tr(lang, 'purchases'), Icons.shopping_bag_outlined, const PurchasesScreen()),
        tile(tr(lang, 'expenses'), Icons.receipt_outlined, const ExpensesScreen()),
        tile(tr(lang, 'udhaar'), Icons.account_balance_wallet_outlined, const UdhaarDashboardScreen()),
        tile(tr(lang, 'dashboard'), Icons.analytics_outlined, const BusinessDashboardScreen()),
        tile(tr(lang, 'reports'), Icons.assessment_outlined, const ReportsScreen()),
        tile(tr(lang, 'smart_tools'), Icons.auto_awesome_outlined, const SmartToolsScreen()),
        tile(tr(lang, 'notifications'), Icons.notifications_outlined, const NotificationsScreen()),
        tile(tr(lang, 'sync_history'), Icons.sync_outlined, const SyncHistoryScreen()),
        tile(tr(lang, 'my_devices'), Icons.devices_outlined, const Records()),
        if (user.owner) tile(tr(lang, 'activity_log'), Icons.history, const Records(activity: true)),
        ListTile(
          leading: const Icon(Icons.qr_code_2),
          title: Text(tr(lang, 'upi_settings')),
          subtitle: Text(
            ref.watch(upiProvider).isConfigured
                ? ref.watch(upiProvider).upiId
                : tr(lang, 'not_set'),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showUpiSettingsDialog(context, ref),
        ),
        const Divider(height: 24),
        ListTile(
          leading: const Icon(Icons.translate),
          title: Text(tr(lang, 'language')),
          subtitle: Text(lang.nativeName),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SegmentedButton<AppLang>(
            segments: [
              for (final l in AppLang.values) ButtonSegment(value: l, label: Text(l.nativeName)),
            ],
            selected: {lang},
            onSelectionChanged: (v) => ref.read(langProvider.notifier).setLang(v.first),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class Records extends ConsumerStatefulWidget {
  const Records({super.key, this.activity = false});
  final bool activity;
  @override
  ConsumerState<Records> createState() => _RecordsState();
}

class _RecordsState extends ConsumerState<Records> {
  late Future<List<Json>> records = load();
  Future<List<Json>> load() =>
      widget.activity ? ref.read(apiProvider).activity() : ref.read(apiProvider).sessions();
  void reload() => setState(() => records = load());
  Future<void> revoke(Json row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Sign out ${row['device']}?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(apiProvider).revoke(row['id']);
      if (mounted) reload();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(apiProvider).sessionId;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.activity ? 'Activity log' : 'My devices'),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh))],
      ),
      body: FutureBuilder<List<Json>>(
        future: records,
        builder: (ctx, snapshot) {
          if (snapshot.hasError) return Retry(snapshot.error!, reload);
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          return ListView(
            children: [
              for (final row in snapshot.data!)
                if (widget.activity)
                  ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(row['action'].toString().replaceAll('_', ' ').toLowerCase()),
                    subtitle: Text(
                      "${row['user']['username']}  ·  ${row['session']?['device'] ?? 'Local setup'}\n${localDate(row['createdAt'])}",
                    ),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.phone_android),
                    title: Text(row['device']),
                    subtitle: Text(localDate(row['createdAt'])),
                    trailing: row['id'] == current
                        ? const Text('This phone')
                        : TextButton(onPressed: () => revoke(row), child: const Text('Sign out')),
                  ),
            ],
          );
        },
      ),
    );
  }
}
