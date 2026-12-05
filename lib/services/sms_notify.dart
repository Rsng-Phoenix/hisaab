// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' show Color, IsolateNameServer;

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/money.dart';
import '../data/sms_senders.dart';
import '../data/store.dart';
import '../state/app_state.dart';
import '../state/sms_intake.dart';

/// The small popup after a bank SMS: "₹250 spent · Juice Center / ₹750 left today", with
/// "What for?" (opens the entry) and "Not mine" (undoes it without opening the app).
class SmsNotify {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static const _mint = Color(0xFF3BE3A6);
  static const _coral = Color(0xFFFF6B6B);

  /// Payload of a popup for an added entry: "sms|GID". Review popups carry [reviewPayload].
  static const _entryPrefix = 'sms|';
  static const reviewPayload = 'sms-review';
  static const _notMine = 'notmine';
  static const _whatFor = 'what';

  /// Main app: [onOpen] gets "entry:GID" or "sms" when a popup is tapped.
  /// Called after reminders are set up; this sets the tap handlers for the one shared plugin.
  static Future<void> init({void Function(String action)? onOpen}) async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_launcher_monochrome')),
        onDidReceiveNotificationResponse: onOpen == null ? null : (r) => _route(r, onOpen),
        onDidReceiveBackgroundNotificationResponse: smsNotificationAction,
      );
    } catch (_) {}
  }

  /// When Hisaab was opened by tapping a popup: the action to run ("entry:GID" / "sms"), once.
  static Future<String?> launchAction() async {
    try {
      final d = await _plugin.getNotificationAppLaunchDetails();
      final r = d?.notificationResponse;
      if (d?.didNotificationLaunchApp != true || r == null) return null;
      return _actionFor(r.payload);
    } catch (_) {
      return null;
    }
  }

  static void _route(NotificationResponse r, void Function(String) onOpen) {
    final a = _actionFor(r.payload);
    if (a != null) onOpen(a);
  }

  static String? _actionFor(String? payload) {
    if (payload == null) return null;
    if (payload == reviewPayload) return 'sms';
    if (payload.startsWith(_entryPrefix)) return 'entry:${payload.substring(_entryPrefix.length)}';
    return null;
  }

  static AndroidNotificationDetails _details({required Color color, List<AndroidNotificationAction>? actions}) =>
      AndroidNotificationDetails(
        'hisaab_sms',
        'Bank SMS payments',
        channelDescription: 'A quick note when a bank SMS adds a payment to Hisaab',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_launcher_monochrome',
        color: color,
        category: AndroidNotificationCategory.status,
        actions: actions,
      );

  /// Shows what one SMS did. Duplicates and non-payments show nothing.
  static Future<void> show(SmsOutcome o) async {
    final String title, body;
    var color = _mint;
    List<AndroidNotificationAction>? actions;
    String? payload;
    switch (o.kind) {
      case SmsOutcomeKind.added:
        final left = o.todayLeft;
        title = '${rupees(o.paise)} ${o.debit ? 'spent' : 'received'} · ${o.title}';
        if (left == null) {
          body = 'Added to Hisaab from ${bankLabel(o.sender)}';
        } else if (left < 0) {
          body = '${rupees(-left)} over today\'s budget';
          color = _coral;
        } else {
          body = '${rupees(left)} left today';
        }
        payload = '$_entryPrefix${o.entry!.gid}';
        actions = const [
          AndroidNotificationAction(_whatFor, 'What for?', showsUserInterface: true),
          AndroidNotificationAction(_notMine, 'Not mine'),
        ];
      case SmsOutcomeKind.self:
        title = '${rupees(o.paise)} moved between your accounts';
        body = 'Not counted as spending or income';
      case SmsOutcomeKind.review:
        title = 'Looks like a payment · ${rupees(o.paise)}';
        body = 'From ${o.sender}. Tap to add it or ignore it.';
        payload = reviewPayload;
      case SmsOutcomeKind.duplicate:
      case SmsOutcomeKind.skipped:
        return;
    }
    try {
      await _plugin.show(
        id: o.notifyId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: _details(color: color, actions: actions)),
        payload: payload,
      );
    } catch (_) {} // a popup must never break saving
  }

  /// Settings > Bank SMS > Preview: the popup as it would look for a payment of [paise] right now.
  static Future<bool> preview(AppState s, int paise) async {
    final pic = s.picture(s.currentPeriod);
    final left = pic.moneyIn <= 0 ? null : pic.todayLeft - paise;
    try {
      await _plugin.show(
        id: 7300,
        title: '${rupees(paise)} spent · Sample shop',
        body: left == null
            ? 'Preview: set your income in Plan to see what is left today'
            : left < 0
            ? 'Preview: ${rupees(-left)} over today\'s budget'
            : 'Preview: ${rupees(left)} left today',
        notificationDetails: NotificationDetails(
          android: _details(color: left != null && left < 0 ? _coral : _mint),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Name of the main app's "reload" port, so a change made in the background shows up at once.
const smsReloadPort = 'hisaab.reload';

/// "Not mine" tapped while Hisaab may be closed: runs in its own short-lived background isolate.
@pragma('vm:entry-point')
Future<void> smsNotificationAction(NotificationResponse r) async {
  final payload = r.payload ?? '';
  if (r.actionId != SmsNotify._notMine || !payload.startsWith(SmsNotify._entryPrefix)) return;
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final state = AppState(await SqlLedgerStore.open());
    await state.load();
    await state.smsNotMine(payload.substring(SmsNotify._entryPrefix.length));
    IsolateNameServer.lookupPortByName(smsReloadPort)?.send('reload');
  } catch (_) {}
}
