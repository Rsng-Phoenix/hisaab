import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/plan_models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/period.dart';
import 'package:hisaab/logic/plan_math.dart';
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

  test('WiFi every 3 months, saved up monthly', () {
    final wifi = item('WiFi', 1770, 3, DateTime(2027, 1, 12));
    expect(wifi.monthlyShare(1), 59000);
    expect(wifi.slot(per(2026, 11), now, const [], 1).state, DueState.setAside);
    expect(wifi.slot(per(2026, 11), now, const [], 1).reserve, 59000);
    expect(wifi.slot(per(2027, 1), now, const [], 1).state, DueState.due);
    // Added this month: only Nov counts as saved so far (no pretend savings from before).
    expect(wifi.readyBy(now, 1), 59000);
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
    expect(older.readyBy(now, 1), 59000);
    expect(older.readyBy(DateTime(2026, 12, 20), 1), 118000);
    // After paying in Jan, the next cycle (Apr) saves Feb, Mar, Apr.
    final feb = per(2027, 2);
    expect(older.projectedFor(feb).slot(feb, now, const [], 1).state, DueState.setAside);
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
    setUp(() async {
      s = AppState(MemoryLedgerStore(), clock: () => now);
      await s.load();
      await s.saveProfile(s.profile.copyWith(monthlyPaise: 8500000, salaryDay: 1, onboarded: true));
      await s.saveMoneyPlan(s.plan.copyWith(saveTarget: 1000000));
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

    test('closing a period carries the leftover and locks it', () async {
      await s.saveProfile(s.profile.copyWith(since: DateTime(2026, 10, 1)));
      await s.add(spend(1000, at: DateTime(2026, 10, 5)));
      final oct = s.currentPeriod.shift(-1, 1);
      expect(s.periodToClose, oct);
      final left = s.picture(oct).left;
      await s.closePeriod(oct, 'carry');
      expect(s.isClosed(oct), isTrue);
      expect(s.periodToClose, isNull);
      final carried = s.entries.firstWhere((e) => e.category == 'Carried over');
      expect(carried.paise, left);
      expect(carried.kind, EntryKind.received);
      expect(s.currentPeriod.contains(carried.at), isTrue);
      await s.closePeriod(oct, 'carry'); // second close is ignored
      expect(s.entries.where((e) => e.category == 'Carried over'), hasLength(1));
    });

    test('reminders: 3 days before and on the due day', () async {
      await s.savePlanItem(item('WiFi', 1770, 3, DateTime(2027, 1, 12)));
      final specs = s.reminderSpecs();
      expect(specs.map((x) => x.at), containsAll([DateTime(2027, 1, 9, 10), DateTime(2027, 1, 12, 9)]));
    });

    test('budget status', () async {
      await s.saveMoneyPlan(s.plan.copyWith(budgets: {'Food': 300000}));
      await s.add(spend(2500));
      final b = s.budgetFor('Food', s.currentPeriod)!;
      expect(b.ratio, closeTo(.833, .001));
    });
  });
}
