import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/people_models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/data/upi.dart';
import 'package:hisaab/services/csv_io.dart';
import 'package:hisaab/state/app_state.dart';

void main() {
  final now = DateTime(2026, 11, 22, 18);

  Future<AppState> fresh() async {
    final s = AppState(MemoryLedgerStore(), clock: () => now);
    await s.load();
    await s.saveProfile(s.profile.copyWith(onboarded: true, monthlyPaise: 2500000));
    return s;
  }

  test('sample file imports cleanly: every kind of row', () async {
    final plan = CsvIo.parse(CsvIo.sample());
    expect(plan.errors, isEmpty);
    expect(plan.rows, hasLength(10));
    final s = await fresh();
    final msg = await CsvIo.apply(s, plan);
    expect(msg, contains('Added 10'));
    expect(msg, contains('2 new people'));
    final ravi = s.people.firstWhere((p) => p.name == 'Ravi').id;
    final asha = s.people.firstWhere((p) => p.name == 'Asha').id;
    // Dinner 1200 / 3 (Ravi owes 400) + movie Ravi paid (you owe 450) + lent 500 - got back 500
    expect(s.balanceOf(ravi), 40000 - 45000);
    // Dinner 400 - borrowed 200 + paid back 200
    expect(s.balanceOf(asha), 40000);
    // Again: nothing doubles.
    final again = await CsvIo.apply(s, CsvIo.parse(CsvIo.sample()));
    expect(again, contains('skipped 10'));
  });

  test('export -> import into a fresh Hisaab gives the same numbers', () async {
    final a = await fresh();
    await a.savePerson(Person(id: 'r', name: 'Ravi', color: 0, createdAt: now));
    final chai = await a.add(
      Entry(
        gid: newGid(),
        kind: EntryKind.spent,
        paise: 4500,
        title: 'Chai',
        category: 'Food',
        method: 'GPay',
        at: DateTime(2026, 11, 20, 9, 15),
        createdAt: now,
        important: true,
      ),
    );
    await a
        .add(
          Entry(
            gid: newGid(),
            kind: EntryKind.spent,
            paise: 99900,
            title: 'Oops',
            category: 'Other',
            method: 'UPI',
            at: DateTime(2026, 11, 20, 10),
            createdAt: now,
          ),
        )
        .then((e) => a.setVoid(e, true));
    await a.addDeal(
      a.buildSplit(
        title: 'Dinner',
        total: 120000,
        config: const SplitConfig(payer: me, people: [me, 'r']),
        at: DateTime(2026, 11, 21, 21),
        category: 'Food',
      )!,
      method: 'POP',
    );
    await a.addDeal(
      Deal(
        gid: newGid(),
        title: 'Cab',
        total: 50000,
        payer: me,
        shares: const {'r': 50000},
        at: DateTime(2026, 11, 5),
        createdAt: now,
      ),
    );
    await a.addDeal(
      Deal(
        gid: newGid(),
        kind: DealKind.settle,
        title: 'Ravi paid',
        total: 20000,
        payer: 'r',
        shares: const {me: 20000},
        at: DateTime(2026, 11, 9),
        createdAt: now,
      ),
    );

    final text = CsvIo.encode(CsvIo.exportRows(a));
    final b = await fresh();
    final plan = CsvIo.parse(text);
    expect(plan.errors, isEmpty);
    await CsvIo.apply(b, plan);
    final rb = b.people.firstWhere((p) => p.name == 'Ravi').id;
    expect(b.balanceOf(rb), a.balanceOf('r'));
    expect(b.picture(b.currentPeriod).spent, a.picture(a.currentPeriod).spent);
    expect(b.entries.where((e) => e.voided), hasLength(1));
    final chaiB = b.entries.firstWhere((e) => e.title == 'Chai');
    expect(chaiB.at, chai.at);
    expect(chaiB.method, 'GPay');
    expect(chaiB.important, isTrue);
    expect(b.entries.firstWhere((e) => e.title == 'Dinner').method, 'POP');
  });

  test('dates, times and amounts in common formats', () {
    final plan = CsvIo.parse(
      'Date,Time,Type,Name,Amount\n05/11/2026,9:30 PM,Spent,Zepto,"₹1,039.50"\n2026-11-06,,Received,Refund,Rs 200\nbad,,Spent,X,10\n',
    );
    expect(plan.rows, hasLength(2));
    expect(plan.rows[0].at, DateTime(2026, 11, 5, 21, 30));
    expect(plan.rows[0].paise, 103950);
    expect(plan.rows[1].at, DateTime(2026, 11, 6, 12));
    expect(plan.rows[1].paise, 20000);
    expect(plan.errors.single, contains('Line 4'));
  });

  test('"Saved" and the older "Moved" both mean money moved to savings', () {
    final plan = CsvIo.parse('Date,Type,Name,Amount\n2026-11-05,Saved,SIP,100\n2026-11-06,Moved,SIP,100\n');
    expect(plan.errors, isEmpty);
    expect(plan.rows.map((r) => r.type), ['moved', 'moved']);
  });

  test('UPI link', () {
    expect(validVpa('aarav@ybl'), isTrue);
    expect(validVpa('aarav'), isFalse);
    expect(
      upiLink(vpa: 'aarav@ybl', name: 'Aarav', paise: 60000, note: 'Dinner'),
      'upi://pay?pa=aarav%40ybl&pn=Aarav&am=600.00&cu=INR&tn=Dinner',
    );
  });
}
