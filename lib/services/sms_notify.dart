// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' show Color, IsolateNameServer;

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/money.dart';
import '../data/owe.dart';
import '../data/sms_senders.dart';
import '../data/store.dart';
import '../state/app_state.dart';
import '../state/owes.dart';
import '../state/sms_intake.dart';
import 'island.dart';

/// The small popup after a bank SMS: "₹250 spent · Juice Center / ₹750 left today". Tapping it opens
/// the entry ("What for?"). Buttons on money out: For someone · Set aside · Not mine. On money in:
/// From someone · Not mine, or, from someone who owes you, "Ravi paying back?". Money out to someone
/// you paid for before asks "For Ravi?".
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
  static const _forPerson = 'forperson';
  static const _income = 'income';

  /// Buttons that open a small sheet in the app: action id -> what the app is asked to do.
  static const _openers = {'others': 'others', 'aside': 'aside', 'from': 'from'};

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

  /// "entry:GID" (tapped), "others:GID" / "aside:GID" / "from:GID" (a button), or "sms" (review list).
  static String? _actionFor(String? payload, [String? actionId]) {
    if (payload == null) return null;
    if (payload == reviewPayload) return 'sms';
    if (!payload.startsWith(_entryPrefix)) return null;
    final gid = payload.substring(_entryPrefix.length).split('|').first;
    final open = _openers[actionId];
    return '${open ?? 'entry'}:$gid';
  }

  /// [bar]: (used, of) draws today's budget as a bar under the text. [more]: the expanded text.
  static AndroidNotificationDetails _details({
    required Color color,
    List<AndroidNotificationAction>? actions,
    (int used, int of)? bar,
    String? more,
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
    styleInformation: more == null ? null : BigTextStyleInformation(more),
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
    String? more;
    switch (o.kind) {
      case SmsOutcomeKind.added:
        final left = o.todayLeft;
        final payer = o.payback;
        final person = o.person;
        title = payer != null
            ? '${rupees(o.paise)} received · ${payer.name} paying back?'
            : person != null
            ? '${rupees(o.paise)} to ${person.name} · for them?'
            : '${rupees(o.paise)} ${o.debit ? 'spent' : 'received'} · ${o.title}';
        if (payer != null) {
          body = payer.paise > 0
              ? '${payer.name} owes you ${rupees(payer.paise)}. If yes, it is not counted as income.'
              : 'If yes, it is kept as ${payer.name}\'s money, not your income.';
        } else if (person != null) {
          body = person.theirs > 0
              ? 'Yes takes it from what you hold for ${person.name}, not your budget.'
              : 'Yes puts it on Owes me: ${person.name} pays you back.';
        } else if (left == null) {
          body = 'Added to Hisaab from ${bankLabel(o.sender)}';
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
          more = '$body\n${rupees(used < 0 ? 0 : used)} of ${rupees(budget)} used today';
        }
        final who = payer ?? person;
        payload = '$_entryPrefix${o.entry!.gid}${who == null ? '' : '|${who.id}'}';
        actions = person != null
            ? [
                AndroidNotificationAction(_forPerson, 'Yes, for ${_short(person.name)}'),
                const AndroidNotificationAction('others', 'Split', showsUserInterface: true),
                const AndroidNotificationAction(_income, 'Mine'),
              ]
            : payer != null
            ? const [
                AndroidNotificationAction(_payback, 'Yes, paid back'),
                AndroidNotificationAction('from', 'Someone else', showsUserInterface: true),
                AndroidNotificationAction(_income, "It's income"),
              ]
            : o.debit
            ? const [
                AndroidNotificationAction('others', 'For someone', showsUserInterface: true),
                AndroidNotificationAction('aside', 'Set aside', showsUserInterface: true),
                AndroidNotificationAction(_notMine, 'Not mine'),
              ]
            : const [
                AndroidNotificationAction('from', 'From someone', showsUserInterface: true),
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
          android: _details(color: color, actions: actions, bar: bar, more: more, sub: bankLabel(o.sender)),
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

/// "Not mine" / "Yes, paid back" tapped while Hisaab may be closed: runs in its own short-lived
/// background isolate. "It's income" needs nothing: the entry already counts as income.
@pragma('vm:entry-point')
Future<void> smsNotificationAction(NotificationResponse r) async {
  final payload = r.payload ?? '';
  final id = r.actionId;
  const handled = {SmsNotify._notMine, SmsNotify._payback, SmsNotify._forPerson};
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
      final who = state.owes.where((o) => o.id == parts[1]).firstOrNull;
      if (e != null && who != null && !e.voided) {
        if (id == SmsNotify._forPerson) {
          await state.payFor(e, {who.name: e.paise});
        } else {
          await state.takeFrom(e, who.name, e.paise, OweIn.back);
        }
      }
    }
    IsolateNameServer.lookupPortByName(smsReloadPort)?.send('reload');
  } catch (_) {}
}
