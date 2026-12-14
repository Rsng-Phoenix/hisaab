// Hisaab - personal money ledger. (c) 2026 BlackWolf.
// The old Owes me code is in scope here too, so the new calls name their extension (Splits(s)...).
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/owe.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/splits.dart';

import 'legacy/owes_v1.dart' as v1;

void main() {
  group('moving the old Owes me list in', () {
    test('every person keeps exactly the amounts the old list showed, and paybacks still work', () async {
      var now = DateTime(2026, 12, 10, 12);
      final s = AppState(MemoryLedgerStore(clock: () => now), clock: () => now);
      await s.load();
      await s.saveProfile(s.profile.copyWith(monthlyPaise: 6000000, salaryDay: 1, onboarded: true));
      Future<Entry> add(EntryKind kind, int rs, String t) => s.add(
        Entry(gid: newGid(), kind: kind, paise: rs * 100, title: t, category: 'Food', method: 'UPI', at: now, createdAt: now),
      );

      // What people really did with the old tab (old code, old setting).
      await v1.Owes(s).payFor(await add(EntryKind.spent, 500, 'Lunch'), {'Ravi': 25000});
      await v1.Owes(s).saveOwe(name: 'Vikash', paise: 393300); // from a screenshot
      await v1.Owes(s).takeFrom(await add(EntryKind.received, 1000, 'Money received'), 'Vikash', 100000, OweIn.back);
      await v1.Owes(s).setOwe(name: 'Asha', paise: 0, held: 3200000, back: 871200);
      await v1.Owes(s).payFor(await add(EntryKind.spent, 100, 'Recharge'), {'Asha': 10000});
      await v1.Owes(s).takeFrom(await add(EntryKind.received, 200, 'Meena'), 'Meena', 20000, OweIn.borrow);
      final before = {for (final o in v1.Owes(s).owes) o.name: (o.paise, o.held + o.back, o.held, o.counted)};
      final month = s.picture(s.currentPeriod);

      now = DateTime(2026, 12, 14, 12);
      await Splits(s).migrateOwes();
      final after = {
        for (final b in Splits(s).personBalances) b.name: (b.owesYou, b.youOwe, b.kept, b.counted),
      };
      expect(after, before);
      final m2 = s.picture(s.currentPeriod);
      expect((m2.spent, m2.moneyIn), (month.spent, month.moneyIn), reason: 'the month does not move');

      await Splits(s).migrateOwes();
      expect(Splits(s).personBalances.length, 4, reason: 'runs once');

      // Vikash's rest comes back to the month (it was counted as your spending).
      final back = await Splits(s).takeFrom(await add(EntryKind.received, 2933, 'Money received'), 'Vikash', 293300, OweIn.back);
      expect(back.others, 0);
      expect(Splits(s).balanceWith(Splits(s).personNamed('Vikash')!.id).settled, isTrue);
    });
  });
}
