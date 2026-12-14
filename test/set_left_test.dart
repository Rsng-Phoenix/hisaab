// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/categories.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/banks.dart';

void main() {
  final today = DateTime(2026, 12, 14, 12);
  late AppState s;
  int left() => s.picture(s.currentPeriod).left;

  setUp(() async {
    s = AppState(MemoryLedgerStore(clock: () => today), clock: () => today);
    await s.load();
    await s.saveProfile(s.profile.copyWith(monthlyPaise: 2400000, salaryDay: 1, onboarded: true));
    await s.setBank('Bank of India', 834600);
    await s.add(
      Entry(
        gid: 'lunch',
        kind: EntryKind.spent,
        paise: 1700000,
        title: 'Lunch',
        category: 'Food',
        method: 'UPI',
        at: DateTime(2026, 12, 5, 13),
        createdAt: today,
      ),
    );
  });

  test('typing what you really have adds one "not tracked" spend for the gap', () async {
    expect(left(), 700000);
    expect(s.leftGap(340000), 360000);
    final e = (await s.setLeftTo(340000))!;
    expect((e.kind, e.paise, e.title, e.category), (EntryKind.spent, 360000, AppState.notTrackedSpentTitle, notTrackedCategory));
    expect(left(), 340000);
    expect(s.bankTotal, 834600, reason: 'bank balances are set apart');
    await s.setVoid(e, true);
    expect(left(), 700000, reason: 'void it to undo');
  });

  test('more than the app counts adds money in; the same amount adds nothing', () async {
    final e = (await s.setLeftTo(750000))!;
    expect((e.kind, e.paise, e.title), (EntryKind.received, 50000, AppState.notTrackedInTitle));
    expect(left(), 750000);
    expect(await s.setLeftTo(750000), isNull);
    expect(s.entries.length, 2);
  });
}
