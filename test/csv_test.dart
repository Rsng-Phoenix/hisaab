import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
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
    expect(plan.splitSkipped, 0);
    expect(plan.rows, hasLength(4));
    final s = await fresh();
    final msg = await CsvIo.apply(s, plan);
    expect(msg, 'Added 4');
    expect(s.entries.where((e) => e.kind == EntryKind.moved).single.title, 'Monthly SIP');
    // Again: nothing doubles.
    final again = await CsvIo.apply(s, CsvIo.parse(CsvIo.sample()));
    expect(again, contains('skipped 4'));
  });

  test('older export with split and loan rows: plain rows come in, the rest is left out', () async {
    const old =
        'Date,Time,Type,Name,Amount,Category,Paid via,Note,Starred,Person,Split with,Paid by,Your share,Group,Status\r\n'
        '2026-11-20,09:15,Spent,Chai,45,Food,GPay,,,,,,,,\r\n'
        '2026-11-21,21:00,Spent,Dinner,1200,Food,POP,,,,Asha; Ravi,You,,,\r\n'
        '2026-11-05,12:00,Lent,Cab fare,500,Other,,,,Ravi,,,,,\r\n'
        '2026-11-09,19:00,Got back,Ravi paid me,500,Other,,,,Ravi,,,,,\r\n'
        '2026-11-01,10:00,Received,Salary,25000,Salary,Bank,,,,,,,,\r\n';
    final plan = CsvIo.parse(old);
    expect(plan.errors, isEmpty);
    expect(plan.rows.map((r) => r.name), ['Chai', 'Salary']);
    expect(plan.splitSkipped, 3);
    final s = await fresh();
    final msg = await CsvIo.apply(s, plan);
    expect(msg, 'Added 2 · 3 split / loan rows left out');
    expect(s.entries, hasLength(2));
  });

  test('export -> import into a fresh Hisaab gives the same numbers', () async {
    final a = await fresh();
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

    final text = CsvIo.encode(CsvIo.exportRows(a));
    final b = await fresh();
    final plan = CsvIo.parse(text);
    expect(plan.errors, isEmpty);
    await CsvIo.apply(b, plan);
    expect(b.picture(b.currentPeriod).spent, a.picture(a.currentPeriod).spent);
    expect(b.entries.where((e) => e.voided), hasLength(1));
    final chaiB = b.entries.firstWhere((e) => e.title == 'Chai');
    expect(chaiB.at, chai.at);
    expect(chaiB.method, 'GPay');
    expect(chaiB.important, isTrue);
    expect(CsvIo.exportRows(b).first, CsvIo.headers);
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
