// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/store.dart';
import 'services/reminders.dart';
import 'state/app_state.dart';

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
    await reminders.init();
    await reminders.replaceAll(state.reminderSpecs());
  });
}
