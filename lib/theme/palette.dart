// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import 'look.dart';

/// All colours the app uses, for one light/dark mode and one [Look] (theme + Pure black).
///
/// [accent] is the theme's own colour (buttons, selections, the logo).
/// [mint] / [coral] / [amber] are money colours (in, over budget, due soon) and are the same in every
/// theme. All of them are soft on purpose: one quiet accent, nothing loud.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.textDim,
    required this.textFaint,
    required this.mint,
    required this.mintSoft,
    required this.coral,
    required this.amber,
    required this.sky,
    required this.violet,
    required this.onMint,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    this.look = const Look(),
  });

  final Color bg, surface, surface2, line, text, textDim, textFaint;
  final Color mint, mintSoft, coral, amber, sky, violet, onMint;
  final Color accent, accentSoft, onAccent;

  /// The effects chosen in Settings > Appearance (glow, glass, motion...).
  final Look look;

  /// Money and status colours, dark mode: pastel so they never shout on a dark screen.
  static const _moneyDark = (
    mint: Color(0xFF86E0BE),
    mintSoft: Color(0xFF22342D),
    coral: Color(0xFFF09A9A),
    amber: Color(0xFFE8C27A),
    sky: Color(0xFF8DC3F5),
    violet: Color(0xFFBBA6F7),
    onMint: Color(0xFF0E1A15),
  );

  /// Light mode: deeper shades so they stay readable on white.
  static const _moneyLight = (
    mint: Color(0xFF11774F),
    mintSoft: Color(0xFFDDF1E8),
    coral: Color(0xFFC2413F),
    amber: Color(0xFF9A6B00),
    sky: Color(0xFF1F6FB8),
    violet: Color(0xFF5E45C9),
    onMint: Color(0xFFFFFFFF),
  );

  /// The palette for a mode and a look.
  static Palette build(Brightness b, Look look) {
    final isDark = b == Brightness.dark;
    final t = look.theme.of(b);
    final m = isDark ? _moneyDark : _moneyLight;
    final black = isDark && look.pureBlack;
    final bg = black ? const Color(0xFF000000) : t.bg;
    return Palette(
      bg: bg,
      surface: black ? const Color(0xFF0E0F11) : t.surface,
      surface2: black ? const Color(0xFF17191C) : t.surface2,
      line: black ? const Color(0xFF212429) : t.line,
      text: t.text,
      textDim: t.textDim,
      textFaint: Color.lerp(t.textDim, bg, isDark ? .32 : .28)!,
      mint: m.mint,
      mintSoft: m.mintSoft,
      coral: m.coral,
      amber: m.amber,
      sky: m.sky,
      violet: m.violet,
      onMint: m.onMint,
      accent: t.accent,
      accentSoft: t.accentSoft,
      onAccent: t.onAccent,
      look: look,
    );
  }

  /// Default theme, dark and light (tests and previews).
  static final dark = build(Brightness.dark, const Look());
  static final light = build(Brightness.light, const Look());

  /// A category or plan colour made calm for this mode: less saturated, and lighter on dark /
  /// darker on light, so many of them on one screen still look quiet.
  Color soft(Color c) {
    final h = HSLColor.fromColor(c);
    final isDark = bg.computeLuminance() < .2;
    return h
        .withSaturation((h.saturation * (isDark ? .55 : .6)).clamp(0, 1))
        .withLightness(isDark ? (h.lightness * .5 + .4).clamp(.62, .8) : (h.lightness * .5 + .12).clamp(.3, .42))
        .toColor();
  }

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surface2: l(surface2, other.surface2),
      line: l(line, other.line),
      text: l(text, other.text),
      textDim: l(textDim, other.textDim),
      textFaint: l(textFaint, other.textFaint),
      mint: l(mint, other.mint),
      mintSoft: l(mintSoft, other.mintSoft),
      coral: l(coral, other.coral),
      amber: l(amber, other.amber),
      sky: l(sky, other.sky),
      violet: l(violet, other.violet),
      onMint: l(onMint, other.onMint),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      onAccent: l(onAccent, other.onAccent),
      look: t < .5 ? look : other.look,
    );
  }
}

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;

  /// Motion duration: zero when the phone asks for reduced motion or Appearance > Motion is Off,
  /// shorter when it is Calm.
  Duration motion(int ms) {
    if (MediaQuery.maybeDisableAnimationsOf(this) == true) return Duration.zero;
    return switch (Theme.of(this).extension<Palette>()?.look.motion ?? MotionLevel.full) {
      MotionLevel.full => Duration(milliseconds: ms),
      MotionLevel.calm => Duration(milliseconds: (ms * .6).round()),
      MotionLevel.off => Duration.zero,
    };
  }
}
