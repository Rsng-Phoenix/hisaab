// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/store.dart';
import 'services/backup.dart';
import 'services/native.dart';
import 'services/reminders.dart';
import 'services/sms_notify.dart';
import 'services/sms_service.dart';
import 'state/app_state.dart';
import 'state/sms_intake.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(systemNavigationBarColor: Colors.transparent, statusBarColor: Colors.transparent),
  );
  final store = await SqlLedgerStore.open();
  final reminders = PhoneReminders();
  final state = AppState(store, reminders: reminders);
  await state.load();
  runApp(HisaabApp(state: state));
  // Ask for notification permission after the first frame, not before the UI shows.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (state.hideInRecents) await NativeBridge.secure(true);
    await reminders.init();
    await reminders.replaceAll(state.reminderSpecs());
    // Bank SMS: popups can be tapped, new SMS come to this running app, the receiver knows the switch.
    await SmsNotify.init(onOpen: NativeBridge.localAction);
    final opened = await SmsNotify.launchAction();
    if (opened != null) NativeBridge.localAction(opened);
    await SmsService.listen(state);
    await NativeBridge.setSmsEnabled(state.smsOn);
    // Once a day: a full automatic copy in the app's own folder (cheap, then nothing until tomorrow).
    await Backup.autoDaily(state);
  });
}

/// Started by SmsBridge.kt (no screen) when a bank SMS arrives while Hisaab is closed.
@pragma('vm:entry-point')
Future<void> smsMain() => SmsService.runInBackground();
