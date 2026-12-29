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

  ThemeData theme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    const emerald = Color(0xFF0B4F3A);
    const gold = Color(0xFFC99A2E);
    final colors = ColorScheme.fromSeed(
      seedColor: emerald,
      brightness: brightness,
      primary: isDark ? const Color(0xFF4FB28F) : emerald,
      secondary: isDark ? const Color(0xFFE0B85A) : gold,
    );
    final bg = isDark ? const Color(0xFF0E1512) : const Color(0xFFF3F6F4);
    final cardBg = isDark ? const Color(0xFF17221E) : Colors.white;
    final outline = isDark ? const Color(0xFF283A33) : const Color(0xFFDDE5E1);
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarThemeData(
        backgroundColor: isDark ? const Color(0xFF131D19) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0E2920),
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: cardBg,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: outline),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: cardBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: BorderSide(color: outline, width: 1.2),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF131D19) : Colors.white,
        indicatorColor: isDark ? emerald.withValues(alpha: 0.45) : const Color(0xFFDCEEE7),
        elevation: 2,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11.5,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: outline, thickness: 1),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Kamlesh Stores',
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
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
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(26),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0B4F3A), Color(0xFF147254)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFC99A2E), width: 1.8),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0B4F3A).withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: Color(0xFFF6E3AD),
                        size: 36,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Kamlesh Stores',
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Wholesale & Retail Business Suite',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: username,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: password,
                    obscureText: obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => obscure = !obscure),
                        icon: Icon(
                          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: device,
                    decoration: const InputDecoration(
                      labelText: 'Device name',
                      prefixIcon: Icon(Icons.phone_android),
                    ),
                    onSubmitted: (_) => login(),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: busy ? null : login,
                    child: busy
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Sign in'),
                  ),
                ],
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
        title: Text(
          {
            '/home': tr(lang, 'app_name'),
            '/products': tr(lang, 'nav_products'),
            '/stock': tr(lang, 'nav_stock'),
            '/settings': tr(lang, 'nav_settings'),
          }[path]!,
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle_outlined),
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
            icon: const Icon(Icons.point_of_sale_outlined),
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
