// Renders the main screens off-screen to PNGs for visual review:
//   flutter test test/screens_test.dart --update-goldens   -> test/goldens/*.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/app.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/state/app_state.dart';

final now = DateTime(2026, 11, 22, 19, 30);

Future<void> _loadFonts() async {
  final manrope = FontLoader('Manrope')..addFont(rootBundle.load('assets/fonts/Manrope-Variable.ttf'));
  await manrope.load();
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final iconsFile = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (iconsFile.existsSync()) {
    final icons = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(iconsFile.readAsBytesSync().buffer)));
    await icons.load();
  }
}

Future<AppState> _seeded({bool onboarded = true, String theme = 'dark'}) async {
  final s = AppState(MemoryLedgerStore(), clock: () => now);
  await s.load();
  await s.saveProfile(
    Profile(name: 'Aarav', monthlyPaise: 8500000, salaryDay: 1, onboarded: onboarded, themeMode: theme),
  );
  if (!onboarded) return s;
  Entry e(
    EntryKind k,
    int rupees,
    String title,
    String cat,
    String method,
    int daysAgo,
    int hour, {
    bool star = false,
    DateTime? remind,
  }) => Entry(
    gid: newGid(),
    kind: k,
    paise: rupees * 100,
    title: title,
    category: cat,
    method: method,
    at: DateTime(now.year, now.month, now.day - daysAgo, hour, 15),
    important: star,
    remindAt: remind,
    createdAt: now,
  );
  await s.add(e(EntryKind.spent, 18000, 'Rent', 'Rent', 'Bank', 21, 10, star: true));
  await s.add(e(EntryKind.moved, 10000, 'Monthly SIP', 'Investment', 'Bank', 20, 9));
  await s.add(e(EntryKind.spent, 2340, 'Big Bazaar', 'Groceries', 'Card', 6, 18));
  await s.add(e(EntryKind.received, 150, 'Amazon cashback', 'Cashback', 'UPI', 4, 12));
  await s.add(e(EntryKind.spent, 649, 'Netflix', 'Subscriptions', 'Card', 3, 21, remind: DateTime(2026, 11, 28, 10)));
  final lunch = await s.add(e(EntryKind.spent, 450, 'Lunch', 'Food', 'UPI', 1, 13));
  await s.revise(lunch.copyWith(paise: 52000, title: 'Lunch with team'));
  final dup = await s.add(e(EntryKind.spent, 320, 'Uber (double)', 'Travel', 'UPI', 0, 9));
  await s.setVoid(dup, true);
  await s.add(e(EntryKind.spent, 320, 'Uber to office', 'Travel', 'UPI', 0, 9));
  await s.add(e(EntryKind.spent, 1200, 'Petrol', 'Fuel', 'UPI', 0, 18));
  return s;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUpAll(_loadFonts);

  void phone(WidgetTester t, {double w = 412, double h = 915}) {
    t.view.devicePixelRatio = 2.625;
    t.view.physicalSize = Size(w * 2.625, h * 2.625);
    addTearDown(t.view.reset);
  }

  testWidgets('onboarding', (t) async {
    phone(t);
    final s = await _seeded(onboarded: false);
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/01_onboarding.png'));
  });

  testWidgets('home dark', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/02_home_dark.png'));
  });

  testWidgets('home light', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded(theme: 'light')));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/03_home_light.png'));
  });

  testWidgets('home small phone 360x640', (t) async {
    phone(t, w: 360, h: 640);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/04_home_small.png'));
  });

  testWidgets('activity', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.text('Activity').last);
    await _settle(t);
    await t.ensureVisible(find.text('Show void'));
    await t.pump();
    await t.tap(find.text('Show void'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/05_activity.png'));
  });

  testWidgets('add sheet', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    for (final k in ['1', '2', '5', '0']) {
      await t.tap(find.text(k).last);
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.enterText(find.byType(TextField), 'Uber');
    await t.testTextInput.receiveAction(TextInputAction.done);
    FocusManager.instance.primaryFocus?.unfocus();
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/06_add_sheet.png'));
  });

  testWidgets('add sheet small phone', (t) async {
    phone(t, w: 360, h: 640);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/07_add_sheet_small.png'));
  });

  testWidgets('entry detail with history', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.text('Lunch with team').first);
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/08_detail.png'));
  });

  testWidgets('settings', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byType(Hero).first);
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/09_settings.png'));
  });

  testWidgets('save flow adds to ledger', (t) async {
    phone(t);
    final s = await _seeded();
    final before = s.entries.length;
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    await t.tap(find.text('9').last);
    await t.tap(find.text('9').last);
    await t.enterText(find.byType(TextField), 'Chai');
    FocusManager.instance.primaryFocus?.unfocus();
    await _settle(t);
    await t.tap(find.text('Save ₹99'));
    await _settle(t);
    expect(s.entries.length, before + 1);
    expect(s.entries.first.title, 'Chai');
    expect(s.entries.first.paise, 9900);
    expect(find.textContaining('Saved ₹99'), findsOneWidget);
  });
}
