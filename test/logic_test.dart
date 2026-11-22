import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/categories.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/money.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/period.dart';
import 'package:hisaab/state/app_state.dart';

void main() {
  group('money', () {
    test('Indian grouping and paise', () {
      expect(rupees(12345600), '₹1,23,456');
      expect(rupees(4550), '₹45.50');
      expect(rupees(-20000), '−₹200');
      expect(rupees(500, sign: true), '+₹5');
      expect(rupeesShort(15000000), '₹1.5L');
    });
    test('typed amounts round-trip', () {
      expect(parsePaise('1234.5'), 123450);
      expect(parsePaise('0.05'), 5);
      expect(parsePaise(''), 0);
      for (final v in [0, 5, 50, 123450, 99, 100000]) {
        expect(parsePaise(paiseToTyped(v)), v);
      }
    });
  });

  group('periods follow salary day', () {
    test('salary on 28th', () {
      final p = Period.containing(DateTime(2026, 11, 22), 28);
      expect(p.start, DateTime(2026, 10, 28));
      expect(p.end, DateTime(2026, 11, 28));
      expect(p.contains(DateTime(2026, 11, 27, 23, 59)), isTrue);
      expect(p.contains(DateTime(2026, 11, 28)), isFalse);
    });
    test('salary on 31st clamps to short months', () {
      final p = Period.containing(DateTime(2027, 2, 15), 31);
      expect(p.start, DateTime(2027, 1, 31));
      expect(p.end, DateTime(2027, 2, 28));
      final next = p.shift(1, 31);
      expect(next.start, DateTime(2027, 2, 28));
      expect(next.end, DateTime(2027, 3, 31));
    });
    test('day 1 is a calendar month', () {
      final p = Period.containing(DateTime(2026, 11, 22), 1);
      expect(p.label, 'November 2026');
      expect(p.shift(-1, 1).label, 'October 2026');
      expect(p.daysLeft(DateTime(2026, 11, 22, 15)), 9);
    });
  });

  group('ledger', () {
    late AppState s;
    final now = DateTime(2026, 11, 22, 12);
    setUp(() async {
      s = AppState(MemoryLedgerStore(), clock: () => now);
      await s.load();
      await s.saveProfile(s.profile.copyWith(monthlyPaise: 5000000, salaryDay: 1, onboarded: true));
    });

    Entry mk(EntryKind k, int paise, String title, {String cat = 'Food'}) => Entry(
      gid: newGid(),
      kind: k,
      paise: paise,
      title: title,
      category: cat,
      method: 'UPI',
      at: now,
      createdAt: now,
    );

    test('totals: spent and saved come off, received adds', () async {
      await s.add(mk(EntryKind.spent, 45000, 'Lunch'));
      await s.add(mk(EntryKind.moved, 1000000, 'SIP', cat: 'Savings'));
      await s.add(mk(EntryKind.received, 20000, 'Cashback', cat: 'Cashback'));
      final t = s.totals(s.currentPeriod);
      expect(t.spent, 45000);
      expect(t.moved, 1000000);
      expect(t.left, 5000000 + 20000 - 45000 - 1000000);
    });

    test('edit keeps history; void stops counting but stays', () async {
      final e = await s.add(mk(EntryKind.spent, 45000, 'Lunch'));
      await s.revise(e.copyWith(paise: 50000, title: 'Lunch with team'));
      expect(s.entries, hasLength(1));
      expect(s.entries.single.paise, 50000);
      expect(s.entries.single.rev, 2);
      final h = await s.history(e.gid);
      expect(h.map((x) => x.paise), [45000, 50000]);
      expect(Entry.diff(h[0], h[1], rupees), contains('Amount ₹450 → ₹500'));

      await s.setVoid(s.entries.single, true);
      expect(s.entries.single.voided, isTrue);
      expect(s.totals(s.currentPeriod).spent, 0);
      expect(await s.history(e.gid), hasLength(3));
    });

    test('learns category from name', () async {
      await s.add(mk(EntryKind.spent, 9900, 'Swiggy', cat: 'Food'));
      await s.add(mk(EntryKind.spent, 30000, 'Uber', cat: 'Travel'));
      expect(s.suggestCategory('uber', EntryKind.spent), 'Travel');
      expect(s.suggestCategory('swi', EntryKind.spent), 'Food');
      expect(s.suggestCategory('groc', EntryKind.spent), 'Groceries');
      expect(s.suggestCategory('2 shorts', EntryKind.spent), 'Shopping');
      expect(s.suggestCategory('Myntra order', EntryKind.spent), 'Shopping');
      expect(knownCategory('Coca cola'), isNull);
      expect(knownCategory('Participant fee'), isNull);
      expect(knownCategory('Ola ride'), 'Travel');
      expect(knownCategory('Amazon Prime'), 'Subscriptions');
    });

    test('next up is the nearest future reminder', () async {
      await s.add(mk(EntryKind.spent, 100, 'Past').copyWith(remindAt: now.subtract(const Duration(days: 1))));
      await s.add(mk(EntryKind.spent, 100, 'Later').copyWith(remindAt: now.add(const Duration(days: 5))));
      await s.add(mk(EntryKind.spent, 100, 'Soon').copyWith(remindAt: now.add(const Duration(days: 1))));
      expect(s.nextUp?.title, 'Soon');
    });
  });
}
