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

const ink = Color(0xFF0F172A);
const jade = Color(0xFF0C831F);
const brass = Color(0xFFF2B705);
const seaGlass = Color(0xFF53C265);
const brandDeep = Color(0xFF091E38);
const brandTeal = Color(0xFF005D69);
const brandMint = Color(0xFF1FC7B5);

ThemeData storeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final surface = dark ? const Color(0xFF161C22) : Colors.white;
  final bg = dark ? const Color(0xFF0D1117) : const Color(0xFFF5F7FA);
  final line = dark ? const Color(0xFF28313A) : const Color(0xFFE6EBF0);
  final accent = dark ? seaGlass : jade;
  final colors = ColorScheme.fromSeed(seedColor: jade, brightness: brightness).copyWith(
    primary: accent,
    onPrimary: dark ? ink : Colors.white,
    secondary: brass,
    onSecondary: ink,
    surface: surface,
    surfaceContainerLow: surface,
    onSurface: dark ? const Color(0xFFF1F5F9) : ink,
    onSurfaceVariant: dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
    primaryContainer: dark ? const Color(0xFF14351C) : const Color(0xFFE6F4EA),
    onPrimaryContainer: dark ? seaGlass : jade,
    outlineVariant: line,
    secondaryContainer: dark ? const Color(0xFF3A2F0F) : const Color(0xFFFEF6DC),
    onSecondaryContainer: dark ? brass : ink,
    tertiary: dark ? brass : const Color(0xFFB45309),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: colors);
  final type = base.textTheme;
  RoundedRectangleBorder shape(double radius) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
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
      backgroundColor: surface,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 1,
      shadowColor: Colors.black.withValues(alpha: dark ? .4 : .06),
      centerTitle: false,
      toolbarHeight: 62,
      shape: Border(bottom: BorderSide(color: line)),
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        color: colors.onSurface,
        fontWeight: FontWeight.w800,
        fontSize: 20,
        letterSpacing: -.45,
      ),
      actionsIconTheme: IconThemeData(color: colors.onSurface, size: 22),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: surface,
      prefixIconColor: accent,
      suffixIconColor: colors.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: field(line),
      enabledBorder: field(line),
      focusedBorder: field(accent, 1.7),
      errorBorder: field(colors.error),
      focusedErrorBorder: field(colors.error, 1.7),
      hintStyle: TextStyle(fontFamily: 'Roboto', color: colors.onSurfaceVariant, fontSize: 14),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: shape(18).copyWith(side: BorderSide(color: line)),
      margin: const EdgeInsets.symmetric(vertical: 5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: shape(15),
        textStyle: button,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: shape(14),
        side: BorderSide(color: line, width: 1.3),
        textStyle: button,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        backgroundColor: surface,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: colors.onPrimary,
      shape: shape(18),
      elevation: 3,
      extendedTextStyle: button,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: accent,
      shape: shape(14),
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
    dialogTheme: DialogThemeData(shape: shape(24), backgroundColor: surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surface, showDragHandle: true),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: shape(14)),
    chipTheme: ChipThemeData(
      shape: shape(12),
      side: BorderSide(color: line),
      backgroundColor: surface,
      selectedColor: colors.primaryContainer,
      labelStyle: TextStyle(
        fontFamily: 'Roboto',
        fontWeight: FontWeight.w600,
        color: colors.onSurface,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(shape(14)),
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
      backgroundColor: surface,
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
    color: ink,
    borderRadius: BorderRadius.circular(23),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [brandDeep, Color(0xFF0D3356), brandTeal],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            if (shop) const Positioned.fill(child: CustomPaint(painter: _Shopfront())),
            if (shop)
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xEE091E38), Color(0xC80D3356), Color(0x10005D69)],
                      stops: [0, .5, .88],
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
    final color = tone ?? c.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: c.brightness == Brightness.dark ? .19 : .1),
        borderRadius: BorderRadius.circular(size * .32),
      ),
      child: Icon(icon, color: color, size: size * .55),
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
