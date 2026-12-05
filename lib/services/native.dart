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

  static void Function(String action)? _handler;
  static String? _pendingLocal;

  /// What the Quick Settings tile / a hisaab:// link / a tapped popup asked for when the app was
  /// opened ("add", "qr", "entry:GID", "sms").
  static Future<String?> takeLaunchAction() async {
    final local = _pendingLocal;
    _pendingLocal = null;
    if (local != null) return local;
    try {
      return await _ch.invokeMethod<String>('takeLaunchAction');
    } catch (_) {
      return null;
    }
  }

  /// Called when the tile is tapped while Hisaab is already open.
  static void onLaunchAction(void Function(String action) handler) {
    _handler = handler;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'launchAction' && call.arguments is String) handler(call.arguments as String);
    });
  }

  /// Same path for actions that start inside the app (a tapped bank SMS popup).
  static void localAction(String action) {
    final h = _handler;
    if (h != null) {
      h(action);
    } else {
      _pendingLocal = action;
    }
  }

  // ---------------- Bank SMS ----------------

  /// "granted", "ask" (Android can show its prompt) or "blocked" (needs App info).
  static Future<String> smsPermission() async {
    try {
      return await _ch.invokeMethod<String>('smsPermission') ?? 'ask';
    } catch (_) {
      return 'ask';
    }
  }

  static Future<String> requestSmsPermission() async {
    try {
      return await _ch.invokeMethod<String>('requestSmsPermission') ?? 'blocked';
    } catch (_) {
      return 'blocked';
    }
  }

  /// Android's App info page for Hisaab (where "Allow restricted settings" and permissions live).
  static Future<void> openAppSettings() async {
    try {
      await _ch.invokeMethod('openAppSettings');
    } catch (_) {}
  }

  /// Tells the SMS receiver whether to wake Hisaab at all.
  static Future<void> setSmsEnabled(bool on) async {
    try {
      await _ch.invokeMethod('setSmsEnabled', {'on': on});
    } catch (_) {}
  }

  /// Bank-looking SMS in the inbox since [since], newest first (empty without permission).
  static Future<List<({String address, String body, DateTime at})>> readSms(DateTime since) async {
    try {
      final rows = await _ch.invokeListMethod<Map<Object?, Object?>>('readSms', {
        'since': since.millisecondsSinceEpoch,
      });
      return [
        for (final r in rows ?? const <Map<Object?, Object?>>[])
          (
            address: r['address'] as String,
            body: r['body'] as String,
            at: DateTime.fromMillisecondsSinceEpoch((r['at'] as num).toInt()),
          ),
      ];
    } catch (_) {
      return const [];
    }
  }
}
