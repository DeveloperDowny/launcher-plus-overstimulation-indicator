import 'package:material_ui/material_ui.dart';

/// The website's colours, light and dark.
class Palette extends ThemeExtension<Palette> {
  final Color bg, card, text, muted, line, accent, calm, steady, loaded, frayed; // launcher
  final Color grid, axis, ink2, added, removed, neutral, night, work; // report
  final List<Color> chartBands; // calm, steady, loaded, frayed in the report
  const Palette({required this.bg, required this.card, required this.text, required this.muted, required this.line, required this.accent, required this.calm,
    required this.steady, required this.loaded, required this.frayed, required this.grid, required this.axis, required this.ink2, required this.added,
    required this.removed, required this.neutral, required this.night, required this.work, required this.chartBands});
  static const _bands = [Color(0xff0ca30c), Color(0xfffab219), Color(0xffec835a), Color(0xffd03b3b)];
  static const light = Palette(bg: Color(0xfff6f7f9), card: Color(0xffffffff), text: Color(0xff111827), muted: Color(0xff6b7280), line: Color(0xffe5e7eb),
    accent: Color(0xff4f46e5), calm: Color(0xff16a34a), steady: Color(0xff0891b2), loaded: Color(0xffd97706), frayed: Color(0xffdc2626),
    grid: Color(0xffe1e0d9), axis: Color(0xffc3c2b7), ink2: Color(0xff52514e), added: Color(0xffe34948), removed: Color(0xff2a78d6), neutral: Color(0xff898781),
    night: Color(0x0d0b0b0b), work: Color(0xff6250d6), chartBands: _bands);
  static const dark = Palette(bg: Color(0xff0f1115), card: Color(0xff1a1d24), text: Color(0xfff3f4f6), muted: Color(0xff9ca3af), line: Color(0xff2a2e38),
    accent: Color(0xff818cf8), calm: Color(0xff16a34a), steady: Color(0xff0891b2), loaded: Color(0xffd97706), frayed: Color(0xffdc2626),
    grid: Color(0xff2a2e38), axis: Color(0xff454a56), ink2: Color(0xffc3c2b7), added: Color(0xffe66767), removed: Color(0xff3987e5), neutral: Color(0xff898781),
    night: Color(0x0dffffff), work: Color(0xff9085e9), chartBands: _bands);

  Color band(String name) => switch (name) { 'calm' => calm, 'steady' => steady, 'loaded' => loaded, _ => frayed };
  Color chartBand(String name) => chartBands[const ['calm', 'steady', 'loaded', 'frayed'].indexOf(name)];
  Color kind(num weight) => weight > 0 ? added : weight < 0 ? removed : neutral;
  @override
  Palette copyWith() => this;
  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : other ?? this;
}

extension PaletteOf on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

ThemeData themeOf(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  final radius = BorderRadius.circular(10);
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(seedColor: p.accent, brightness: brightness).copyWith(primary: p.accent, surface: p.bg, onSurface: p.text, error: p.frayed),
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
    textTheme: ThemeData(brightness: brightness).textTheme.apply(bodyColor: p.text, displayColor: p.text),
    inputDecorationTheme: InputDecorationTheme(isDense: true, filled: true, fillColor: p.bg, hintStyle: TextStyle(color: p.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: radius), enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: p.line)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: p.accent, width: 2))),
  );
}

// ---------- shared pieces ----------
class Panel extends StatelessWidget {
  final Widget child;
  const Panel({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: context.pal.card, border: Border.all(color: context.pal.line), borderRadius: BorderRadius.circular(12)), child: child);
}

class Heading extends StatelessWidget {
  final String text;
  const Heading(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 5), child: Semantics(header: true,
        child: Text(text.toUpperCase(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: .5, color: context.pal.muted))));
}

class Muted extends StatelessWidget {
  final String text;
  final double size;
  const Muted(this.text, {super.key, this.size = 13});
  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(fontSize: size, color: context.pal.muted));
}

/// A small button: filled for the main choice, outlined otherwise.
class Pill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool main;
  const Pill(this.label, {super.key, required this.onTap, this.main = false});
  @override
  Widget build(BuildContext context) {
    final p = context.pal, shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    const size = Size(40, 40), pad = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
    return main
        ? FilledButton(onPressed: onTap, style: FilledButton.styleFrom(minimumSize: size, padding: pad, shape: shape, foregroundColor: Colors.white), child: Text(label))
        : OutlinedButton(onPressed: onTap, style: OutlinedButton.styleFrom(minimumSize: size, padding: pad, shape: shape, foregroundColor: p.accent, side: BorderSide(color: p.line)), child: Text(label));
  }
}

class Chips extends StatelessWidget {
  final List<Widget> children;
  const Chips(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 0, children: children));
}

class WideButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  const WideButton(this.label, {super.key, required this.onTap, this.color});
  @override
  Widget build(BuildContext context) => SizedBox(width: double.infinity, child: FilledButton(onPressed: onTap,
        style: FilledButton.styleFrom(backgroundColor: color ?? context.pal.accent, foregroundColor: Colors.white, disabledBackgroundColor: (color ?? context.pal.accent).withValues(alpha: .45),
          disabledForegroundColor: Colors.white, minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        child: Text(label, textAlign: TextAlign.center)));
}
