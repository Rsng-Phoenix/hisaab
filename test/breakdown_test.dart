import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/categories.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/people_models.dart';
import 'package:hisaab/data/plan_models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/breakdown.dart';
import 'package:hisaab/state/app_state.dart';

// The dropdowns on Home, Activity and Plan must add up to the line they open from, to the paisa.
void main() {
  final today = DateTime(2026, 11, 10, 18);
  late AppState s;

  Entry e(int paise, String title, String cat, {EntryKind kind = EntryKind.spent, int day = 5}) => Entry(
    gid: newGid(),
    kind: kind,
    paise: paise,
    title: title,
    category: cat,
    method: 'UPI',
    at: DateTime(2026, 11, day, 12),
    createdAt: today,
  );

  setUp(() async {
    s = AppState(MemoryLedgerStore(clock: () => today), clock: () => today);
    await s.load();
    await s.saveProfile(s.profile.copyWith(monthlyPaise: 3000000, salaryDay: 1, onboarded: true));
    await s.saveMoneyPlan(s.plan.copyWith(saveTarget: 200000));
    await s.savePerson(Person(id: 'r', name: 'Ravi', color: 0, createdAt: today));
    await s.add(e(45000, 'Shorts', 'Shopping'));
    await s.add(e(30000, 'Shirt', 'Shopping', day: 6));
    await s.add(e(12050, 'Zepto', 'Quick commerce'));
    await s.setVoid(await s.add(e(999900, 'Oops', 'Shopping')), true); // voided: left out everywhere
    await s.add(e(1300000, 'From Papa', 'Family support', kind: EntryKind.received));
    await s.add(e(50000, 'SIP', 'Savings', kind: EntryKind.moved));
    await s.add(e(149900, 'Purifier deposit', depositCategory, kind: EntryKind.moved));
    await s.addDeal(
      Deal(
        gid: newGid(),
        title: 'Dinner',
        total: 120000,
        payer: me,
        shares: const {me: 60000, 'r': 60000},
        at: DateTime(2026, 11, 7, 21),
        createdAt: today,
      ),
    );
    await s.savePlanItem(
      PlanItem(
        id: 'wifi',
        name: 'WiFi',
        icon: 'wifi',
        color: 0xFF5AB4FF,
        paise: 177000,
        cycleMonths: 3,
        nextDue: DateTime(2027, 1, 12),
        createdAt: today,
      ),
    );
    await s.savePlanItem(
      PlanItem(
        id: 'rent',
        name: 'Rent',
        icon: 'home',
        color: 0xFFA594FF,
        paise: 900000,
        cycleMonths: 1,
        nextDue: DateTime(2026, 11, 25),
        spread: false,
        createdAt: today,
      ),
    );
  });

  test('every line of the breakdown adds up to the same line of the picture', () {
    final p = s.currentPeriod;
    final pic = s.picture(p);
    final b = s.breakdown(p);
    expect(b.total(Line.moneyIn), pic.moneyIn);
    expect(b.total(Line.committed), pic.committed);
    expect(b.total(Line.savings), pic.savingsBucket);
    expect(b.total(Line.people), pic.withPeople);
    expect(b.total(Line.deposits), pic.deposits);
    expect(b.total(Line.spent), pic.spent);
    // ...and so the whole sum gives the same "left".
    final out = [
      Line.committed,
      Line.savings,
      Line.people,
      Line.deposits,
      Line.spent,
    ].fold(0, (a, l) => a + b.total(l));
    expect(b.total(Line.moneyIn) - out, pic.left);
  });

  test('what is inside each line', () {
    final b = s.breakdown(s.currentPeriod);
    // Spending by category, biggest first; voided "Oops" is not there.
    final spent = b.groups(Line.spent);
    expect(spent.map((g) => g.label), ['Shopping', 'Other', 'Quick commerce']); // my half of dinner is Other
    expect(spent[1].total, 60000);
    expect(spent.first.total, 75000);
    expect(spent.first.parts.map((x) => x.title), ['Shirt', 'Shorts']); // newest first
    // Money in: the monthly income plus what came in.
    expect(b.of(Line.moneyIn).map((x) => x.title), [AppState.monthlyIncomeLabel, 'From Papa']);
    // Savings: moved ₹500 of a ₹2,000 target, so ₹1,500 is planned but not moved yet.
    expect({for (final x in b.of(Line.savings)) x.title: x.paise}, {'SIP': 50000, AppState.plannedSavingLabel: 150000});
    // Ravi's half of dinner is "for people"; the deposit is its own line.
    expect(b.of(Line.people).single.paise, 60000);
    expect(b.of(Line.deposits).single.title, 'Purifier deposit');
    // Bills: one line per plan item, with what it means this month.
    expect({for (final x in b.of(Line.committed)) x.title: x.paise}, {'WiFi': 59000, 'Rent': 900000});
  });

  test('Plan > Budget can show a dragged saving amount', () {
    final b = s.breakdown(s.currentPeriod, saveTarget: 400000);
    expect(b.total(Line.savings), 400000);
    final none = s.breakdown(s.currentPeriod, saveTarget: 0);
    expect(none.total(Line.savings), 50000); // what was really moved still counts
  });
}
