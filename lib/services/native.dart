// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/services.dart';

/// Tiny bridge to MainActivity.kt (channel "hisaab/native"). Every call is safe to fail.
class NativeBridge {
  static const _ch = MethodChannel('hisaab/native');

  /// Full brightness (1.0) while a UPI QR is shown; null puts the phone's own brightness back.
  static Future<void> brightness(double? level) async {
    try {
      await _ch.invokeMethod('brightness', {'level': level});
    } catch (_) {}
  }

  /// Hide Hisaab from the recent-apps preview and block screenshots.
  static Future<void> secure(bool on) async {
    try {
      await _ch.invokeMethod('secure', {'on': on});
    } catch (_) {}
  }

  /// What the Quick Settings tile / a hisaab:// link asked for when the app was opened ("add", "qr").
  static Future<String?> takeLaunchAction() async {
    try {
      return await _ch.invokeMethod<String>('takeLaunchAction');
    } catch (_) {
      return null;
    }
  }

  /// Called when the tile is tapped while Hisaab is already open.
  static void onLaunchAction(void Function(String action) handler) {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'launchAction' && call.arguments is String) handler(call.arguments as String);
    });
  }
}
