import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/services/importer.dart';
import 'package:hisaab/state/app_state.dart';

void main() {
  final now = DateTime(2026, 11, 22, 16);

  Map<String, dynamic> sample() => {
    'hisaab_import': 1,
    'label': 'test',
    'profile': {'salaryDay': 25, 'monthlyPaise': 2507200},
    'plan': {
      'startBalance': 910964,
      'salary': [
        {'n': 'Basic', 'p': 2707200, 'd': false},
        {'n': 'PF', 'p': 200000, 'd': true},
      ],
    },
    'people': [
      {'id': 'a', 'name': 'Asha'},
      {'id': 'b', 'name': 'Bala'},
    ],
    'groups': [
      {
        'id': 'g',
        'name': 'Flat',
        'members': ['a', 'b'],
      },
    ],
    'deals': [
      {
        'gid': 'd1',
        'title': 'Old',
        'total': 10000,
        'payer': 'me',
        'shares': {'a': 10000},
        'group': 'g',
        'category': 'Opening balance',
      },
      {
        'gid': 'd2',
        'title': 'Phone',
        'total': 1800000,
        'payer': 'me',
        'shares': {'b': 1800000},
        'category': 'Opening balance',
      },
    ],
  };

  Future<ImportFile> file(Map<String, dynamic> data) async {
    final dir = await Directory.systemTemp.createTemp('hisaab_import_test');
    final f = File('${dir.path}/x.json');
    await f.writeAsString(jsonEncode(data));
    return ImportFile(f, data);
  }

  test('imports once, skips duplicates, renames the file', () async {
    final s = AppState(MemoryLedgerStore(), clock: () => now);
    await s.load();
    await s.saveProfile(s.profile.copyWith(onboarded: true, since: DateTime(2026, 11, 22, 10), monthlyPaise: 100));
    final f = await file(sample());
    final msg = await Importer.apply(s, f);
    expect(msg, contains('2 people'));
    expect(s.profile.salaryDay, 25);
    expect(s.profile.monthlyPaise, 2507200);
    expect(s.plan.salaryNet, 2507200);
    expect(s.youGet, 1810000);
    expect(await File('${f.file.path}.imported').exists(), isTrue);

    final again = await Importer.apply(s, await file(sample()));
    expect(again, 'Settings updated');
    expect(s.deals, hasLength(2));
  });

  test('every month counts salary, even the one you started in; opening balances move no cash', () async {
    final s = AppState(MemoryLedgerStore(), clock: () => now);
    await s.load();
    await s.saveProfile(s.profile.copyWith(onboarded: true, since: DateTime(2026, 11, 22, 10)));
    await Importer.apply(s, await file(sample()));
    final p = s.currentPeriod;
    expect(p.start, DateTime(2026, 10, 25));
    final pic = s.picture(p);
    expect(pic.income, 2507200);
    expect(pic.withPeople, 0);
    expect(pic.left, 2507200 - pic.committed);
    expect(s.plan.startBalance, 910964); // kept as a note, not used in the maths
  });

  test('history from earlier in the month counts; opening lines are not spending', () async {
    final s = AppState(MemoryLedgerStore(), clock: () => now);
    await s.load();
    await s.saveProfile(s.profile.copyWith(onboarded: true, since: DateTime(2026, 11, 22, 15)));
    await Importer.apply(s, await file(sample()));
    final data = {
      'hisaab_import': 1,
      'void_deals': ['d1'],
      'deals': [
        {
          'gid': 'h1',
          'title': 'Groceries',
          'total': 40000,
          'payer': 'me',
          'shares': {'me': 10000, 'a': 30000},
          'group': 'g',
          'at': '2026-11-10T12:00:00',
          'category': 'Groceries',
        },
        {
          'gid': 'h2',
          'title': 'Match',
          'total': 5000,
          'payer': 'a',
          'shares': {'me': 5000},
          'category': 'Opening balance',
        },
      ],
    };
    await Importer.apply(s, await file(data));
    expect(s.dealByGid('d1')!.voided, isTrue);
    expect(s.entries.where((e) => e.title == 'Groceries'), hasLength(1)); // your share, dated 10 Nov
    expect(s.entries.where((e) => e.title == 'Match'), isEmpty);
    final pic = s.picture(s.currentPeriod);
    expect(pic.spent, 10000); // your share of the 10 Nov groceries counts in November
    expect(pic.withPeople, 30000); // you paid the others' part; it comes back
    expect(pic.left, 2507200 - pic.committed - 10000 - 30000);
  });
}
