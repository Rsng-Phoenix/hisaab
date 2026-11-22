// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';

import 'package:flutter/material.dart';

/// The app's accent colour. Money colours (in = green, out = red) never follow it.
enum Accent {
  mint('Mint', Color(0xFF3BE3A6), Color(0xFF0DA673)),
  ocean('Ocean', Color(0xFF4DB8FF), Color(0xFF1A7FD6)),
  violet('Violet', Color(0xFFA78BFA), Color(0xFF6D4AE0)),
  sunset('Sunset', Color(0xFFFF9F5A), Color(0xFFD2600F)),
  rose('Rose', Color(0xFFFF7AB6), Color(0xFFD6347E)),
  gold('Gold', Color(0xFFFFC94D), Color(0xFFB07F00));

  const Accent(this.label, this.dark, this.light);
  final String label;
  final Color dark, light;
}

/// The background family. AMOLED is pure black in dark mode (and plain in light mode).
enum Backdrop {
  standard('Default'),
  amoled('AMOLED black'),
  midnight('Midnight'),
  warm('Warm');

  const Backdrop(this.label);
  final String label;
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
    this.accent = Accent.mint,
    this.backdrop = Backdrop.standard,
    this.glow = true,
    this.aurora = false,
    this.motion = MotionLevel.full,
    this.glass = true,
    this.celebrate = true,
    this.haptics = true,
  });

  final Accent accent;
  final Backdrop backdrop;

  /// Soft wash of the accent colour behind the main screens (drawn once, does not move).
  final bool glow;

  /// The glow slowly drifts. Off by default: it keeps the screen drawing.
  final bool aurora;
  final MotionLevel motion;

  /// Frosted blur on the bottom bar and sheets.
  final bool glass;

  /// A small burst when a goal is reached or a month ends within budget.
  final bool celebrate;
  final bool haptics;

  Look copyWith({
    Accent? accent,
    Backdrop? backdrop,
    bool? glow,
    bool? aurora,
    MotionLevel? motion,
    bool? glass,
    bool? celebrate,
    bool? haptics,
  }) => Look(
    accent: accent ?? this.accent,
    backdrop: backdrop ?? this.backdrop,
    glow: glow ?? this.glow,
    aurora: aurora ?? this.aurora,
    motion: motion ?? this.motion,
    glass: glass ?? this.glass,
    celebrate: celebrate ?? this.celebrate,
    haptics: haptics ?? this.haptics,
  );

  String encode() => jsonEncode({
    'accent': accent.name,
    'backdrop': backdrop.name,
    'glow': glow,
    'aurora': aurora,
    'motion': motion.name,
    'glass': glass,
    'celebrate': celebrate,
    'haptics': haptics,
  });

  static Look decode(String? raw) {
    if (raw == null || raw.isEmpty) return const Look();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      T pick<T extends Enum>(List<T> all, Object? name, T fallback) =>
          all.firstWhere((x) => x.name == name, orElse: () => fallback);
      return Look(
        accent: pick(Accent.values, j['accent'], Accent.mint),
        backdrop: pick(Backdrop.values, j['backdrop'], Backdrop.standard),
        glow: j['glow'] as bool? ?? true,
        aurora: j['aurora'] as bool? ?? false,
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
