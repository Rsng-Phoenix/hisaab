// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/services.dart';

import '../state/app_state.dart';

/// Settings > Bank SMS > Live in status bar: after a bank SMS, a short "Live Update" (Android 16+)
/// shows the amount and what is left today as a chip in the status bar. On phones that show
/// Live Updates in their island (vivo Origin Island on some OriginOS builds), it appears there.
/// Off by default; it goes away by itself after [seconds].
class IslandPrefs {
  const IslandPrefs({this.on = false, this.seconds = 60});
  final bool on;
  final int seconds;

  /// How long it may stay, to pick from.
  static const choices = [30, 60, 180, 600];
}

extension Island on AppState {
  static const _onKey = 'island.on';
  static const _secsKey = 'island.secs';

  IslandPrefs get islandPrefs =>
      IslandPrefs(on: setting(_onKey) == '1', seconds: int.tryParse(setting(_secsKey) ?? '') ?? 60);

  Future<void> setIsland({bool? on, int? seconds}) async {
    if (on != null) await setSetting(_onKey, on ? '1' : '0');
    if (seconds != null) await setSetting(_secsKey, '$seconds');
  }
}

/// Dart end of Island.kt (channel "hisaab/island"). Every call is safe to fail.
class NativeIsland {
  static const _ch = MethodChannel('hisaab/island');

  /// This Android can post Live Updates (Android 16 or newer).
  static Future<bool> supported() async {
    try {
      return await _ch.invokeMethod<bool>('supported') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// The phone lets Hisaab's Live Updates be promoted (the user can turn it off per app).
  static Future<bool> allowed() async {
    try {
      return await _ch.invokeMethod<bool>('allowed') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the phone's own switch for Hisaab's Live Updates.
  static Future<void> openSettings() async {
    try {
      await _ch.invokeMethod('openSettings');
    } catch (_) {}
  }

  /// [chip]: about 7 characters for the status-bar chip ("₹750"). [used]: 0..1 of today's budget.
  /// [gid]: the entry it is about (tapping opens it).
  static Future<void> show({
    required int id,
    required String title,
    required String text,
    required String chip,
    required double used,
    required bool over,
    required int seconds,
    String? gid,
  }) async {
    try {
      await _ch.invokeMethod('show', {
        'id': id,
        'title': title,
        'text': text,
        'chip': chip,
        'used': (used.clamp(0, 1) * 100).round(),
        'over': over,
        'seconds': seconds,
        'gid': gid,
      });
    } catch (_) {}
  }
}
