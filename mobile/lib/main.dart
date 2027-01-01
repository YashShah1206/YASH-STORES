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
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final lang = ref.watch(langProvider);
    String t(String key) => tr(lang, key);
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Fresh light-green casual curved hero header
            Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF167F3F), Color(0xFF28A75A), Color(0xFF52CE7C)],
                  stops: [0.0, 0.54, 1.0],
                ),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF22C55E).withValues(alpha: dark ? .18 : .22),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -36,
                    top: -32,
                    child: Container(
                      width: 156,
                      height: 156,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: .12),
                      ),
                    ),
                  ),
                  Positioned(
                    left: -28,
                    bottom: -44,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFC5F9D5).withValues(alpha: .18),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 64,
                    bottom: 26,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: .14),
                      ),
                    ),
                  ),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 16, 22, 54),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .18),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: Colors.white.withValues(alpha: .28)),
                                ),
                                child: const StoreMark(size: 46),
                              ),
                              const Spacer(),
                              PopupMenuButton<AppLang>(
                                tooltip: t('language'),
                                initialValue: lang,
                                onSelected: ref.read(langProvider.notifier).setLang,
                                itemBuilder: (_) => [
                                  for (final l in AppLang.values)
                                    PopupMenuItem(value: l, child: Text(l.nativeName)),
                                ],
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .20),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: Colors.white.withValues(alpha: .32)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.language_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        lang.nativeName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          Text(
                            t('app_name'),
                            style: theme.textTheme.headlineLarge?.copyWith(
                              color: Colors.white,
                              fontSize: 30,
                              letterSpacing: -.6,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              t('store_type'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFF0FDF4),
                                letterSpacing: .3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Elevated overlapping sign-in card
            Transform.translate(
              offset: const Offset(0, -28),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: colors.outlineVariant),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: dark ? .35 : .07),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(t('welcome'), style: theme.textTheme.headlineSmall),
                          const SizedBox(height: 4),
                          Text(
                            t('login_hint'),
                            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13.5),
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
                          const SizedBox(height: 14),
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
                                  obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ForgotPasswordScreen(
                                          initialIdentifier: username.text.trim(),
                                        ),
                                      ),
                                    ),
                              child: const Text(
                                'Forgot password?',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          if (error != null)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: colors.errorContainer.withValues(alpha: .55),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                error!,
                                style: TextStyle(
                                  color: colors.error,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          FilledButton(
                            onPressed: busy ? null : login,
                            child: busy
                                ? const SizedBox.square(
                                    dimension: 21,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(t('login_action')),
                                      const SizedBox(width: 8),
                                      const Icon(Icons.arrow_forward_rounded, size: 19),
                                    ],
                                  ),
                          ),
                          const SizedBox(height: 12),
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
                            Center(
                              child: TextButton.icon(
                                onPressed: () => setState(() => editDevice = true),
                                icon: const Icon(Icons.smartphone_rounded, size: 16),
                                label: Text(
                                  '${t('device_label')}  ·  ${device.text}',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_user_outlined, size: 15, color: colors.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Encrypted cloud sync · Shared shop data',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialIdentifier = ''});
  final String initialIdentifier;
  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordState();
}

class _ForgotPasswordState extends ConsumerState<ForgotPasswordScreen> {
  late final identifier = TextEditingController(text: widget.initialIdentifier);
  final otp = TextEditingController();
  final newPassword = TextEditingController();
  final confirm = TextEditingController();
  bool otpSent = false;
  bool busy = false;
  bool obscure = true;
  String? error;
  String? info;

  @override
  void dispose() {
    identifier.dispose();
    otp.dispose();
    newPassword.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> sendOtp() async {
    final id = identifier.text.trim();
    if (id.isEmpty) {
      setState(() => error = 'Enter your username or registered email.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      final msg = await ref.read(apiProvider).forgotPassword(id);
      if (mounted) {
        setState(() {
          otpSent = true;
          info = msg;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reset() async {
    final code = otp.text.trim();
    final pass = newPassword.text;
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => error = 'Enter the 6-digit OTP from your email.');
      return;
    }
    if (pass.length < 12 || pass.length > 128) {
      setState(() => error = 'New password must be 12–128 characters.');
      return;
    }
    if (pass != confirm.text) {
      setState(() => error = 'Passwords do not match.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final msg = await ref.read(apiProvider).resetPassword(identifier.text, code, pass);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      otpSent ? Icons.mark_email_read_outlined : Icons.lock_reset_rounded,
                      size: 46,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      otpSent ? 'Enter OTP & new password' : 'Recover via email OTP',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      otpSent
                          ? 'Check your registered email inbox (and spam folder) for the 6-digit OTP.'
                          : 'Enter your username or recovery email. We will send a 6-digit OTP to your email.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: identifier,
                      enabled: !otpSent && !busy,
                      autocorrect: false,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Username or email',
                        prefixIcon: Icon(Icons.alternate_email_rounded),
                      ),
                    ),
                    if (otpSent) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: otp,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: '6-digit OTP',
                          counterText: '',
                          prefixIcon: Icon(Icons.pin_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: newPassword,
                        obscureText: obscure,
                        decoration: InputDecoration(
                          labelText: 'New password (12+ characters)',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => obscure = !obscure),
                            icon: Icon(
                              obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: confirm,
                        obscureText: obscure,
                        decoration: const InputDecoration(
                          labelText: 'Confirm new password',
                          prefixIcon: Icon(Icons.check_circle_outline_rounded),
                        ),
                      ),
                    ],
                    if (info != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          info!,
                          style: TextStyle(color: colors.primary, fontWeight: FontWeight.w600),
                        ),
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: TextStyle(color: colors.error, fontWeight: FontWeight.w600),
                        ),
                      ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: busy ? null : (otpSent ? reset : sendOtp),
                      child: busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(otpSent ? 'Reset password' : 'Send OTP'),
                    ),
                    if (otpSent)
                      TextButton(
                        onPressed: busy ? null : sendOtp,
                        child: const Text('Resend OTP'),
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
        backgroundColor: Colors.transparent,
        flexibleSpace: const CasualHeaderBackdrop(),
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
