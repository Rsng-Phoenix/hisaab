// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import 'look.dart';

/// All colours the app uses, for one light/dark mode and one [Look] (accent + background).
///
/// [accent] is the app's own colour (buttons, selections, the logo) and follows the palette.
/// [mint] / [coral] are money colours (in / out, owed to you / you owe) and never change.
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

  static const dark = Palette(
    bg: Color(0xFF0B0D11),
    surface: Color(0xFF14171D),
    surface2: Color(0xFF1C2028),
    line: Color(0xFF262B35),
    text: Color(0xFFEEF1F5),
    textDim: Color(0xFF9099A8),
    textFaint: Color(0xFF5C6473),
    mint: Color(0xFF3BE3A6),
    mintSoft: Color(0xFF173A2F),
    coral: Color(0xFFFF6B6B),
    amber: Color(0xFFFFC857),
    sky: Color(0xFF5AB4FF),
    violet: Color(0xFFA594FF),
    onMint: Color(0xFF04130D),
    accent: Color(0xFF3BE3A6),
    accentSoft: Color(0xFF173A2F),
    onAccent: Color(0xFF04130D),
  );

  static const light = Palette(
    bg: Color(0xFFF4F5F7),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFECEEF2),
    line: Color(0xFFDDE1E8),
    text: Color(0xFF0E1116),
    textDim: Color(0xFF5B6473),
    textFaint: Color(0xFF9AA2AF),
    mint: Color(0xFF0DA673),
    mintSoft: Color(0xFFD5F5E9),
    coral: Color(0xFFE5484D),
    amber: Color(0xFFC98A00),
    sky: Color(0xFF2B86E0),
    violet: Color(0xFF6E5BE8),
    onMint: Color(0xFFFFFFFF),
    accent: Color(0xFF0DA673),
    accentSoft: Color(0xFFD5F5E9),
    onAccent: Color(0xFFFFFFFF),
  );

  /// The palette for a mode and a look. Default look = exactly [dark] / [light].
  static Palette build(Brightness b, Look look) {
    final isDark = b == Brightness.dark;
    final base = isDark ? dark : light;
    final a = isDark ? look.accent.dark : look.accent.light;
    final (bg, surface, surface2, line) = switch ((look.backdrop, isDark)) {
      (Backdrop.standard, _) || (Backdrop.amoled, false) => (base.bg, base.surface, base.surface2, base.line),
      (Backdrop.amoled, true) => (
        const Color(0xFF000000),
        const Color(0xFF0E0F12),
        const Color(0xFF17191E),
        const Color(0xFF23262D),
      ),
      (Backdrop.midnight, true) => (
        const Color(0xFF070B16),
        const Color(0xFF0F1526),
        const Color(0xFF172038),
        const Color(0xFF222C45),
      ),
      (Backdrop.midnight, false) => (
        const Color(0xFFEEF2FA),
        const Color(0xFFFFFFFF),
        const Color(0xFFE3E9F5),
        const Color(0xFFD3DCEC),
      ),
      (Backdrop.warm, true) => (
        const Color(0xFF100D0B),
        const Color(0xFF1A1613),
        const Color(0xFF241F1B),
        const Color(0xFF312A24),
      ),
      (Backdrop.warm, false) => (
        const Color(0xFFF7F3EE),
        const Color(0xFFFFFDFA),
        const Color(0xFFEFE8DF),
        const Color(0xFFE2D8CC),
      ),
    };
    final isDefaultAccent = look.accent == Accent.mint;
    return Palette(
      bg: bg,
      surface: surface,
      surface2: surface2,
      line: line,
      text: base.text,
      textDim: base.textDim,
      textFaint: base.textFaint,
      mint: base.mint,
      mintSoft: base.mintSoft,
      coral: base.coral,
      amber: base.amber,
      sky: base.sky,
      violet: base.violet,
      onMint: base.onMint,
      accent: a,
      accentSoft: isDefaultAccent ? base.mintSoft : Color.alphaBlend(a.withValues(alpha: isDark ? .20 : .16), surface),
      onAccent: isDefaultAccent ? base.onMint : (isDark ? const Color(0xFF0B0D11) : const Color(0xFFFFFFFF)),
      look: look,
    );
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
