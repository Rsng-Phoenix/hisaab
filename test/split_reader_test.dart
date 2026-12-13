// Split-app screenshot text -> balances with you. Wording copied from a real PhonePe group screen;
// names and amounts made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/split_reader.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/owes.dart';

void main() {
  // What the phone's text reader gives for two screenshots of one group (lines in reading order).
  const shotYou = [
    'Flat 4B',
    'View balance summary',
    'Simplify Balance',
    'People who will get back',
    'Asha',
    '₹11,935',
    'You',
    '₹145',
    'You need to pay ₹8,712 to Asha',
    'You get back ₹4,924 from Meena Rao',
    'You get back ₹3,933 from Ravi',
    'People who need to pay',
    'Meena Rao',
    '₹5,756',
  ];
  const shotAsha = [
    'Asha',
    '₹11,935',
    'Asha gets back ₹8,712 from You',
    'Asha gets back ₹832 from Meena Rao',
    'Asha gets back ₹2,391 from Ravi',
    'You',
    '₹145',
  ];

  test('only lines about you are kept; the same debt on two screens counts once', () {
    final got = readSplitLines([...shotYou, ...shotAsha]);
    String show(SplitBalance b) => '${b.name} ${b.theyOweYou ? 'owes you' : 'you owe'} ${b.paise}';
    expect(got.map(show), ['Asha you owe 871200', 'Meena Rao owes you 492400', 'Ravi owes you 393300']);
    expect(got.first.seen, 2);
  });

  test('a sentence cut over two lines is still read; text-reader slips around the rupee sign are fine', () {
    final got = readSplitLines(['You get back ₹4,924 from', 'Meena Rao', 'You need to pay Rs 1,000.50 to Asha']);
    expect(got.map((b) => (b.name, b.paise)), [('Meena Rao', 492400), ('Asha', 100050)]);
  });

  test('Splitwise-style wording', () {
    final got = readSplitLines(['You owe Asha ₹200', 'Ravi owes you ₹350.75']);
    expect(got.map((b) => (b.name, b.theyOweYou, b.paise)), [('Ravi', true, 35075), ('Asha', false, 20000)]);
  });

  test('nothing about you: nothing found', () {
    expect(readSplitLines(['Asha gets back ₹832 from Meena Rao', 'Total ₹11,935']), isEmpty);
  });

  test('applying sets amounts (never adds twice), matches first names, keeps money you hold', () async {
    final now = DateTime(2026, 12, 14, 12);
    final s = AppState(MemoryLedgerStore(clock: () => now), clock: () => now);
    await s.load();
    await s.setOwe(name: 'Asha', paise: 0, held: 3200000, back: 1100000);
    await s.saveOwe(name: 'Meena', paise: 100000);
    final found = readSplitLines(shotYou);
    final preview = s.splitPreview(found);
    expect(preview.firstWhere((r) => r.found.name == 'Meena Rao').person?.name, 'Meena');
    expect(await s.applySplit(found), 3);
    expect(await s.applySplit(found), 0, reason: 'the same screenshots again change nothing');
    final asha = s.oweNamed('Asha')!;
    expect((asha.back, asha.held), (871200, 3200000));
    expect(s.oweNamed('Meena')!.paise, 492400);
    expect(s.oweNamed('Ravi')!.paise, 393300);
  });

  test('a payment to someone you paid for before is recognised by its UPI ID next time', () async {
    final now = DateTime(2026, 12, 14, 12);
    final s = AppState(MemoryLedgerStore(clock: () => now), clock: () => now);
    await s.load();
    expect(payeeName('UPI payment'), isNull);
    expect(payeeName('Asha Soni'), 'name:asha soni');
    expect(s.oweForPayee('asha01@okhdfc'), isNull);
    await s.saveOwe(name: 'Asha', paise: 0);
    expect(s.paybackMatch(5000, payee: 'asha01@okhdfc'), isNull);
  });
}
