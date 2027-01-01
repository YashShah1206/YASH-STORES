import 'brand.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'api.dart';
import 'catalog.dart';
import 'l10n.dart';
import 'overview.dart';
import 'billing.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: StoreApp()));
}

final routerProvider = Provider<GoRouter>((ref) {
  final api = ref.watch(apiProvider);
  final router = GoRouter(
    refreshListenable: api,
    initialLocation: '/login',
    redirect: (context, state) {
      if (api.user == null) return state.uri.path == '/login' ? null : '/login';
      if (state.uri.path == '/login') {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      for (final path in ['/home', '/products', '/stock', '/settings'])
        GoRoute(path: path, builder: (_, _) => Home(path)),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class StoreApp extends ConsumerWidget {
  const StoreApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Kamlesh Stores',
    debugShowCheckedModeBanner: false,
    theme: storeTheme(Brightness.light),
    darkTheme: storeTheme(Brightness.dark),
    themeMode: ref.watch(themeModeProvider),
    routerConfig: ref.watch(routerProvider),
  );
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final username = TextEditingController();
  final password = TextEditingController();
  final device = TextEditingController(text: 'Android phone');
  bool busy = true;
  bool obscure = true;
  bool editDevice = false;
  String? error;

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      await ref.read(apiProvider).restore();
    } catch (e) {
      error = errorText(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> login() async {
    if (busy) return;
    if (username.text.trim().isEmpty || password.text.isEmpty || device.text.trim().isEmpty) {
      setState(() => error = tr(ref.read(langProvider), 'check_sign_in'));
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(apiProvider).login(username.text, password.text, device.text);
    } catch (e) {
      error = errorText(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    device.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = ref.watch(langProvider);
    String t(String key) => tr(lang, key);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StorePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const StoreMark(size: 60),
                              const Spacer(),
                              PopupMenuButton<AppLang>(
                                tooltip: t('language'),
                                initialValue: lang,
                                onSelected: ref.read(langProvider.notifier).setLang,
                                itemBuilder: (_) => [
                                  for (final l in AppLang.values)
                                    PopupMenuItem(value: l, child: Text(l.nativeName)),
                                ],
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.language_rounded,
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        lang.nativeName,
                                        style: const TextStyle(color: Colors.white),
                                      ),
                                      const Icon(Icons.arrow_drop_down, color: Colors.white),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 32),
                          Text(
                            t('app_name'),
                            style: theme.textTheme.headlineMedium!.copyWith(
                              color: Colors.white,
                              shadows: const [Shadow(color: ink, blurRadius: 8)],
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            t('store_type'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: brass,
                              letterSpacing: .5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    Text(t('welcome'), style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 5),
                    Text(
                      t('login_hint'),
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    TextField(
                      controller: username,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: t('username_label'),
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: password,
                      obscureText: obscure,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => login(),
                      decoration: InputDecoration(
                        labelText: t('password_label'),
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          tooltip: t(obscure ? 'show_password' : 'hide_password'),
                          onPressed: () => setState(() => obscure = !obscure),
                          icon: Icon(
                            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
                      ),
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: busy ? null : login,
                      child: busy
                          ? const SizedBox.square(
                              dimension: 21,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(t('login_action')),
                                const SizedBox(width: 10),
                                const Icon(Icons.arrow_forward_rounded, size: 19),
                              ],
                            ),
                    ),
                    const SizedBox(height: 10),
                    if (editDevice)
                      TextField(
                        controller: device,
                        decoration: InputDecoration(
                          labelText: t('device_label'),
                          prefixIcon: const Icon(Icons.smartphone_rounded),
                        ),
                        onSubmitted: (_) => login(),
                      )
                    else
                      TextButton.icon(
                        onPressed: () => setState(() => editDevice = true),
                        icon: const Icon(Icons.smartphone_rounded, size: 17),
                        label: Text(
                          '${t('device_label')}  ·  ${device.text}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Home extends ConsumerWidget {
  const Home(this.path, {super.key});
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    final lang = ref.watch(langProvider);
    final user = api.user;
    if (user == null) return const SizedBox.shrink();
    final paths = ['/home', '/products', '/billing', '/stock', '/settings'];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const StoreMark(size: 38),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                {
                  '/home': tr(lang, 'app_name'),
                  '/products': tr(lang, 'nav_products'),
                  '/stock': tr(lang, 'nav_stock'),
                  '/settings': tr(lang, 'nav_settings'),
                }[path]!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Account',
            icon: CircleAvatar(
              radius: 18,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Text(
                user.name.trim().isEmpty ? 'K' : user.name.trim().characters.first.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (dialog) => AlertDialog(
                  title: Text(user.name),
                  content: Text('@${user.username}  ·  ${user.role}\n\nSign out of this phone?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              );
              if (confirm == true && context.mounted) {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await api.logout();
                } catch (_) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Signed out here. Server revocation could not be confirmed.'),
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: switch (path) {
        '/home' => const Overview(),
        '/stock' => const CatalogScreen(inventory: true),
        '/settings' => const SettingsScreen(),
        _ => const CatalogScreen(),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: paths.indexOf(path),
        onDestinationSelected: (index) {
          if (paths[index] == '/billing') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const BillingScreen()));
          } else {
            context.go(paths[index]);
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: tr(lang, 'nav_home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.inventory_2_outlined),
            selectedIcon: const Icon(Icons.inventory_2_rounded),
            label: tr(lang, 'nav_products'),
          ),
          NavigationDestination(
            icon: Container(
              width: 54,
              height: 36,
              decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.receipt_long_rounded, color: brass, size: 22),
            ),
            selectedIcon: const Icon(Icons.point_of_sale_rounded),
            label: tr(lang, 'nav_billing'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.warehouse_outlined),
            selectedIcon: const Icon(Icons.warehouse_rounded),
            label: tr(lang, 'nav_stock'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.tune_outlined),
            selectedIcon: const Icon(Icons.tune_rounded),
            label: tr(lang, 'nav_settings'),
          ),
        ],
      ),
    );
  }
}
