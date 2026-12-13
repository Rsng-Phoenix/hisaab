// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';

import 'package:flutter/material.dart';

/// The base colours of one theme in one mode. Money colours (in / out / warnings) are not here:
/// they stay the same in every theme so they always mean the same thing.
@immutable
class Tones {
  const Tones({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.textDim,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
  });
  final Color bg, surface, surface2, line, text, textDim, accent, accentSoft, onAccent;
}

/// The app's colour themes. Each has a dark and a light version with a faint tint of its colour
/// in the backgrounds. The enum names are what is saved, so they never change (old saves keep working).
enum ColorTheme {
  mint(
    'Graphite',
    'Mint',
    Tones(
      bg: Color(0xFF111214),
      surface: Color(0xFF1A1C20),
      surface2: Color(0xFF23262B),
      line: Color(0xFF2A2D33),
      text: Color(0xFFECEDEF),
      textDim: Color(0xFF9A9EA7),
      accent: Color(0xFF86E0BE),
      accentSoft: Color(0xFF2F3E38),
      onAccent: Color(0xFF0E1A15),
    ),
    Tones(
      bg: Color(0xFFF6F7F5),
      surface: Color(0xFFFFFFFF),
      surface2: Color(0xFFEEF1EE),
      line: Color(0xFFE3E7E3),
      text: Color(0xFF15171A),
      textDim: Color(0xFF5F656C),
      accent: Color(0xFF11774F),
      accentSoft: Color(0xFFDDF1E8),
      onAccent: Color(0xFFFFFFFF),
    ),
  ),
  ocean(
    'Ocean',
    'Cool blue',
    Tones(
      bg: Color(0xFF0F1217),
      surface: Color(0xFF181C23),
      surface2: Color(0xFF20262F),
      line: Color(0xFF29303A),
      text: Color(0xFFECEEF2),
      textDim: Color(0xFF9AA1AD),
      accent: Color(0xFF8DC3F5),
      accentSoft: Color(0xFF253447),
      onAccent: Color(0xFF0B1622),
    ),
    Tones(
      bg: Color(0xFFF5F7FA),
      surface: Color(0xFFFFFFFF),
      surface2: Color(0xFFECF0F5),
      line: Color(0xFFE0E6EE),
      text: Color(0xFF14171C),
      textDim: Color(0xFF5D6570),
      accent: Color(0xFF1F6FB8),
      accentSoft: Color(0xFFDDEAF7),
      onAccent: Color(0xFFFFFFFF),
    ),
  ),
  violet(
    'Lavender',
    'Soft violet',
    Tones(
      bg: Color(0xFF121117),
      surface: Color(0xFF1B1A22),
      surface2: Color(0xFF24222D),
      line: Color(0xFF2D2B37),
      text: Color(0xFFEEEDF2),
      textDim: Color(0xFFA09DAB),
      accent: Color(0xFFBBA6F7),
      accentSoft: Color(0xFF322B48),
      onAccent: Color(0xFF160F26),
    ),
    Tones(
      bg: Color(0xFFF7F6FA),
      surface: Color(0xFFFFFFFF),
      surface2: Color(0xFFEFEDF5),
      line: Color(0xFFE4E1EE),
      text: Color(0xFF16151B),
      textDim: Color(0xFF625F6E),
      accent: Color(0xFF5E45C9),
      accentSoft: Color(0xFFE8E2FA),
      onAccent: Color(0xFFFFFFFF),
    ),
  ),
  sunset(
    'Ember',
    'Warm peach',
    Tones(
      bg: Color(0xFF13110F),
      surface: Color(0xFF1E1A17),
      surface2: Color(0xFF28231F),
      line: Color(0xFF312B26),
      text: Color(0xFFF0EDEA),
      textDim: Color(0xFFA69E97),
      accent: Color(0xFFF2B48A),
      accentSoft: Color(0xFF45322A),
      onAccent: Color(0xFF24140A),
    ),
    Tones(
      bg: Color(0xFFF9F6F3),
      surface: Color(0xFFFFFFFF),
      surface2: Color(0xFFF2EDE8),
      line: Color(0xFFE8E1DA),
      text: Color(0xFF1A1715),
      textDim: Color(0xFF6A625B),
      accent: Color(0xFFB4561F),
      accentSoft: Color(0xFFF7E4D7),
      onAccent: Color(0xFFFFFFFF),
    ),
  ),
  rose(
    'Rose',
    'Dusty pink',
    Tones(
      bg: Color(0xFF141113),
      surface: Color(0xFF1E1A1D),
      surface2: Color(0xFF282226),
      line: Color(0xFF312A2F),
      text: Color(0xFFF1ECEF),
      textDim: Color(0xFFA79CA3),
      accent: Color(0xFFF2A6C6),
      accentSoft: Color(0xFF46303B),
      onAccent: Color(0xFF260F1A),
    ),
    Tones(
      bg: Color(0xFFFAF6F8),
      surface: Color(0xFFFFFFFF),
      surface2: Color(0xFFF3ECF0),
      line: Color(0xFFE9E0E5),
      text: Color(0xFF1B1619),
      textDim: Color(0xFF6C6068),
      accent: Color(0xFFB83A72),
      accentSoft: Color(0xFFF7E0EA),
      onAccent: Color(0xFFFFFFFF),
    ),
  ),
  gold(
    'Sand',
    'Muted gold',
    Tones(
      bg: Color(0xFF12110E),
      surface: Color(0xFF1C1B17),
      surface2: Color(0xFF26241F),
      line: Color(0xFF2F2C26),
      text: Color(0xFFEFEEE9),
      textDim: Color(0xFFA3A096),
      accent: Color(0xFFE8C985),
      accentSoft: Color(0xFF3F3826),
      onAccent: Color(0xFF1F1806),
    ),
    Tones(
      bg: Color(0xFFF8F7F2),
      surface: Color(0xFFFFFFFF),
      surface2: Color(0xFFF0EEE6),
      line: Color(0xFFE5E2D7),
      text: Color(0xFF191814),
      textDim: Color(0xFF67645A),
      accent: Color(0xFF8A6A12),
      accentSoft: Color(0xFFF3EACF),
      onAccent: Color(0xFFFFFFFF),
    ),
  );

  const ColorTheme(this.label, this.note, this.dark, this.light);
  final String label, note;
  final Tones dark, light;

  Tones of(Brightness b) => b == Brightness.dark ? dark : light;
}

/// How much things move. Calm keeps transitions but shortens them and drops list staggering.
enum MotionLevel {
  full('Full'),
  calm('Calm'),
  off('Off');

  const MotionLevel(this.label);
  final String label;
}

/// Everything under Settings > Appearance except light/dark (that stays on the profile).
/// Saved as one setting; missing values fall back to these defaults.
@immutable
class Look {
  const Look({
    this.theme = ColorTheme.mint,
    this.pureBlack = false,
    this.glow = false,
    this.aurora = false,
    this.motion = MotionLevel.full,
    this.glass = true,
    this.celebrate = true,
    this.haptics = true,
  });

  final ColorTheme theme;

  /// Dark mode only: true black backgrounds (saves battery on AMOLED screens).
  final bool pureBlack;

  /// Soft wash of the theme colour behind the main screens (drawn once, does not move).
  final bool glow;

  /// The glow slowly drifts. Off by default: it keeps the screen drawing.
  final bool aurora;
  final MotionLevel motion;

  /// Frosted blur on the bottom bar and sheets.
  final bool glass;

  /// A small burst when a goal is reached or a month ends within budget.
  final bool celebrate;
  final bool haptics;

  /// Save format. 2 = themes (v1.16). Older saves had accent + backdrop and glow on by default.
  static const _format = 2;

  Look copyWith({
    ColorTheme? theme,
    bool? pureBlack,
    bool? glow,
    bool? aurora,
    MotionLevel? motion,
    bool? glass,
    bool? celebrate,
    bool? haptics,
  }) => Look(
    theme: theme ?? this.theme,
    pureBlack: pureBlack ?? this.pureBlack,
    glow: glow ?? this.glow,
    aurora: aurora ?? this.aurora,
    motion: motion ?? this.motion,
    glass: glass ?? this.glass,
    celebrate: celebrate ?? this.celebrate,
    haptics: haptics ?? this.haptics,
  );

  String encode() => jsonEncode({
    'v': _format,
    'theme': theme.name,
    'black': pureBlack,
    'glow': glow,
    'aurora': aurora,
    'motion': motion.name,
    'glass': glass,
    'celebrate': celebrate,
    'haptics': haptics,
  });

  /// Reads both formats. From an old save: the accent becomes the theme of the same name,
  /// AMOLED black becomes Pure black, and the glow starts off (the new look has no wash).
  static Look decode(String? raw) {
    if (raw == null || raw.isEmpty) return const Look();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      T pick<T extends Enum>(List<T> all, Object? name, T fallback) =>
          all.firstWhere((x) => x.name == name, orElse: () => fallback);
      final old = (j['v'] as num? ?? 1) < _format;
      return Look(
        theme: pick(ColorTheme.values, old ? j['accent'] : j['theme'], ColorTheme.mint),
        pureBlack: old ? j['backdrop'] == 'amoled' : (j['black'] as bool? ?? false),
        glow: old ? false : (j['glow'] as bool? ?? false),
        aurora: old ? false : (j['aurora'] as bool? ?? false),
        motion: pick(MotionLevel.values, j['motion'], MotionLevel.full),
        glass: j['glass'] as bool? ?? true,
        celebrate: j['celebrate'] as bool? ?? true,
        haptics: j['haptics'] as bool? ?? true,
      );
    } catch (_) {
      return const Look();
    }
  }

  @override
  bool operator ==(Object other) => other is Look && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}
