import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _storage = FlutterSecureStorage();
  static const _key = 'app_theme_mode_v1';

  @override
  ThemeMode build() {
    _load();
    return ThemeMode.light;
  }

  Future<void> _load() async {
    final saved = await _storage.read(key: _key);
    state = switch (saved) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final val = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await _storage.write(key: _key, value: val);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

const ink = Color(0xFF122D1C);
const jade = Color(0xFF15803D);
const brass = Color(0xFFF5B700);
const seaGlass = Color(0xFF56CC7E);
const brandDeep = Color(0xFF16793D);
const brandTeal = Color(0xFF28A75A);
const brandMint = Color(0xFF6FE092);

ThemeData storeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final surface = dark ? const Color(0xFF142119) : Colors.white;
  final bg = dark ? const Color(0xFF0C1510) : const Color(0xFFF1FAF4);
  final line = dark ? const Color(0xFF243B2D) : const Color(0xFFD2EBD9);
  final headerBg = dark ? const Color(0xB8173020) : const Color(0xB8D2F4DC);
  final headerLine = dark ? const Color(0x882E5E40) : const Color(0x8899D9AC);
  final accent = dark ? seaGlass : jade;
  final colors = ColorScheme.fromSeed(seedColor: const Color(0xFF22C55E), brightness: brightness)
      .copyWith(
        primary: accent,
        onPrimary: dark ? ink : Colors.white,
        secondary: brass,
        onSecondary: ink,
        surface: surface,
        surfaceContainerLow: dark ? const Color(0xFF18281E) : const Color(0xFFF7FCF8),
        onSurface: dark ? const Color(0xFFECF9F0) : ink,
        onSurfaceVariant: dark ? const Color(0xFF9AC0A6) : const Color(0xFF4A6B56),
        primaryContainer: dark ? const Color(0xFF1B3F28) : const Color(0xFFDAF4E2),
        onPrimaryContainer: dark ? const Color(0xFF8EF2B0) : const Color(0xFF126130),
        outlineVariant: line,
        secondaryContainer: dark ? const Color(0xFF3A3112) : const Color(0xFFFFF8D9),
        onSecondaryContainer: dark ? const Color(0xFFFFDE6B) : const Color(0xFF4D3B00),
        tertiary: dark ? const Color(0xFFFFD65A) : const Color(0xFFB45309),
      );
  final base = ThemeData(useMaterial3: true, colorScheme: colors);
  final type = base.textTheme;
  RoundedRectangleBorder shape(double radius) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: c, width: w),
  );
  const button = TextStyle(
    fontFamily: 'Roboto',
    fontWeight: FontWeight.w700,
    fontSize: 15,
    letterSpacing: 0,
  );
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    dividerColor: line,
    textTheme: type.copyWith(
      headlineLarge: type.headlineLarge!.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
      headlineMedium: type.headlineMedium!.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.8,
      ),
      headlineSmall: type.headlineSmall!.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.55),
      titleLarge: type.titleLarge!.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.4),
      titleMedium: type.titleMedium!.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.2),
      titleSmall: type.titleSmall!.copyWith(fontWeight: FontWeight.w700),
      bodySmall: type.bodySmall!.copyWith(color: colors.onSurfaceVariant),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: headerBg,
      foregroundColor: dark ? const Color(0xFFEAFBF0) : const Color(0xFF114223),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shadowColor: Colors.transparent,
      centerTitle: false,
      toolbarHeight: 62,
      shape: Border(bottom: BorderSide(color: headerLine)),
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        color: dark ? const Color(0xFFEAFBF0) : const Color(0xFF114223),
        fontWeight: FontWeight.w800,
        fontSize: 20,
        letterSpacing: -.45,
      ),
      actionsIconTheme: IconThemeData(
        color: dark ? const Color(0xFF8EF2B0) : const Color(0xFF166534),
        size: 22,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: dark ? const Color(0xFF17271D) : const Color(0xFFFCFFFD),
      prefixIconColor: accent,
      suffixIconColor: colors.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: field(line),
      enabledBorder: field(line),
      focusedBorder: field(accent, 1.8),
      errorBorder: field(colors.error),
      focusedErrorBorder: field(colors.error, 1.8),
      hintStyle: TextStyle(fontFamily: 'Roboto', color: colors.onSurfaceVariant, fontSize: 14),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: shape(22).copyWith(side: BorderSide(color: line)),
      margin: const EdgeInsets.symmetric(vertical: 5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: shape(16),
        textStyle: button,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: shape(16),
        side: BorderSide(color: line, width: 1.3),
        textStyle: button,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        backgroundColor: dark ? const Color(0xFF17271D) : const Color(0xFFF6FCF8),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: colors.onPrimary,
      shape: shape(20),
      elevation: 2,
      extendedTextStyle: button,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: accent,
      shape: shape(16),
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: colors.onSurface,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 13,
        height: 1.45,
        color: colors.onSurfaceVariant,
      ),
    ),
    dialogTheme: DialogThemeData(shape: shape(26), backgroundColor: surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surface, showDragHandle: true),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: shape(16)),
    chipTheme: ChipThemeData(
      shape: shape(999),
      side: BorderSide(color: line),
      backgroundColor: dark ? const Color(0xFF17271D) : const Color(0xFFF5FCF7),
      selectedColor: colors.primaryContainer,
      labelStyle: TextStyle(
        fontFamily: 'Roboto',
        fontWeight: FontWeight.w600,
        color: colors.onSurface,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(shape(16)),
        side: WidgetStatePropertyAll(BorderSide(color: line)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? colors.primaryContainer : surface,
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 74,
      backgroundColor: dark ? const Color(0xEB132119) : const Color(0xEBF6FCF8),
      indicatorColor: colors.primaryContainer,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Roboto',
          fontSize: 11.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? accent : colors.onSurfaceVariant,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1),
  );
}

class StoreMark extends StatelessWidget {
  const StoreMark({super.key, this.size = 40, this.onInvoice = false});
  final double size;
  final bool onInvoice;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: onInvoice
        ? null
        : BoxDecoration(color: ink, borderRadius: BorderRadius.circular(size * .28)),
    child: CustomPaint(painter: _Mark(onInvoice)),
  );
}

class _Mark extends CustomPainter {
  const _Mark(this.onInvoice);
  final bool onInvoice;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 86);
    canvas.drawPath(
      Path()
        ..moveTo(19, 19)
        ..lineTo(32, 13)
        ..lineTo(32, 65)
        ..lineTo(19, 71)
        ..close(),
      Paint()..color = onInvoice ? Colors.white : const Color(0xFFF8D58E),
    );
    canvas.drawPath(
      Path()
        ..moveTo(36, 33)
        ..lineTo(54, 14)
        ..lineTo(70, 14)
        ..lineTo(42, 44)
        ..lineTo(36, 50)
        ..close(),
      Paint()..color = onInvoice ? Colors.white : const Color(0xFFFFDF9B),
    );
    canvas.drawPath(
      Path()
        ..moveTo(45, 45)
        ..lineTo(71, 71)
        ..lineTo(53, 71)
        ..lineTo(36, 53)
        ..close(),
      Paint()..color = onInvoice ? const Color(0xffc3e9f4) : const Color(0xFFE5AB52),
    );
    canvas.drawPath(
      Path()
        ..moveTo(55, 42)
        ..lineTo(63, 34)
        ..lineTo(71, 42)
        ..lineTo(63, 50)
        ..close(),
      Paint()..color = const Color(0xFF7CD9C2),
    );
  }

  @override
  bool shouldRepaint(_Mark oldDelegate) => onInvoice != oldDelegate.onInvoice;
}

// Fine line drawing of a shopfront, shared by the welcome screen and daily totals.
class _Shopfront extends CustomPainter {
  const _Shopfront();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width - 162, size.height - 144);
    final lines = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeJoin = StrokeJoin.round
      ..color = seaGlass.withValues(alpha: .42);
    void rect(double x, double y, double w, double h) =>
        canvas.drawRect(Rect.fromLTWH(x, y, w, h), lines);
    void line(double x, double y, double a, double b) =>
        canvas.drawLine(Offset(x, y), Offset(a, b), lines);
    for (var i = 0; i < 8; i++) {
      canvas.drawCircle(
        const Offset(100, 95),
        78 + i * 7.0,
        Paint()
          ..color = seaGlass.withValues(alpha: .075)
          ..style = PaintingStyle.stroke,
      );
    }
    rect(34, 35, 104, 20);
    rect(40, 40, 92, 10);
    for (int i = 0; i < 7; i++) {
      final x = 34 + 104 * i / 7, y = 24 + 124 * i / 7;
      final roof = Path()
        ..moveTo(x, 55)
        ..lineTo(x + 104 / 7, 55)
        ..lineTo(y + 124 / 7, 74)
        ..quadraticBezierTo(y + 62 / 7, 86, y, 74)
        ..close();
      if (i.isEven) canvas.drawPath(roof, Paint()..color = brass.withValues(alpha: .22));
      canvas.drawPath(roof, lines);
    }
    line(34, 80, 34, 124);
    line(138, 80, 138, 124);
    rect(42, 85, 48, 30);
    rect(99, 85, 29, 39);
    line(113, 85, 113, 124);
    for (var i = 0; i < 3; i++) {
      line(48 + i * 8, 101, 56 + i * 8, 92);
    }
    line(19, 125, 159, 125);
    line(28, 130, 150, 130);
    lines.color = brass.withValues(alpha: .60);
    line(49, 45, 123, 45);
    line(66, 26, 72, 26);
    line(69, 23, 69, 29);
    line(133, 12, 143, 12);
    line(138, 7, 138, 17);
  }

  @override
  bool shouldRepaint(_Shopfront oldDelegate) => false;
}

class CasualHeaderBackdrop extends StatelessWidget {
  const CasualHeaderBackdrop({super.key});
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [Color(0xD8153323), Color(0xBC1B422C), Color(0x9E102519)]
                      : const [Color(0xD4C9F3D6), Color(0xB8DEF8E6), Color(0x9CF0FBF3)],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
            Positioned(
              right: -18,
              top: -22,
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (dark ? seaGlass : const Color(0xFF4ADE80)).withValues(
                    alpha: dark ? .14 : .22,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 76,
              bottom: -24,
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (dark ? brandMint : Colors.white).withValues(alpha: dark ? .10 : .38),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StorePanel extends StatelessWidget {
  const StorePanel({
    required this.child,
    super.key,
    this.shop = true,
    this.onTap,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final bool shop;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
    color: brandDeep,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF16793D), Color(0xFF239B53), Color(0xFF3CC26C)],
          stops: [0.0, 0.56, 1.0],
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            // Soft casual floating green-white bubbles
            Positioned(
              right: -24,
              top: -28,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: .10),
                ),
              ),
            ),
            Positioned(
              left: -18,
              bottom: -34,
              child: Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFBDF7CE).withValues(alpha: .14),
                ),
              ),
            ),
            if (shop) const Positioned.fill(child: CustomPaint(painter: _Shopfront())),
            if (shop)
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xD8157239), Color(0x99208F4C), Color(0x003CC26C)],
                      stops: [0, .5, .9],
                    ),
                  ),
                ),
              ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    ),
  );
}

class TileIcon extends StatelessWidget {
  const TileIcon(this.icon, {this.tone, this.size = 40, super.key});
  final IconData icon;
  final Color? tone;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dark = c.brightness == Brightness.dark;
    final color = tone ?? c.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? .20 : .12),
        borderRadius: BorderRadius.circular(size * .36),
        border: Border.all(color: color.withValues(alpha: dark ? .26 : .14)),
      ),
      child: Icon(icon, color: color, size: size * .54),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.title, {this.trailing, super.key});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 0, 9),
    child: Row(
      children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
        ?trailing,
      ],
    ),
  );
}

class TileGroup extends StatelessWidget {
  const TileGroup(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    margin: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 68),
          children[i],
        ],
      ],
    ),
  );
}

class RecordTile extends StatelessWidget {
  const RecordTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TileIcon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DefaultTextStyle(style: Theme.of(context).textTheme.titleMedium!, child: title),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    DefaultTextStyle(
                      style: Theme.of(context).textTheme.bodySmall!,
                      child: subtitle!,
                    ),
                  ],
                  if (trailing != null) ...[
                    const SizedBox(height: 8),
                    DefaultTextStyle(
                      style: Theme.of(context).textTheme.labelLarge!.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      child: trailing!,
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    ),
  );
}
