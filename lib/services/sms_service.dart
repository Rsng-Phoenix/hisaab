// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/store.dart';
import '../state/app_state.dart';
import '../state/sms_intake.dart';
import 'island.dart';
import 'sms_notify.dart';

/// Dart end of SmsBridge.kt (channel "hisaab/sms"). Every bank SMS ends up in [AppState.takeSms].
class SmsService {
  static const _ch = MethodChannel('hisaab/sms');

  /// Running app: new SMS come straight here, and a change made in the background ("Not mine")
  /// reloads the screens.
  static Future<void> listen(AppState state) async {
    _ch.setMethodCallHandler((call) async {
      if (call.method != 'sms') return null;
      await _handle(state, Map<String, Object?>.from(call.arguments as Map));
      return true;
    });
    try {
      await _ch.invokeMethod('appReady');
    } catch (_) {}
    final port = ReceivePort();
    IsolateNameServer.removePortNameMapping(smsReloadPort);
    IsolateNameServer.registerPortWithName(port.sendPort, smsReloadPort);
    port.listen((_) => state.load());
  }

  static Future<void> _handle(AppState state, Map<String, Object?> m) async {
    final out = await state.takeSms(
      m['address'] as String,
      m['body'] as String,
      DateTime.fromMillisecondsSinceEpoch((m['at'] as num).toInt()),
    );
    await SmsNotify.show(out, island: state.islandPrefs);
  }

  /// Hisaab closed: runs inside the screenless engine SmsBridge.kt starts for a bank SMS.
  /// Takes the waiting SMS, saves them, shows the popups, and says "done" so the engine stops.
  static Future<void> runInBackground() async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final state = AppState(await SqlLedgerStore.open());
      await state.load();
      await SmsNotify.init();
      while (true) {
        final list = await _ch.invokeListMethod<Map<Object?, Object?>>('take') ?? const [];
        for (final m in list) {
          await _handle(state, Map<String, Object?>.from(m));
        }
        if (await _ch.invokeMethod<bool>('done') != true) break;
      }
    } catch (_) {
      try {
        await _ch.invokeMethod<bool>('done');
      } catch (_) {}
    }
  }
}
