// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

/// All colours the app uses. Two sets: dark (default, near-black ink + mint) and light.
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
  });

  final Color bg, surface, surface2, line, text, textDim, textFaint;
  final Color mint, mintSoft, coral, amber, sky, violet, onMint;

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
  );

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
    );
  }
}

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;

  /// Motion duration that collapses to zero when the phone asks for reduced motion.
  Duration motion(int ms) =>
      MediaQuery.maybeDisableAnimationsOf(this) == true ? Duration.zero : Duration(milliseconds: ms);
}
