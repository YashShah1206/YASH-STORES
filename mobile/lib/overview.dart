import 'brand.dart';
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
    final user = ref.watch(apiProvider).user;
    if (user == null) return const SizedBox.shrink();
    String t(String key) => tr(lang, key);
    final colors = theme.colorScheme;
    void show(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    void stock(String filter) =>
        showSection(context, t('nav_stock'), CatalogScreen(inventory: true, initialStock: filter));
    Future<void> add() async {
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const ProductForm()),
      );
      if (saved == true && context.mounted) {
        ref.invalidate(summaryProvider);
        ref.invalidate(productsProvider);
        context.go('/products');
      }
    }

    Widget shortcut(String label, IconData icon, VoidCallback tap, {Color? tone}) => InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
        child: Column(
          children: [
            TileIcon(icon, tone: tone, size: 45),
            const SizedBox(height: 7),
            Text(
              t(label),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
    Widget row(String label, IconData icon, VoidCallback tap, {String? amount, Color? tone}) =>
        ListTile(
          leading: TileIcon(icon, tone: tone),
          title: Text(t(label)),
          onTap: tap,
          trailing: amount == null
              ? const Icon(Icons.chevron_right_rounded)
              : Text(amount, style: theme.textTheme.titleMedium),
        );
    final summary = ref.watch(summaryProvider);
    return summary.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Retry(e, () => ref.invalidate(summaryProvider)),
      data: (data) {
        final value = data['valuePaise'] as String?;
        final total = data['total'] as int, low = data['low'] as int, out = data['out'] as int;
        final sales = data['sales'];
        final bills = data['bills'] ?? 0;
        final actions = [
          shortcut('customers', Icons.groups_2_outlined, () => show(const CustomersScreen())),
          shortcut(
            'invoices',
            Icons.receipt_long_rounded,
            () => openInvoices(context),
            tone: colors.tertiary,
          ),
          shortcut(
            'purchases',
            Icons.local_mall_outlined,
            () => show(const PurchasesScreen()),
            tone: colors.secondary,
          ),
          shortcut(
            'expenses',
            Icons.payments_outlined,
            () => show(const ExpensesScreen()),
            tone: colors.tertiary,
          ),
        ];
        return RefreshIndicator(
          onRefresh: () => ref.refresh(summaryProvider.future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 34),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("${t('hello')}, ${user.name}", style: theme.textTheme.titleLarge),
                        Text(t('shop_overview'), style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: t('notifications'),
                    onPressed: () => show(const NotificationsScreen()),
                    icon: const Icon(Icons.notifications_none_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              StorePanel(
                onTap: sales == null
                    ? () => context.go('/stock')
                    : () => openInvoices(context, today: true),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.insights_rounded, size: 20, color: brass),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t(
                              sales != null
                                  ? 'todays_sales'
                                  : value == null
                                  ? 'active_products'
                                  : 'inventory_at_cost',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(Icons.north_east_rounded, color: Colors.white, size: 18),
                      ],
                    ),
                    const SizedBox(height: 9),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        sales != null
                            ? moneyTotal(sales)
                            : value == null
                            ? '$total'
                            : moneyTotal(value),
                        style: theme.textTheme.headlineLarge!.copyWith(
                          color: Colors.white,
                          fontSize: 36,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      sales != null
                          ? "$bills ${t('bills_unit')}"
                          : "$total ${t('active_products')}",
                      style: const TextStyle(color: brass, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              if (user.role != 'VIEWER') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => show(const BillingScreen()),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(t('new_bill')),
                      ),
                    ),
                    if (user.canEdit) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: add,
                          icon: const Icon(Icons.add_box_outlined, size: 19),
                          label: Text(t('add_product')),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              SectionLabel(t('quick_actions')),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final cols =
                          c.maxWidth < 305 || MediaQuery.textScalerOf(context).scale(12) > 15
                          ? 2
                          : 4;
                      return Wrap(
                        children: [
                          for (final a in actions) SizedBox(width: c.maxWidth / cols, child: a),
                        ],
                      );
                    },
                  ),
                ),
              ),
              if (data['unpaid'] != null) ...[
                const SizedBox(height: 12),
                TileGroup([
                  row(
                    'customer_dues',
                    Icons.account_balance_wallet_outlined,
                    () => openInvoices(context, outstanding: true),
                    amount: moneyTotal(data['unpaid']),
                    tone: colors.tertiary,
                  ),
                ]),
              ],
              SectionLabel(
                t('nav_stock'),
                trailing: TextButton(
                  onPressed: () => context.go('/stock'),
                  child: Text(t('all_stock')),
                ),
              ),
              TileGroup([
                row(
                  value == null ? 'active_products' : 'inventory_at_cost',
                  Icons.inventory_2_outlined,
                  () => context.go('/stock'),
                  amount: value == null ? '$total' : moneyTotal(value),
                ),
                row(
                  'low_stock',
                  Icons.trending_down_rounded,
                  () => stock('low'),
                  amount: '$low',
                  tone: colors.tertiary,
                ),
                row(
                  'out_of_stock',
                  Icons.remove_shopping_cart_outlined,
                  () => stock('out'),
                  amount: '$out',
                  tone: colors.error,
                ),
              ]),
              SectionLabel(t('other_actions')),
              TileGroup([
                row(
                  'suppliers',
                  Icons.local_shipping_outlined,
                  () => show(const SuppliersScreen()),
                ),
                row(
                  'udhaar',
                  Icons.account_balance_wallet_outlined,
                  () => show(const UdhaarDashboardScreen()),
                ),
                row(
                  'dashboard',
                  Icons.insights_rounded,
                  () => show(const BusinessDashboardScreen()),
                ),
                row('reports', Icons.pie_chart_outline_rounded, () => show(const ReportsScreen())),
                row(
                  'smart_tools',
                  Icons.auto_awesome_outlined,
                  () => show(const SmartToolsScreen()),
                ),
                row('look_up_product', Icons.search, () => context.go('/products')),
                row(
                  'categories',
                  Icons.category_outlined,
                  () => show(const ManagementScreen(team: false)),
                ),
              ]),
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
    final lang = ref.watch(langProvider);
    final user = ref.watch(apiProvider).user;
    if (user == null) return const SizedBox.shrink();
    final upi = ref.watch(upiProvider);
    String t(String key) => tr(lang, key);
    Widget action(String key, IconData icon, VoidCallback tap, {String? subtitle}) => ListTile(
      leading: TileIcon(icon, size: 36),
      title: Text(t(key)),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded, size: 19),
      onTap: tap,
    );
    Widget tile(String key, IconData icon, Widget page) =>
        action(key, icon, () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
      children: [
        StorePanel(
          shop: false,
          child: Row(
            children: [
              const StoreMark(size: 50),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: Theme.of(context).textTheme.titleLarge!.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@${user.username}  ·  ${user.role}',
                      style: const TextStyle(color: brass, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SectionLabel(t('store_admin')),
        TileGroup([
          tile('categories', Icons.category_outlined, const ManagementScreen(team: false)),
          if (user.owner) tile('team', Icons.group_outlined, const ManagementScreen(team: true)),
          tile('my_devices', Icons.devices_rounded, const Records()),
          if (user.owner)
            tile('activity_log', Icons.history_rounded, const Records(activity: true)),
        ]),
        SectionLabel(t('preferences_group')),
        TileGroup([
          ListTile(
            leading: const TileIcon(Icons.email_outlined, size: 36),
            title: const Text('Recovery email'),
            subtitle: Text(user.email ?? 'Tap to add email for OTP password reset'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final ctrl = TextEditingController(text: user.email ?? '');
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Recovery email'),
                  content: TextField(
                    controller: ctrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      hintText: 'you@gmail.com',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              );
              if (ok == true && ctrl.text.trim().isNotEmpty && context.mounted) {
                try {
                  await ref.read(apiProvider).updateEmail(ctrl.text);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Recovery email saved.')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(errorText(e))),
                    );
                  }
                }
              }
            },
          ),
          action(
            'upi_settings',
            Icons.qr_code_2_rounded,
            () => showUpiSettingsDialog(context, ref),
            subtitle: upi.isConfigured ? upi.upiId : t('not_set'),
          ),
          ListTile(
            leading: const TileIcon(Icons.translate_rounded, size: 36),
            title: Text(t('language')),
            trailing: Text(lang.nativeName),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<AppLang>(
                showSelectedIcon: false,
                segments: [
                  for (final l in AppLang.values)
                    ButtonSegment(value: l, label: Text(l.nativeName)),
                ],
                selected: {lang},
                onSelectionChanged: (value) => ref.read(langProvider.notifier).setLang(value.first),
              ),
            ),
          ),
          ListTile(
            leading: const TileIcon(Icons.dark_mode_outlined, size: 36),
            title: const Text('Appearance'),
            trailing: Text(
              switch (ref.watch(themeModeProvider)) {
                ThemeMode.dark => 'Dark',
                ThemeMode.system => 'Auto',
                ThemeMode.light => 'Light',
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_outlined, size: 17),
                    label: Text('Light'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_outlined, size: 17),
                    label: Text('Dark'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto_outlined, size: 17),
                    label: Text('Auto'),
                  ),
                ],
                selected: {ref.watch(themeModeProvider)},
                onSelectionChanged: (value) =>
                    ref.read(themeModeProvider.notifier).setMode(value.first),
              ),
            ),
          ),
        ]),
        SectionLabel(t('transactions_group')),
        TileGroup([
          tile('customers', Icons.groups_2_outlined, const CustomersScreen()),
          action('invoices', Icons.receipt_long_outlined, () => openInvoices(context)),
          tile('suppliers', Icons.local_shipping_outlined, const SuppliersScreen()),
          tile('purchases', Icons.shopping_bag_outlined, const PurchasesScreen()),
          tile('expenses', Icons.payments_outlined, const ExpensesScreen()),
          tile('udhaar', Icons.account_balance_wallet_outlined, const UdhaarDashboardScreen()),
        ]),
        SectionLabel(t('tools_group')),
        TileGroup([
          tile('dashboard', Icons.insights_rounded, const BusinessDashboardScreen()),
          tile('reports', Icons.pie_chart_outline_rounded, const ReportsScreen()),
          tile('smart_tools', Icons.auto_awesome_outlined, const SmartToolsScreen()),
          tile('notifications', Icons.notifications_none_rounded, const NotificationsScreen()),
          tile('sync_history', Icons.sync_rounded, const SyncHistoryScreen()),
        ]),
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
  void reload() => setState(() {
    records = load();
  });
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
