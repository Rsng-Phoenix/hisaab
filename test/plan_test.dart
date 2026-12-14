import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/categories.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/plan_icons.dart';
import 'package:hisaab/data/plan_models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/period.dart';
import 'package:hisaab/logic/plan_math.dart';
import 'package:hisaab/logic/reminder_prefs.dart';
import 'package:hisaab/services/reminders.dart';
import 'package:hisaab/state/app_state.dart';

void main() {
  final now = DateTime(2026, 11, 22, 12);

  PlanItem item(
    String name,
    int rupees,
    int cycle,
    DateTime due, {
    bool spread = true,
    PlanType type = PlanType.payment,
  }) => PlanItem(
    id: name,
    type: type,
    name: name,
    icon: 'wifi',
    color: 0xFF5AB4FF,
    paise: rupees * 100,
    cycleMonths: cycle,
    nextDue: due,
    spread: spread,
    createdAt: now,
  );

  Period per(int y, int m) => Period.containing(DateTime(y, m, 15), 1);

  test('addMonths clamps to month end', () {
    expect(addMonths(DateTime(2027, 1, 31), 1), DateTime(2027, 2, 28));
    expect(addMonths(DateTime(2026, 11, 12), 3), DateTime(2027, 2, 12));
    expect(monthsBetween(DateTime(2026, 8, 12), DateTime(2026, 11, 12)), 3);
    expect(addMonths(DateTime(2027, 1, 12), -3), DateTime(2026, 10, 12));
    expect(addMonths(DateTime(2027, 3, 31), -1), DateTime(2027, 2, 28));
  });

  test('just paid a 3-monthly bill: saving for the next one starts next month', () {
    // Paid 5 Nov (next 5 Feb), months start on the 25th: 25 Nov, 25 Dec, 25 Jan save towards 5 Feb.
    final act = item('ACT', 3182, 3, DateTime(2027, 2, 5)); // added 22 Nov
    expect(act.lastPaid, DateTime(2026, 11, 5));
    expect(act.savingStarts(25), DateTime(2026, 11, 25));
    expect(act.periodsToSave(25), 3);
    expect(act.monthlyShare(25), 106100); // ₹3,182 / 3, rounded up to the rupee
    expect(act.readyBy(DateTime(2026, 11, 22), 25), 0);
  });

  test('WiFi every 3 months, saved up monthly', () {
    final wifi = item('WiFi', 1770, 3, DateTime(2027, 1, 12));
    expect(wifi.monthlyShare(1), 59000);
    expect(wifi.slot(per(2026, 11), now, const [], 1).state, DueState.setAside);
    expect(wifi.slot(per(2026, 11), now, const [], 1).reserve, 59000);
    expect(wifi.slot(per(2027, 1), now, const [], 1).state, DueState.due);
    // Nothing counts as ready until you tick it (no pretend savings).
    expect(wifi.readyBy(now, 1), 0);
    expect(wifi.readyBy(now, 1, asides: {monthIndex(DateTime(2026, 11)): 59000}), 59000);
    // Added back in September: last paid 12 Oct, so Nov is the first saving period too.
    final older = PlanItem(
      id: 'w2',
      name: 'WiFi',
      icon: 'wifi',
      color: 0,
      paise: 177000,
      cycleMonths: 3,
      nextDue: DateTime(2027, 1, 12),
      createdAt: DateTime(2026, 9, 1),
    );
    final nov = {monthIndex(DateTime(2026, 11)): 59000};
    expect(older.readyBy(DateTime(2026, 12, 20), 1, asides: nov), 59000);
    // After paying in Jan, the next cycle (Apr) saves Feb, Mar, Apr.
    final feb = per(2027, 2);
    expect(older.projectedFor(feb).slot(feb, now, const [], 1).state, DueState.setAside);
  });

  test('a missed month is spread over the months left; the due month takes the rest', () {
    final wifi = item('WiFi', 1770, 3, DateTime(2027, 1, 12)); // Nov, Dec save; due in Jan
    final dec = DateTime(2026, 12, 20);
    final nov = monthIndex(DateTime(2026, 11));
    // Nov not ticked: missed. ₹1,770 over Dec and Jan = ₹885 each.
    expect(wifi.missedBefore(dec, 1), 59000);
    expect(wifi.shareNow(dec, 1), 88500);
    expect(wifi.slot(per(2026, 11), dec, const [], 1).reserve, 0, reason: 'Nov counts only what was set aside');
    expect(wifi.slot(per(2026, 12), dec, const [], 1).reserve, 88500);
    expect(wifi.slot(per(2027, 1), dec, const [], 1).reserve, 88500);
    // Part of Nov (₹300): ₹1,470 left over Dec and Jan = ₹735 each.
    final part = {nov: 30000};
    expect(wifi.shareNow(dec, 1, asides: part), 73500);
    expect(wifi.missedBefore(dec, 1, asides: part), 29000);
    // Nov done, Dec missed: Jan (due) takes everything still missing.
    final jan = DateTime(2027, 1, 5);
    expect(wifi.slot(per(2027, 1), jan, const [], 1, asides: {nov: 59000}).reserve, 118000);
    expect(wifi.shareNow(jan, 1), 0, reason: 'the due month pays, nothing to set aside');
    // A "Set aside done" bank transfer linked to the bill counts as set aside in its month.
    final moved = Entry(
      gid: 'm',
      kind: EntryKind.spent,
      paise: 59000,
      title: 'To savings',
      category: 'Bills',
      method: 'UPI',
      at: DateTime(2026, 11, 28),
      createdAt: now,
      link: wifi.id,
    );
    expect(wifi.readyBy(dec, 1, linked: [moved]), 59000);
    expect(wifi.shareNow(dec, 1, linked: [moved]), 59000);
  });

  test('switch on: a missed month goes to the due month, later months keep the usual share', () {
    final bike = item('Bike', 2500, 3, DateTime(2027, 2, 5)); // Dec, Jan save; due in Feb
    final jan = DateTime(2027, 1, 10);
    // Dec missed. Off: ₹2,500 over Jan and Feb = ₹1,250 each.
    expect(bike.shareNow(jan, 1), 125000);
    // On: Jan keeps ₹834, Feb takes the rest (₹1,666).
    expect(bike.shareNow(jan, 1, missedToDue: true), 83400);
    expect(bike.slot(per(2027, 2), jan, const [], 1, missedToDue: true).reserve, 166600);
  });

  test('prepaid 3-month plan: months in between show Covered, nothing deducted', () {
    final ott = item('OTT 3-month', 1947, 3, DateTime(2027, 1, 12), spread: false);
    final nov = ott.slot(per(2026, 11), now, const [], 1);
    expect(nov.state, DueState.covered);
    expect(nov.reserve, 0);
    expect(ott.slot(per(2026, 12), now, const [], 1).state, DueState.covered);
    final jan = ott.slot(per(2027, 1), now, const [], 1);
    expect(jan.state, DueState.due);
    expect(jan.reserve, 194700);
  });

  test('one-time thing saved for over 6 months', () {
    final skin = item('Game skin', 1500, 0, DateTime(2027, 5, 22));
    // Nov..May = 7 salary periods -> ₹215 a month (rounded up).
    expect(skin.monthlyShare(1), 21500);
  });

  group('state', () {
    late AppState s;
    var today = now; // some tests move the clock
    setUp(() async {
      today = now;
      s = AppState(MemoryLedgerStore(clock: () => today), clock: () => today);
      await s.load();
      await s.saveProfile(s.profile.copyWith(monthlyPaise: 8500000, salaryDay: 1, onboarded: true));
      await s.saveMoneyPlan(s.plan.copyWith(saveTarget: 1000000));
    });

    List<ReminderSpec> bills() => s.reminderSpecs().where((x) => !x.key.startsWith('aside:')).toList();

    test('ticking set aside: kept, undone, and part of it', () async {
      await s.savePlanItem(item('WiFi', 1770, 3, DateTime(2027, 1, 12)));
      final w = s.planById('WiFi')!;
      expect((s.shareNowOf(w), s.asideIn(w), s.readyOf(w)), (59000, 0, 0));
      await s.setAside(w, 59000);
      expect((s.asideIn(w), s.readyOf(w), s.earmarked), (59000, 59000, 59000));
      final again = AppState(s.store, clock: () => today);
      await again.load();
      expect(again.asideIn(w), 59000, reason: 'saved');
      await s.setAside(w, 20000);
      expect(s.asideStillDue.single.$2, 39000);
      await s.setAside(w, 0);
      expect(s.asidesOf(w.id), isEmpty);
      // Next month, Nov counts as missed: Dec asks ₹885.
      today = DateTime(2026, 12, 3, 12);
      expect((s.missedOf(w), s.shareNowOf(w)), (59000, 88500));
      // Settings switch: the due month takes it instead (kept after a restart).
      await s.setMissedToDue(true);
      expect(s.shareNowOf(w), 59000);
      expect(s.slotOf(w, Period.containing(DateTime(2027, 1, 5), 1)).reserve, 118000);
      final back = AppState(s.store, clock: () => today);
      await back.load();
      expect(back.missedToDue, isTrue);
    });

    Entry spend(int rupees, {DateTime? at}) => Entry(
      gid: newGid(),
      kind: EntryKind.spent,
      paise: rupees * 100,
      title: 'x',
      category: 'Food',
      method: 'UPI',
      at: at ?? now,
      createdAt: now,
    );

    test('free to spend = income - set-asides - savings; safe today rolls over', () async {
      await s.savePlanItem(item('WiFi', 1770, 3, DateTime(2027, 1, 12)));
      await s.savePlanItem(item('Rent', 18000, 1, DateTime(2026, 11, 25), spread: false));
      await s.add(spend(2000, at: DateTime(2026, 11, 10)));
      await s.add(spend(300));
      final pic = s.picture(s.currentPeriod);
      expect(pic.committed, 59000 + 1800000);
      expect(pic.freeToSpend, 8500000 - 1859000 - 1000000);
      expect(pic.spent, 230000);
      expect(pic.daysLeft, 9);
      // (free - spent before today) / days left
      expect(pic.todayAllowance, (5641000 - 200000) ~/ 9);
      expect(pic.todayLeft, (5641000 - 200000) ~/ 9 - 30000);
    });

    test('mark paid logs a linked entry, moves the due date, and is not double counted', () async {
      final rent = item('Rent', 18000, 1, DateTime(2026, 11, 25), spread: false);
      await s.savePlanItem(rent);
      final before = s.picture(s.currentPeriod);
      final e = await s.markPaid(rent, paise: 1800000, method: 'Bank');
      expect(e.link, 'Rent');
      expect(s.planById('Rent')!.nextDue, DateTime(2026, 12, 25));
      final after = s.picture(s.currentPeriod);
      expect(after.committed, before.committed);
      expect(after.spent, before.spent);
      expect(after.left, before.left);
    });

    test('goal progress from money moved towards it', () async {
      final phone = item('Phone', 60000, 0, DateTime(2027, 5, 1), type: PlanType.goal);
      await s.savePlanItem(phone);
      await s.add(
        Entry(
          gid: newGid(),
          kind: EntryKind.moved,
          paise: 1500000,
          title: 'Phone',
          category: 'Goal',
          method: 'Bank',
          at: now,
          createdAt: now,
          link: 'Phone',
        ),
      );
      expect(phone.savedFrom(s.entries), 1500000);
      expect(phone.perMonthNeeded(s.entries, now), 750000); // 45k over Nov..Apr (6 months)
    });

    test('never offers to close a period from before you started', () async {
      await s.saveProfile(s.profile.copyWith(since: DateTime(2026, 11, 20)));
      await s.add(spend(1000, at: DateTime(2026, 10, 5)));
      expect(s.periodToClose, isNull);
    });

    test('a deposit is its own line, not savings; going past the money shows "over by"', () async {
      await s.saveMoneyPlan(s.plan.copyWith(saveTarget: 0));
      await s.add(
        Entry(
          gid: newGid(),
          kind: EntryKind.moved,
          paise: 3500000,
          title: 'Room deposit',
          category: depositCategory,
          method: 'UPI',
          at: now,
          createdAt: now,
        ),
      );
      await s.add(spend(40000));
      final pic = s.picture(s.currentPeriod);
      expect(pic.deposits, 3500000);
      expect(pic.saved, 0);
      expect(pic.savingsBucket, 0);
      expect(pic.left, 8500000 - pic.committed - 3500000 - 4000000);
      expect(pic.overBy, 0);
      await s.add(spend(20000));
      final after = s.picture(s.currentPeriod);
      expect(after.left, lessThan(0));
      expect(after.overBy, -after.left);
    });

    test('close card shows only in the first days of the month, and hides after "Not now"', () async {
      await s.saveProfile(s.profile.copyWith(since: DateTime(2026, 10, 1)));
      await s.add(spend(1000, at: DateTime(2026, 10, 5)));
      expect(s.periodToClose, isNull); // 22 Nov: too late to ask
      today = DateTime(2026, 11, 4, 12);
      final oct = s.periodToClose;
      expect(oct, isNotNull);
      await s.closeLater(oct!);
      expect(s.periodToClose, isNull);
    });

    test('closing a period carries the leftover and locks it', () async {
      today = DateTime(2026, 11, 4, 12);
      await s.saveProfile(s.profile.copyWith(since: DateTime(2026, 10, 1)));
      await s.add(spend(1000, at: DateTime(2026, 10, 5)));
      final oct = s.currentPeriod.shift(-1, 1);
      expect(s.periodToClose, oct);
      final left = s.picture(oct).left;
      await s.closePeriod(oct, 'carry');
      expect(s.celebration.value, 'Oct closed within budget'); // finished with money left: celebrate
      expect(s.isClosed(oct), isTrue);
      expect(s.periodToClose, isNull);
      final carried = s.entries.firstWhere((e) => e.category == 'Carried over');
      expect(carried.paise, left);
      expect(carried.kind, EntryKind.received);
      expect(s.currentPeriod.contains(carried.at), isTrue);
      await s.closePeriod(oct, 'carry'); // second close is ignored
      expect(s.entries.where((e) => e.category == 'Carried over'), hasLength(1));
    });

    test('reminders: defaults are 3 days before and on the due day, at 10 AM', () async {
      await s.savePlanItem(item('WiFi', 1770, 3, DateTime(2027, 1, 12)));
      final specs = bills();
      expect(specs.map((x) => x.at), [DateTime(2027, 1, 9, 10), DateTime(2027, 1, 12, 10)]);
      // Plus one a few days before salary day while this month's set-aside is not done.
      final aside = s.reminderSpecs().singleWhere((x) => x.key.startsWith('aside:'));
      expect((aside.at, aside.title), (DateTime(2026, 11, 28, 10), 'Set aside ₹590 before salary day'));
      await s.setAside(s.planById('WiFi')!, 59000);
      expect(s.reminderSpecs().where((x) => x.key.startsWith('aside:')), isEmpty);
    });

    test('reminders follow Settings > Reminders', () async {
      await s.savePlanItem(item('WiFi', 1770, 3, DateTime(2027, 1, 12)));
      await s.saveReminderPrefs(s.reminderPrefs.copyWith(billDays: 5, dueDay: false, minutes: 8 * 60 + 30));
      expect(bills().map((x) => x.at), [DateTime(2027, 1, 7, 8, 30)]);
      expect(bills().single.title, 'WiFi due in 5 days');
      // Off means nothing at all, not even reminders set on an entry.
      await s.add(spend(100).copyWith(remindAt: DateTime(2026, 12, 1, 9)));
      await s.saveReminderPrefs(s.reminderPrefs.copyWith(on: false));
      expect(s.reminderSpecs(), isEmpty);
      // Saved settings survive a restart.
      final again = AppState(s.store, clock: () => today);
      await again.load();
      expect(again.reminderPrefs.on, isFalse);
      expect(again.reminderPrefs.billDays, 5);
    });

    test('a bill can have its own reminder, or none', () async {
      await s.savePlanItem(item('WiFi', 1770, 3, DateTime(2027, 1, 12)).copyWith(remindDays: 1));
      await s.savePlanItem(item('Rent', 18000, 1, DateTime(2026, 12, 10)).copyWith(remindDays: ReminderPrefs.billOff));
      final specs = bills();
      expect(specs.map((x) => x.at), [DateTime(2027, 1, 11, 10), DateTime(2027, 1, 12, 10)]);
      expect(specs.any((x) => x.title.startsWith('Rent')), isFalse);
      expect(s.planById('WiFi')!.remindDays, 1);
      expect(s.planById('WiFi')!.copyWith(clearRemind: true).remindDays, isNull);
    });

    test('daily nudge: one alarm per evening for a week, today skipped once something is logged', () async {
      await s.saveReminderPrefs(s.reminderPrefs.copyWith(daily: true, dailyMinutes: 21 * 60));
      var daily = s.reminderSpecs().where((x) => x.key.startsWith('daily:')).toList();
      expect(daily, hasLength(ReminderPrefs.dailyAhead));
      expect(daily.first.at, DateTime(today.year, today.month, today.day, 21));
      // Every key is different: each is its own one-shot alarm, nothing repeats.
      expect(s.reminderSpecs().map((x) => x.key).toSet(), hasLength(s.reminderSpecs().length));
      await s.add(spend(100));
      daily = s.reminderSpecs().where((x) => x.key.startsWith('daily:')).toList();
      expect(daily, hasLength(ReminderPrefs.dailyAhead - 1));
      expect(daily.first.at, DateTime(today.year, today.month, today.day + 1, 21));
    });

    test('budget status', () async {
      await s.saveMoneyPlan(s.plan.copyWith(budgets: {'Food': 300000}));
      await s.add(spend(2500));
      final b = s.budgetFor('Food', s.currentPeriod)!;
      expect(b.ratio, closeTo(.833, .001));
    });
  });

  group('prepaid plans and deposits', () {
    late AppState s;
    setUp(() async {
      s = AppState(MemoryLedgerStore(), clock: () => now);
      await s.load();
      await s.saveProfile(s.profile.copyWith(monthlyPaise: 2507200, salaryDay: 1, onboarded: true));
    });

    test('prepaid plan that ends: covered, nothing to save, reminder 7 days before', () async {
      final yt = item('YouTube Premium', 1490, 12, DateTime(2027, 8, 16)).copyWith(renews: false);
      await s.savePlanItem(yt);
      final slot = yt.slot(s.currentPeriod, now, const [], 1);
      expect(slot.state, DueState.covered);
      expect(slot.reserve, 0);
      expect(s.picture(s.currentPeriod).committed, 0);
      expect(s.reminderSpecs().single.at, DateTime(2027, 8, 9, 10));
    });

    test('deposit: what comes back after one month rent is kept', () async {
      final dep = item('Room deposit', 70000, 0, DateTime(2026, 11, 3), type: PlanType.deposit).copyWith(keep: 1800000);
      await s.savePlanItem(dep);
      expect(dep.refund, 5200000);
      expect(s.activeDeposits, hasLength(1));
      expect(s.picture(s.currentPeriod).committed, 0);
      await s.depositBack(dep, paise: 5200000);
      expect(s.activeDeposits, isEmpty);
      expect(s.entries.single.kind, EntryKind.received);
    });
  });

  test('icon is picked from the name', () {
    expect(iconForName('ACT WiFi'), 'wifi');
    expect(iconForName('Bike service'), 'service');
    expect(iconForName('Room rent'), 'home');
    expect(iconForName('YouTube Premium'), 'movie');
    expect(iconForName('Livpure'), 'water');
    expect(iconForName('Something new'), isNull);
  });
}
