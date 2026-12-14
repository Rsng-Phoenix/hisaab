// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/owe.dart';
import 'package:hisaab/data/split.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/split_math.dart';
import 'package:hisaab/logic/split_reader.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/banks.dart';
import 'package:hisaab/state/sms_intake.dart';
import 'package:hisaab/state/splits.dart';

void main() {
  group('split maths', () {
    test('amount, share and percent; spare paise go to the first people', () {
      expect(equalShares(10000, ['a', 'b', 'c']), {'a': 3334, 'b': 3333, 'c': 3333});
      expect(computeShares(90000, SplitMode.share, ['a', 'b'], {'a': 2, 'b': 1}), {'a': 60000, 'b': 30000});
      expect(computeShares(10000, SplitMode.percent, ['a', 'b'], {'a': 7000, 'b': 3000}), {'a': 7000, 'b': 3000});
      expect(computeShares(10000, SplitMode.percent, ['a', 'b'], {'a': 7000, 'b': 2000}), isNull, reason: '90%');
      expect(computeShares(10000, SplitMode.amount, ['a', 'b'], {'a': 6000, 'b': 3000}), isNull, reason: '₹10 left');
      expect(computeShares(10000, SplitMode.amount, ['a', 'b'], {'a': 6000, 'b': 4000}), {'a': 6000, 'b': 4000});
    });

    test('Flat 4B: what Vikas and Pooja owe Nisha matches PhonePe', () {
      var n = 0;
      Bill bill(String payer, int rs, Map<String, int> shares) => Bill(
        id: '${n++}',
        at: DateTime(2026, 11, 1),
        title: 'x',
        paise: rs * 100,
        payer: payer,
        shares: {for (final e in shares.entries) e.key: e.value * 100},
      );
      Pay pay(String from, String to, int rs) =>
          Pay(id: '${n++}', at: DateTime(2026, 11, 2), from: from, to: to, paise: rs * 100);
      // Only Vikas's and Pooja's parts of Nisha's bills (the rest is other people's).
      final bills = [
        bill('nisha', 2171 + 2024, {'vikas': 2171, 'pooja': 2024}), // DMart
        bill('nisha', 1443 * 2, {'vikas': 1443, 'pooja': 1443}), // Reliance
        bill('nisha', 75 + 165, {'vikas': 75, 'pooja': 165}), // Fried rice
        bill('nisha', 534, {'vikas': 534}), // Doomsday
        bill('nisha', 250 + 1950, {'pooja': 2200}), // Advance HP gas + gas stove
      ];
      final b = Balances(bills, [pay('vikas', 'nisha', 1832), pay('pooja', 'nisha', 5000)]);
      expect(b.of('vikas', 'nisha'), 239100);
      expect(b.of('pooja', 'nisha'), 83200);
      expect(b.of('nisha', 'vikas'), -239100);
      final check = PairCheck('vikas', 'nisha', bills, [pay('vikas', 'nisha', 1832)]);
      expect((check.aShareOfB, check.aPaidB, check.owes), (422300, 183200, 239100));
    });
  });

  group('splitting in the app', () {
    late AppState s;
    var now = DateTime(2026, 12, 14, 12);

    setUp(() async {
      now = DateTime(2026, 12, 14, 12);
      s = AppState(MemoryLedgerStore(clock: () => now), clock: () => now);
      await s.load();
      await s.saveProfile(s.profile.copyWith(monthlyPaise: 6000000, salaryDay: 1, onboarded: true));
    });

    Future<Entry> add(EntryKind kind, int rupees, String title, {String note = ''}) => s.add(
      Entry(
        gid: newGid(),
        kind: kind,
        paise: rupees * 100,
        title: title,
        category: kind == EntryKind.spent ? 'Food' : 'Other',
        method: 'UPI',
        note: note,
        at: now,
        createdAt: now,
      ),
    );
    Future<Entry> spend(int rs, String title) => add(EntryKind.spent, rs, title);
    Future<Entry> income(int rs, String title) => add(EntryKind.received, rs, title);
    int spent() => s.picture(s.currentPeriod).spent;
    int moneyIn() => s.picture(s.currentPeriod).received; // money in on top of salary
    PersonBalance bal(String name) => s.balanceWith(s.personNamed(name)!.id);

    test('splitting a bank payment counts only your share; splitting again replaces; void undoes', () async {
      final e = await spend(900, 'Dinner');
      final ravi = await s.ensurePerson('Ravi'), asha = await s.ensurePerson('Asha');
      Bill split(Map<String, int> shares) => Bill(
        id: newGid(),
        at: now,
        title: 'Dinner',
        paise: 90000,
        payer: me,
        shares: shares,
        entry: e.gid,
      );
      await s.saveBill(split({me: 30000, ravi.id: 30000, asha.id: 30000}));
      expect(spent(), 30000);
      expect((bal('Ravi').owesYou, bal('Asha').owesYou), (30000, 30000));
      expect(s.owedTotal, 60000);

      await s.saveBill(split({me: 45000, ravi.id: 45000}));
      expect(spent(), 45000);
      expect((bal('Ravi').owesYou, bal('Asha').owesYou), (45000, 0), reason: 'the first split was replaced');

      await s.setVoid(s.byGid(e.gid)!, true);
      expect((bal('Ravi').owesYou, s.owedTotal), (0, 0));
    });

    test('a friend paid for you: you owe them; your month is not touched until you pay', () async {
      final nisha = await s.ensurePerson('Nisha');
      await s.saveBill(
        Bill(id: newGid(), at: now, title: 'DMart', paise: 300000, payer: nisha.id, shares: {nisha.id: 150000, me: 150000}),
      );
      expect((bal('Nisha').youOwe, spent()), (150000, 0));
      // You settle up from your bank: that is your spending (your share of the bill).
      final out = await spend(1500, 'Nisha');
      await s.savePay(Pay(id: newGid(), at: now, from: me, to: nisha.id, paise: 150000, entry: out.gid));
      expect((bal('Nisha').settled, spent()), (true, 150000));
    });

    test('paying more than you owe: the extra is a loan, not spending', () async {
      final nisha = await s.ensurePerson('Nisha');
      await s.setBalance(nisha.id, owesYou: 0, youOwe: 100000);
      final out = await spend(1500, 'Nisha');
      await s.savePay(Pay(id: newGid(), at: now, from: me, to: nisha.id, paise: 150000, entry: out.gid));
      expect(spent(), 100000);
      expect(bal('Nisha').owesYou, 50000);
    });

    test('payback of a split bank payment is not income', () async {
      final e = await spend(500, 'Lunch');
      await s.payFor(e, {'Ravi': 25000});
      expect(spent(), 25000);
      final back = await s.takeFrom(await income(250, 'Money received'), 'Ravi', 25000, OweIn.back);
      expect((back.others, moneyIn()), (25000, 0));
      expect(bal('Ravi').settled, isTrue);
    });

    test('payback of a noted amount (counted as your spending) comes back to your month, part by part', () async {
      final ravi = await s.ensurePerson('Ravi');
      await s.setBalance(ravi.id, owesYou: 25000, youOwe: 0);
      expect(s.paybackRefund('Ravi', 10000), 10000);
      final first = await s.takeFrom(await income(100, 'Money received'), 'Ravi', 10000, OweIn.back);
      expect((first.others, moneyIn()), (0, 10000));
      expect(bal('Ravi').owesYou, 15000);
      final rest = await s.takeFrom(await income(200, 'Money received'), 'Ravi', 20000, OweIn.back);
      expect(rest.others, 5000, reason: 'only ₹150 was still owed; ₹50 more is kept as their money');
      expect((bal('Ravi').owesYou, bal('Ravi').kept, moneyIn()), (0, 5000, 25000));
      await s.setVoid(rest, true);
      expect(bal('Ravi').owesYou, 15000, reason: 'voiding puts the owed amount back');
      expect(s.paybackRefund('Ravi', 15000), 15000);
    });

    test('money to keep or borrowed is not income; giving it back is not spending', () async {
      await s.takeFrom(await income(32000, 'Asha'), 'Asha', 3200000, OweIn.keep);
      await s.takeFrom(await income(11000, 'Asha'), 'Asha', 1100000, OweIn.borrow);
      expect((moneyIn(), bal('Asha').kept, bal('Asha').borrowed, s.theirsTotal), (0, 3200000, 1100000, 4300000));
      final out = await spend(5000, 'Asha');
      await s.savePay(
        Pay(id: newGid(), at: now, from: me, to: bal('Asha').id, paise: 500000, kind: PayKind.giveBack, entry: out.gid),
      );
      expect((spent(), bal('Asha').borrowed, bal('Asha').kept), (0, 600000, 3200000), reason: 'borrowed goes first');
    });

    test('screenshots set amounts (never twice), match first names, keep money you hold', () async {
      await s.takeFrom(await income(32000, 'Asha'), 'Asha', 3200000, OweIn.keep);
      await s.setBalance((await s.ensurePerson('Meena')).id, owesYou: 100000, youOwe: 0);
      const found = [
        SplitBalance(name: 'Asha', paise: 871200, theyOweYou: false),
        SplitBalance(name: 'Meena Rao', paise: 492400, theyOweYou: true),
      ];
      expect(s.splitPreview(found).last.person?.name, 'Meena');
      expect(await s.applySplit(found), 2);
      expect(await s.applySplit(found), 0, reason: 'same screenshots again change nothing');
      expect((bal('Asha').youOwe, bal('Asha').kept), (871200 + 3200000, 3200000));
      expect(bal('Meena').owesYou, 492400);
    });

    test('free after everything = bank + coming back − you owe − set aside', () async {
      await s.setBank('Bank of Baroda', 53200);
      await s.setBank('Bank of India', 763700);
      for (final (name, paise) in [('Vikas', 393300 + 1800000), ('Pooja', 492400)]) {
        await s.setBalance((await s.ensurePerson(name)).id, owesYou: paise, youOwe: 0);
      }
      final her = await s.ensurePerson('Her');
      await s.savePay(Pay(id: newGid(), at: now, from: her.id, to: me, paise: 3200000, kind: PayKind.keep));
      await s.setBalance((await s.ensurePerson('Nisha')).id, owesYou: 0, youOwe: 871200);
      expect(s.bankTotal + s.owedTotal, 3502600, reason: 'a real-life sum');
      expect(s.freeAfterEverything, 3502600 - 3200000 - 871200 - s.earmarked);
    });

    test('a group from a file: names matched, same outside amount moved in, nothing twice', () async {
      // Already on the list before (e.g. from a screenshot): Vikash owes ₹300, you owe Meena ₹50.
      await s.setBalance((await s.ensurePerson('Vikash')).id, owesYou: 30000, youOwe: 0);
      await s.setBalance((await s.ensurePerson('Meena')).id, owesYou: 0, youOwe: 5000);
      final file = SplitImport({
        'group': {'id': 'flat-1', 'name': 'Flat', 'members': ['Vikas', 'Meena', 'Kiran']},
        'bills': [
          {'id': 'b1', 'at': '2026-11-02T12:00:00', 'title': 'Groceries', 'paise': 90000, 'payer': 'You',
           'shares': {'You': 30000, 'Vikas': 30000, 'Kiran': 30000}},
          {'id': 'b2', 'at': '2026-11-03T12:00:00', 'title': 'Gas', 'paise': 10000, 'payer': 'Meena',
           'shares': {'You': 5000, 'Meena': 5000}},
          {'id': 'b3', 'at': '2026-11-04T12:00:00', 'title': 'Oops', 'paise': 1000, 'payer': 'You',
           'shares': {'Kiran': 1000}, 'deleted': true},
        ],
        'pays': [
          {'id': 'p1', 'at': '2026-11-05T12:00:00', 'frm': 'Kiran', 'to': 'You', 'paise': 10000, 'via': 'cash'},
        ],
      });
      expect(file.names, ['Vikas', 'Meena', 'Kiran']);
      expect(s.guessPerson('Vikas')?.name, 'Vikash', reason: 'one letter apart');
      expect(s.guessPerson('Kiran'), isNull);
      expect(file.withYou(), {'Vikas': 30000, 'Meena': -5000, 'Kiran': 20000});
      final ids = {for (final n in file.names) n: s.guessPerson(n)?.id};
      final msg = await s.importSplit(file, ids);
      expect(msg, contains('Vikas, Meena: same amount as before'));
      expect((bal('Vikash').owesYou, bal('Meena').youOwe, bal('Kiran').owesYou), (30000, 5000, 20000));
      expect(s.balances(group: 'flat-1').of(bal('Vikash').id, me), 30000);
      expect(bal('Vikash').counted, 30000, reason: 'you paid it: paid back, it returns to your month');

      await s.importSplit(file, ids);
      expect((bal('Vikash').owesYou, bal('Kiran').owesYou), (30000, 20000), reason: 'same file again adds nothing');
    });

    test('Paid back on a person, then Undo', () async {
      final ravi = await s.ensurePerson('Ravi');
      await s.setBalance(ravi.id, owesYou: 80000, youOwe: 0);
      final pay = await s.settleWith(ravi.id);
      expect(bal('Ravi').settled, isTrue);
      await s.deletePay(pay!.id);
      expect(bal('Ravi').owesYou, 80000);
    });

    test('group balances stay inside the group; the person view adds everything', () async {
      final ravi = await s.ensurePerson('Ravi');
      final house = await s.saveGroup(name: 'House', members: [ravi.id]);
      await s.saveBill(
        Bill(id: newGid(), group: house.id, at: now, title: 'Gas', paise: 100000, payer: me, shares: {me: 50000, ravi.id: 50000}),
      );
      await s.saveBill(Bill(id: newGid(), at: now, title: 'Cab', paise: 20000, payer: ravi.id, shares: {me: 20000}));
      expect(s.balances(group: house.id).of(ravi.id, me), 50000);
      expect(bal('Ravi').owesYou, 30000);
      expect(s.balances(group: house.id).net[me], 50000);
    });

    test('bank popups: exact amount owed asks about a payback; a known UPI ID picks the person', () async {
      await s.setSmsOn(true);
      await s.setBalance((await s.ensurePerson('Meena')).id, owesYou: 492400, youOwe: 0);
      const bobIn =
          'Dear BOB UPI User: Your account is credited with INR 4924.00 on 2026-12-14 11:08:24 PM by UPI Ref No '
          '612340000002; AvlBal: Rs5457.94 - BOB';
      final out = await s.takeSms('JM-BOBSMS-S', bobIn, now);
      expect((out.kind, out.payback?.name), (SmsOutcomeKind.added, 'Meena'));

      String toRavi(String ref, int rs) =>
          'Rs.$rs.00 Dr. from A/C XXXXXX1111 and Cr. to ravi.k@okaxis. Ref:$ref. AvlBal:Rs900.00(x). Not you? Call 1800-BOB';
      final first = await s.takeSms('JD-BOBSMS-S', toRavi('111111111111', 300), now);
      expect(first.person, isNull);
      await s.payFor(first.entry!, {'Ravi': 30000});
      final next = await s.takeSms('JD-BOBSMS-S', toRavi('222222222222', 120), now);
      expect(next.person?.name, 'Ravi');
    });
  });
}
