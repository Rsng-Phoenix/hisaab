// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' show Color, IsolateNameServer;

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/money.dart';
import '../data/owe.dart';
import '../data/sms_senders.dart';
import '../data/store.dart';
import '../state/app_state.dart';
import '../state/splits.dart';
import '../state/sms_intake.dart';
import 'island.dart';

/// The small popup after a bank SMS: "₹250 · Juice Center / ₹750 left today". Tapping it opens the
/// entry ("What for?"). Two buttons only. Money out: Split · Not mine. Money in: From a friend ·
/// Not mine, or, from someone who owes you, "Paid back" · "Someone else".
class SmsNotify {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static const _mint = Color(0xFF3BE3A6);
  static const _coral = Color(0xFFFF6B6B);

  /// Payload of a popup for an added entry: "sms|GID" ("sms|GID|OWE-ID" when asking about a payback).
  /// Review popups carry [reviewPayload].
  static const _entryPrefix = 'sms|';
  static const reviewPayload = 'sms-review';
  static const _notMine = 'notmine';
  static const _payback = 'payback';

  /// Buttons that open the app: action id -> what the app is asked to do. "others" / "aside" are
  /// from popups shown before 14 Dec 2026 that may still be on screen.
  static const _openers = {'split': 'split', 'others': 'split', 'aside': 'aside', 'from': 'from'};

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
      return _actionFor(r.payload, r.actionId);
    } catch (_) {
      return null;
    }
  }

  static void _route(NotificationResponse r, void Function(String) onOpen) {
    final a = _actionFor(r.payload, r.actionId);
    if (a != null) onOpen(a);
  }

  /// "entry:GID" (tapped), "split:GID" / "from:GID" (a button), or "sms" (review list).
  static String? _actionFor(String? payload, [String? actionId]) {
    if (payload == null) return null;
    if (payload == reviewPayload) return 'sms';
    if (!payload.startsWith(_entryPrefix)) return null;
    final gid = payload.substring(_entryPrefix.length).split('|').first;
    final open = _openers[actionId];
    return '${open ?? 'entry'}:$gid';
  }

  /// [bar]: (used, of) draws today's budget as a bar under the text.
  static AndroidNotificationDetails _details({
    required Color color,
    List<AndroidNotificationAction>? actions,
    (int used, int of)? bar,
    String? sub,
  }) => AndroidNotificationDetails(
    'hisaab_sms',
    'Bank SMS payments',
    channelDescription: 'A quick note when a bank SMS adds a payment to Hisaab',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_launcher_monochrome',
    color: color,
    category: AndroidNotificationCategory.status,
    actions: actions,
    showProgress: bar != null,
    maxProgress: bar?.$2 ?? 0,
    progress: bar == null ? 0 : bar.$1.clamp(0, bar.$2),
    subText: sub,
  );

  /// First name only, so a button label fits.
  static String _short(String name) => name.trim().split(RegExp(r'\s+')).first;

  /// Shows what one SMS did. Duplicates and non-payments show nothing.
  static Future<void> show(SmsOutcome o, {IslandPrefs island = const IslandPrefs()}) async {
    final String title, body;
    var color = _mint;
    List<AndroidNotificationAction>? actions;
    String? payload;
    (int, int)? bar;
    switch (o.kind) {
      case SmsOutcomeKind.added:
        final left = o.todayLeft;
        final payer = o.payback;
        final person = o.person;
        title = payer != null
            ? '${rupees(o.paise)} from ${payer.name}'
            : '${rupees(o.paise)} · ${person?.name ?? o.title}';
        if (payer != null) {
          body = payer.owesYou > 0 ? '${payer.name} owes you ${rupees(payer.owesYou)}' : 'Paying you back?';
        } else if (!o.debit) {
          body = 'Received in ${bankLabel(o.sender)}';
        } else if (left == null) {
          body = 'Paid from ${bankLabel(o.sender)}';
        } else if (left < 0) {
          body = '${rupees(-left)} over today\'s budget';
          color = _coral;
        } else {
          body = '${rupees(left)} left today';
        }
        final budget = o.todayBudget;
        if (o.debit && left != null && budget != null && budget > 0) {
          final used = budget - left;
          bar = (used, budget);
        }
        final who = payer?.id ?? person?.id;
        payload = '$_entryPrefix${o.entry!.gid}${who == null ? '' : '|$who'}';
        actions = payer != null
            ? [
                AndroidNotificationAction(_payback, '${_short(payer.name)} paid back'),
                const AndroidNotificationAction('from', 'Someone else', showsUserInterface: true),
              ]
            : o.debit
            ? const [
                AndroidNotificationAction('split', 'Split', showsUserInterface: true),
                AndroidNotificationAction(_notMine, 'Not mine'),
              ]
            : const [
                AndroidNotificationAction('from', 'From a friend', showsUserInterface: true),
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
        notificationDetails: NotificationDetails(
          android: _details(color: color, actions: actions, bar: bar, sub: bankLabel(o.sender)),
        ),
        payload: payload,
      );
    } catch (_) {} // a popup must never break saving
    if (island.on && o.kind == SmsOutcomeKind.added) {
      final left = o.todayLeft;
      final budget = o.todayBudget;
      await NativeIsland.show(
        id: o.notifyId ^ 0x2000000,
        title: '${rupees(o.paise)} · ${o.title}',
        text: body,
        chip: left == null || !o.debit ? '${o.debit ? '−' : '+'}${rupeesShort(o.paise)}' : rupeesShort(left),
        used: budget == null || budget <= 0 || left == null ? 0 : (budget - left) / budget,
        over: left != null && left < 0,
        seconds: island.seconds,
        gid: o.entry?.gid,
      );
    }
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
        notificationDetails: NotificationDetails(android: _details(color: left != null && left < 0 ? _coral : _mint)),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Name of the main app's "reload" port, so a change made in the background shows up at once.
const smsReloadPort = 'hisaab.reload';

/// "Not mine" / "Ravi paid back" tapped while Hisaab may be closed: runs in its own short-lived
/// background isolate.
@pragma('vm:entry-point')
Future<void> smsNotificationAction(NotificationResponse r) async {
  final payload = r.payload ?? '';
  final id = r.actionId;
  const handled = {SmsNotify._notMine, SmsNotify._payback};
  if (!handled.contains(id) || !payload.startsWith(SmsNotify._entryPrefix)) return;
  final parts = payload.substring(SmsNotify._entryPrefix.length).split('|');
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final state = AppState(await SqlLedgerStore.open());
    await state.load();
    if (id == SmsNotify._notMine) {
      await state.smsNotMine(parts.first);
    } else if (parts.length > 1) {
      final e = state.byGid(parts.first);
      final who = state.personById(parts[1]);
      if (e != null && who != null && !e.voided) await state.takeFrom(e, who.name, e.paise, OweIn.back);
    }
    IsolateNameServer.lookupPortByName(smsReloadPort)?.send('reload');
  } catch (_) {}
}
