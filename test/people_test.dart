import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/people_models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/people_math.dart';
import 'package:hisaab/state/app_state.dart';

void main() {
  final now = DateTime(2026, 11, 22, 12);

  Deal deal(String payer, Map<String, int> shares, {DealKind kind = DealKind.split, String? group}) => Deal(
    gid: newGid(),
    kind: kind,
    title: 't',
    total: shares.values.fold(0, (a, b) => a + b),
    payer: payer,
    shares: shares,
    groupId: group,
    at: now,
    createdAt: now,
  );

  group('splitting', () {
    test('equal split never loses a paisa', () {
      final s = computeShares(100000, const SplitConfig(payer: me, people: [me, 'a', 'b']))!;
      expect(s.values.reduce((a, b) => a + b), 100000);
      expect(s[me], 33334);
      expect(s['a'], 33333);
    });
    test('exact and percent must add up', () {
      expect(
        computeShares(
          1000,
          const SplitConfig(payer: me, people: [me, 'a'], mode: SplitMode.exact, values: {me: 400, 'a': 500}),
        ),
        isNull,
      );
      final pct = computeShares(
        90000,
        const SplitConfig(payer: me, people: [me, 'a'], mode: SplitMode.percent, values: {me: 6000, 'a': 4000}),
      )!;
      expect(pct, {me: 54000, 'a': 36000});
      final shares = computeShares(
        90000,
        const SplitConfig(payer: me, people: [me, 'a'], mode: SplitMode.shares, values: {me: 2, 'a': 1}),
      )!;
      expect(shares, {me: 60000, 'a': 30000});
    });
  });

  group('balances', () {
    test('8k owed to me minus 2k I owe = they owe me 6k', () {
      final ds = [
        deal(me, {'ravi': 800000}),
        deal('ravi', {me: 200000}),
      ];
      expect(balanceWith('ravi', ds), 600000);
      expect(pairwise(ds).single.toString(), 'ravi->me:600000');
    });

    test('settling part of it', () {
      final ds = [
        deal(me, {'ravi': 800000}),
        deal('ravi', {me: 300000}, kind: DealKind.settle),
      ];
      expect(balanceWith('ravi', ds), 500000);
    });

    test('group like Flat 4B: simplify gives fewest payments, same totals', () {
      // Nisha paid rent 30k for 4; you paid groceries 12k for 4; Vikas paid wifi 2k for 4.
      final ds = [
        deal('nisha', {'nisha': 750000, me: 750000, 'tej': 750000, 'sub': 750000}),
        deal(me, {'nisha': 300000, me: 300000, 'tej': 300000, 'sub': 300000}),
        deal('sub', {'nisha': 50000, me: 50000, 'tej': 50000, 'sub': 50000}),
      ];
      final net = netPositions(ds);
      expect(net.values.fold<int>(0, (a, b) => a + b), 0);
      expect(net['nisha'], 2250000 - 300000 - 50000);
      expect(net[me], 900000 - 750000 - 50000);
      final simple = simplify(net);
      final full = pairwise(ds);
      expect(simple.length, lessThanOrEqualTo(full.length));
      // Applying the simplified payments settles everyone.
      final after = Map.of(net);
      for (final t in simple) {
        after[t.from] = after[t.from]! + t.paise;
        after[t.to] = after[t.to]! - t.paise;
      }
      expect(after.values.every((v) => v == 0), isTrue);
    });
  });

  group('state', () {
    late AppState s;
    setUp(() async {
      s = AppState(MemoryLedgerStore(), clock: () => now);
      await s.load();
      await s.saveProfile(s.profile.copyWith(monthlyPaise: 5000000, salaryDay: 1, onboarded: true));
      await s.savePerson(Person(id: 'ravi', name: 'Ravi', color: 0xFF5AB4FF, createdAt: now));
    });

    test('dinner I paid for two: my share is spending, the rest is money with Ravi', () async {
      final before = s.picture(s.currentPeriod).left;
      final d = s.buildSplit(
        title: 'Dinner',
        total: 100000,
        config: const SplitConfig(payer: me, people: [me, 'ravi']),
        at: now,
        category: 'Food',
      )!;
      await s.addDeal(d);
      final mine = s.entryForDeal(d.gid)!;
      expect(mine.paise, 50000);
      expect(mine.category, 'Food');
      expect(s.balanceOf('ravi'), 50000);
      final pic = s.picture(s.currentPeriod);
      expect(pic.spent, 50000);
      expect(pic.withPeople, 50000);
      expect(pic.left, before - 100000); // the whole bill left your pocket
      // Ravi pays back: money returns.
      await s.addDeal(
        Deal(
          gid: newGid(),
          kind: DealKind.settle,
          title: 'Ravi paid you',
          total: 50000,
          payer: 'ravi',
          shares: const {me: 50000},
          at: now,
          createdAt: now,
        ),
      );
      expect(s.balanceOf('ravi'), 0);
      expect(s.picture(s.currentPeriod).left, before - 50000);
    });

    test('Ravi paid for me: nothing leaves my pocket until I pay him back (counted once)', () async {
      final before = s.picture(s.currentPeriod).left;
      final d = s.buildSplit(
        title: 'Movie',
        total: 60000,
        config: const SplitConfig(payer: 'ravi', people: [me, 'ravi']),
        at: now,
        category: 'Fun',
      )!;
      await s.addDeal(d);
      expect(s.balanceOf('ravi'), -30000);
      expect(s.picture(s.currentPeriod).spent, 30000); // my share is my spending
      expect(s.picture(s.currentPeriod).left, before); // but no cash has moved yet
      await s.addDeal(
        Deal(
          gid: newGid(),
          kind: DealKind.settle,
          title: 'Paid Ravi',
          total: 30000,
          payer: me,
          shares: const {'ravi': 30000},
          at: now,
          createdAt: now,
        ),
      );
      expect(s.balanceOf('ravi'), 0);
      expect(s.picture(s.currentPeriod).left, before - 30000);
    });

    test('voiding a split voids my share too; editing keeps history', () async {
      final d = s.buildSplit(
        title: 'Cab',
        total: 40000,
        config: const SplitConfig(payer: me, people: [me, 'ravi']),
        at: now,
      )!;
      final saved = await s.addDeal(d);
      final edited = await s.reviseDeal(saved.copyWith(total: 60000, shares: const {me: 30000, 'ravi': 30000}));
      expect(s.entryForDeal(d.gid)!.paise, 30000);
      expect((await s.dealHistory(d.gid)).length, 2);
      await s.setDealVoid(edited, true);
      expect(s.entryForDeal(d.gid)!.voided, isTrue);
      expect(s.balanceOf('ravi'), 0);
    });

    test('lend with no share of my own creates no spending entry', () async {
      await s.addDeal(
        Deal(
          gid: newGid(),
          title: 'Lent',
          total: 200000,
          payer: me,
          shares: const {'ravi': 200000},
          at: now,
          createdAt: now,
        ),
      );
      expect(s.entries.where((e) => e.kind == EntryKind.spent), isEmpty);
      expect(s.youGet, 200000);
      expect(s.picture(s.currentPeriod).withPeople, 200000);
    });

    test('pay first, split after: your share stays spending, the old line is voided', () async {
      final e = await s.add(
        Entry(
          gid: newGid(),
          kind: EntryKind.spent,
          paise: 90000,
          title: 'Dinner',
          category: 'Food',
          method: 'PhonePe',
          at: now,
          createdAt: now,
        ),
      );
      final d = await s.splitExisting(e, const SplitConfig(payer: me, people: [me, 'ravi']));
      expect(d, isNotNull);
      expect(s.byGid(e.gid)!.voided, isTrue);
      expect(s.entryForDeal(d!.gid)!.paise, 45000);
      expect(s.entryForDeal(d.gid)!.method, 'PhonePe');
      expect(s.balanceOf('ravi'), 45000);
      expect(s.picture(s.currentPeriod).spent, 45000);
    });
  });

  test('a person keeps their photo and kind through the database row; photo can be removed', () {
    final photo = Uint8List.fromList(List.generate(64, (i) => i));
    final p = Person(
      id: 'o',
      name: 'Office',
      color: 1,
      createdAt: DateTime(2026, 11, 22),
      kind: 'company',
      photo: photo,
    );
    final back = Person.fromRow(p.toRow());
    expect(back.photo, photo);
    expect(back.isCompany, isTrue);
    expect(back.copyWith(name: 'Work').photo, photo);
    expect(back.copyWith(clearPhoto: true).photo, isNull);
  });
}
