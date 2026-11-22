import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/categories.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/people_models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/overspend.dart';
import 'package:hisaab/state/app_state.dart';

// Every expected number below is worked out by hand in the comments, from the rule in overspend.dart:
// safe(day i) = (free - already gone) ~/ days left from day i, where "already gone" =
// own spending on earlier days + people & deposits up to day i + anything dated after today.
void main() {
  late AppState s;
  var today = DateTime(2026, 11, 4, 18); // 4 Nov: days 1..4 of a 30-day month are measured

  setUp(() async {
    today = DateTime(2026, 11, 4, 18);
    s = AppState(MemoryLedgerStore(), clock: () => today);
    await s.load();
    // ₹30,000 a month, paid on the 1st, nothing set aside: free = 3,000,000 paise.
    await s.saveProfile(s.profile.copyWith(monthlyPaise: 3000000, salaryDay: 1, onboarded: true));
    await s.saveMoneyPlan(s.plan.copyWith(saveTarget: 0, rollover: true));
    await s.savePerson(Person(id: 'r', name: 'Ravi', color: 0, createdAt: today));
  });

  Entry e(int paise, DateTime at, {EntryKind kind = EntryKind.spent, String cat = 'Food'}) => Entry(
    gid: newGid(),
    kind: kind,
    paise: paise,
    title: 'x',
    category: cat,
    method: 'UPI',
    at: at,
    createdAt: today,
  );

  Future<void> seed() async {
    await s.add(e(150000, DateTime(2026, 11, 1, 10))); // day 0: ₹1,500
    await s.add(e(50000, DateTime(2026, 11, 2, 10))); // day 1: ₹500
    await s.setVoid(await s.add(e(900000, DateTime(2026, 11, 2, 11))), true); // voided: ignored
    await s.add(e(290000, DateTime(2026, 11, 3, 9), kind: EntryKind.moved, cat: depositCategory)); // day 2 deposit
    await s.addDeal(
      Deal(
        gid: newGid(),
        title: 'Dinner',
        total: 120000,
        payer: me,
        shares: const {me: 60000, 'r': 60000},
        at: DateTime(2026, 11, 3, 21),
        createdAt: today,
      ),
    ); // day 2: Ravi's ₹600 is "for people"; my ₹600 is my spending that day
    await s.add(e(120000, DateTime(2026, 11, 4, 13))); // day 3 (today): ₹1,200
    await s.add(e(30000, DateTime(2026, 11, 20, 9))); // dated ahead: ₹300, already promised
  }

  test('rollover: each day against its own safe amount', () async {
    await seed();
    final pic = s.picture(s.currentPeriod);
    // Month sums come from the same days.
    expect(pic.spent, 150000 + 50000 + 60000 + 120000 + 30000);
    expect(pic.withPeople, 60000);
    expect(pic.deposits, 290000);

    final c = pic.dayChecks;
    expect(c, hasLength(4));
    // Day 0: gone = 30,000 (dated ahead). (3,000,000 - 30,000) ~/ 30 = 99,000. Spent 150,000 -> over 51,000.
    expect(c[0].safe, 99000);
    expect(c[0].over, 51000);
    // Day 1: gone = 150,000 + 30,000. 2,820,000 ~/ 29 = 97,241. Spent 50,000 -> fine.
    expect(c[1].safe, 97241);
    expect(c[1].isOver, isFalse);
    // Day 2: gone = 200,000 + people 60,000 + deposit 290,000 + 30,000 = 580,000. 2,420,000 ~/ 28 = 86,428.
    // Spent 60,000 (my half of dinner) -> fine.
    expect(c[2].safe, 86428);
    expect(c[2].spent, 60000);
    expect(c[2].isOver, isFalse);
    // Day 3 (today): gone = 260,000 + 350,000 + 30,000 = 640,000. 2,360,000 ~/ 27 = 87,407. Spent 120,000 -> over 32,593.
    expect(c[3].safe, 87407);
    expect(c[3].over, 32593);

    // Today matches Home's "Safe to spend today" exactly: same rule, same numbers.
    expect(pic.todayAllowance, c[3].safe);
    expect(pic.todayLeft, c[3].safe - c[3].spent);

    final log = OverspendLog(c);
    expect(log.count, 2);
    expect(log.measured, 4);
    expect(log.totalOver, 51000 + 32593);
    expect(log.overDays.map((d) => d.day), [DateTime(2026, 11, 4), DateTime(2026, 11, 1)]); // newest first
  });

  test('money received counts for the whole month, like the salary', () async {
    await s.add(e(150000, DateTime(2026, 11, 1, 10))); // day 0: ₹1,500
    await s.add(e(580000, DateTime(2026, 11, 3, 9), kind: EntryKind.received, cat: 'Family support')); // day 2
    final pic = s.picture(s.currentPeriod);
    expect(pic.received, 580000);
    expect(pic.freeToSpend, 3580000);
    final c = pic.dayChecks;
    // Day 0: 3,580,000 ~/ 30 = 119,333 -> spent 150,000, over 30,667.
    expect(c[0].safe, 119333);
    expect(c[0].over, 30667);
    // Day 2: (3,580,000 - 150,000) ~/ 28 = 122,500.
    expect(c[2].safe, 122500);
    // Today (day 3): same as Home: (3,580,000 - 150,000) ~/ 27 = 127,037.
    expect(c[3].safe, 127037);
    expect(pic.todayAllowance, 127037);
  });

  test('no rollover: the same share every day', () async {
    await s.saveMoneyPlan(s.plan.copyWith(rollover: false));
    await seed();
    final log = OverspendLog(s.picture(s.currentPeriod).dayChecks);
    // 3,000,000 ~/ 30 = 100,000 a day. Day 0: 150,000 -> +50,000. Day 3: 120,000 -> +20,000.
    expect(log.checks.map((c) => c.safe).toSet(), {100000});
    expect(log.count, 2);
    expect(log.totalOver, 70000);
  });

  test('a month already over: safe is 0, so every spending day counts in full', () async {
    await s.add(e(3100000, DateTime(2026, 11, 1, 9), cat: 'Shopping')); // day 0: ₹31,000 > the whole month
    await s.add(e(10000, DateTime(2026, 11, 4, 9))); // today: ₹100
    final pic = s.picture(s.currentPeriod);
    final log = OverspendLog(pic.dayChecks);
    // Day 0: 3,000,000 ~/ 30 = 100,000 safe -> over 3,000,000. Day 3: nothing left -> safe 0, over 10,000.
    expect(log.checks[0].over, 3000000);
    expect(log.checks[3].safe, 0);
    expect(log.totalOver, 3010000);
    expect(pic.overBy, 110000);
  });

  test('a past month measures every day; a future month none', () async {
    await seed();
    today = DateTime(2026, 12, 2, 9);
    final nov = s.picture(s.currentPeriod.shift(-1, 1));
    expect(nov.current, isFalse);
    expect(nov.daysLeft, 0);
    expect(nov.todayAllowance, 0);
    expect(nov.dayChecks, hasLength(30));
    expect(s.picture(s.currentPeriod.shift(1, 1)).dayChecks, isEmpty);
  });

  test('months: each one is the same "left" Home and Activity show, newest first', () async {
    await seed();
    await s.add(e(3100000, DateTime(2026, 10, 15, 9))); // October: ₹31,000 out of ₹30,000
    final months = s.monthOutcomes();
    expect(months.map((m) => m.label), ['November 2026', 'October 2026']);
    // Nov: 3,000,000 - spent 410,000 - people 60,000 - deposit 290,000 = 2,240,000.
    expect(months[0].left, 2240000);
    expect(months[0].left, s.picture(s.currentPeriod).left);
    expect(months[0].current, isTrue);
    // Oct: 3,000,000 - 3,100,000 = over by 100,000.
    expect(months[1].overBy, 100000);
    expect(months[1].current, isFalse);
  });

  test('months: nothing logged, nothing listed', () {
    expect(s.monthOutcomes(), isEmpty);
  });
}
