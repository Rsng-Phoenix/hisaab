// Renders the main screens off-screen to PNGs for visual review:
//   flutter test test/screens_test.dart --update-goldens   -> test/goldens/*.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:hisaab/app.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/money.dart';
import 'package:hisaab/data/plan_models.dart';
import 'package:hisaab/data/upi.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/breakdown.dart';
import 'package:hisaab/logic/overspend.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/banks.dart';
import 'package:hisaab/state/splits.dart';
import 'package:hisaab/data/split.dart';
import 'package:hisaab/state/sms_intake.dart';
import 'package:hisaab/theme/look.dart';
import 'package:hisaab/theme/palette.dart';
import 'package:hisaab/ui/widgets/effects.dart';
import 'package:hisaab/ui/widgets/fields.dart' show GlassSheet;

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

Future<AppState> _seeded({bool onboarded = true, String theme = 'dark', DateTime? today}) async {
  final s = AppState(MemoryLedgerStore(clock: () => today ?? now), clock: () => today ?? now);
  await s.load();
  await s.saveProfile(
    Profile(
      name: 'Aarav',
      monthlyPaise: 8500000,
      salaryDay: 1,
      onboarded: onboarded,
      themeMode: theme,
      since: DateTime(2026, 10, 1),
    ),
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
  PlanItem plan(
    String id,
    String name,
    String icon,
    int color,
    int rupees,
    int cycle,
    DateTime due, {
    bool spread = true,
    String cat = 'Bills',
    PlanType type = PlanType.payment,
  }) => PlanItem(
    id: id,
    type: type,
    name: name,
    icon: icon,
    color: color,
    paise: rupees * 100,
    cycleMonths: cycle,
    nextDue: due,
    spread: spread,
    category: cat,
    createdAt: DateTime(2026, 9, 1),
  );
  final rent = plan('rent', 'Rent', 'home', 0xFFA594FF, 18000, 1, DateTime(2026, 11, 1), spread: false, cat: 'Rent');
  await s.savePlanItem(rent);
  await s.markPaid(rent, paise: 1800000, method: 'Bank', at: DateTime(2026, 11, 1, 10, 15));
  await s.savePlanItem(plan('wifi', 'WiFi (Airtel)', 'wifi', 0xFF5AB4FF, 1770, 3, DateTime(2027, 1, 12)));
  await s.savePlanItem(plan('bike', 'Bike service', 'bike', 0xFFFF9F43, 2500, 3, DateTime(2026, 12, 5), cat: 'Travel'));
  await s.savePlanItem(plan('skin', 'Game skin', 'game', 0xFFFF6FB5, 1500, 6, DateTime(2027, 3, 15), cat: 'Fun'));
  await s.savePlanItem(
    plan(
      'ott',
      'OTT 3-month pack',
      'tv',
      0xFF4DD4E8,
      1947,
      3,
      DateTime(2027, 1, 12),
      spread: false,
      cat: 'Subscriptions',
    ),
  );
  await s.savePlanItem(
    plan('power', 'Electricity', 'power', 0xFFFFC857, 1400, 1, DateTime(2026, 11, 26), spread: false),
  );
  await s.savePlanItem(
    plan('phone', 'New phone', 'phone', 0xFF3BE3A6, 60000, 0, DateTime(2027, 6, 1), type: PlanType.goal, cat: 'Goal'),
  );
  await s.savePlanItem(
    plan('goa', 'Goa trip', 'beach', 0xFFFF9F43, 25000, 0, DateTime(2027, 3, 1), type: PlanType.goal, cat: 'Goal'),
  );
  await s.add(
    Entry(
      gid: newGid(),
      kind: EntryKind.moved,
      paise: 1500000,
      title: 'New phone',
      category: 'Goal',
      method: 'Bank',
      at: DateTime(2026, 11, 3, 9),
      createdAt: now,
      link: 'phone',
    ),
  );
  await s.saveMoneyPlan(
    s.plan.copyWith(
      saveTarget: 1500000,
      budgets: {'Food': 600000, 'Travel': 300000, 'Groceries': 500000},
      shortcuts: const [
        Shortcut(title: 'Chai', paise: 2000, category: 'Food', method: 'UPI'),
        Shortcut(title: 'Metro', paise: 4000, category: 'Travel', method: 'UPI'),
        Shortcut(title: 'Lunch', paise: 15000, category: 'Food', method: 'UPI'),
      ],
      salary: const [
        SalaryLine('Basic', 5000000),
        SalaryLine('HRA', 2500000),
        SalaryLine('Special allowance', 2000000),
        SalaryLine('PF', 600000, deduction: true),
        SalaryLine('Income tax (TDS)', 350000, deduction: true),
        SalaryLine('Professional tax', 20000, deduction: true),
      ],
    ),
  );
  await s.saveProfile(s.profile.copyWith(monthlyPaise: 8530000));
  await s.saveUpiIds(const [
    UpiId(app: 'PhonePe', vpa: 'demo@ybl', name: 'Demo', bank: 'BOI'),
    UpiId(app: 'GPay', vpa: 'demo@okaxis', bank: 'BOB'),
  ]);
  // Shared bill + deposit + prepaid plan for the Plan screens.
  await s.savePlanItem(
    PlanItem(
      id: 'act',
      name: 'Home WiFi (200 Mbps)',
      icon: 'wifi',
      color: 0xFFFF6B6B,
      paise: 79600,
      cycleMonths: 3,
      nextDue: DateTime(2027, 2, 5),
      category: 'Bills',
      createdAt: now,
    ),
  );
  await s.savePlanItem(
    PlanItem(
      id: 'yt',
      name: 'Video streaming (1 year)',
      icon: 'movie',
      color: 0xFFFF6B6B,
      paise: 149000,
      cycleMonths: 12,
      nextDue: DateTime(2027, 8, 16),
      spread: false,
      category: 'Subscriptions',
      createdAt: now,
      renews: false,
    ),
  );
  await s.savePlanItem(
    PlanItem(
      id: 'dep',
      type: PlanType.deposit,
      name: 'Room deposit',
      icon: 'home',
      color: 0xFFA594FF,
      paise: 3500000,
      cycleMonths: 0,
      nextDue: DateTime(2026, 11, 3),
      spread: false,
      category: 'Deposit',
      createdAt: now,
      keep: 900000,
      note: 'Give 2 months notice; one month rent is kept.',
    ),
  );
  await s.add(e(EntryKind.spent, 2600, 'Diwali shopping', 'Shopping', 'Card', 35, 17));
  await s.add(e(EntryKind.spent, 9000, 'November rent', 'Rent', 'UPI', 20, 10));
  await s.add(e(EntryKind.spent, 2100, 'Groceries (DMart)', 'Groceries', 'UPI', 9, 19));
  await s.add(e(EntryKind.spent, 1000, 'Maid', 'Bills', 'UPI', 3, 9));
  await s.add(e(EntryKind.spent, 1200, 'Dinner at Toit', 'Food', 'Card', 2, 21));
  await s.setBalance((await s.ensurePerson('Ravi')).id, owesYou: 800000, youOwe: 0);
  await s.setBalance((await s.ensurePerson('Nisha')).id, owesYou: 210000, youOwe: 0);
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

Future<void> _scrollHomeTo(WidgetTester t, String text) => t.scrollUntilVisible(
  find.text(text),
  200,
  scrollable: find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first,
);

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

  testWidgets('set what is really left', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.text('Left to spend'));
    await _settle(t);
    await t.enterText(find.byType(TextField).last, '3400');
    await _settle(t);
    expect(find.textContaining("spent that wasn't tracked"), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/42_set_left.png'));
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
    await t.drag(find.text('Received').last, const Offset(-500, 0));
    await _settle(t);
    await t.pump();
    await t.tap(find.text('Voided'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/05_activity.png'));
  });

  testWidgets('activity: rows that scroll in show at once (no late fade)', (t) async {
    phone(t);
    final s = await _seeded();
    for (var d = 1; d <= 20; d++) {
      for (var k = 0; k < 3; k++) {
        await s.add(
          Entry(
            gid: newGid(),
            kind: EntryKind.spent,
            paise: 10000 + k,
            title: 'Row $d.$k',
            category: 'Food',
            method: 'UPI',
            at: DateTime(2026, 11, d, 9 + k),
            createdAt: now,
          ),
        );
      }
    }
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await t.tap(find.text('Activity').last);
    await _settle(t);
    final list = find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.vertical);
    await t.fling(list.first, const Offset(0, -2500), 6000);
    await t.pump(const Duration(milliseconds: 16)); // one frame later
    // Rows are on screen, and none of them is still see-through waiting to fade in.
    expect(find.descendant(of: list.first, matching: find.textContaining('Row ')), findsWidgets);
    final fading = [
      ...t
          .widgetList<FadeTransition>(find.descendant(of: list.first, matching: find.byType(FadeTransition)))
          .where((f) => f.opacity.value < 1),
      ...t
          .widgetList<Opacity>(find.descendant(of: list.first, matching: find.byType(Opacity)))
          .where((o) => o.opacity < 1),
    ];
    expect(fading, isEmpty);
    await _settle(t);
  });

  testWidgets('add sheet', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    await t.tap(find.text('Add a payment'));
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
    // "More" opens its own window (like the category picker) and closes with Done.
    await t.tap(find.text('More'));
    await _settle(t);
    expect(find.text('Star'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/40_more_window.png'));
    await t.tap(find.text('Star'));
    await _settle(t);
    await t.tap(find.text('Done'));
    await _settle(t);
    expect(find.text('Done'), findsNothing);
    expect(find.text('More · 1 on'), findsOneWidget);
    // With the text keyboard up the number pad hides; tapping the amount closes the keyboard.
    await t.tap(find.byType(TextField));
    t.view.viewInsets = const FakeViewPadding(bottom: 900);
    await _settle(t);
    expect(find.text('Tap the amount to type it'), findsOneWidget);
    await t.tap(find.text('Tap the amount to type it'));
    await t.pump();
    expect(FocusManager.instance.primaryFocus is FocusScopeNode || FocusManager.instance.primaryFocus == null, isTrue);
    t.view.resetViewInsets();
    await _settle(t);
    expect(find.text('Tap the amount to type it'), findsNothing);
  });

  testWidgets('add sheet small phone', (t) async {
    phone(t, w: 360, h: 640);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    await t.tap(find.text('Add a payment'));
    await _settle(t);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/07_add_sheet_small.png'));
  });

  testWidgets('entry detail with history', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await _scrollHomeTo(t, 'Lunch with team'); // Home's recent list sits below the cards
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
    await t.tap(find.text('Profile & income'));
    await _settle(t);
    await t.dragUntilVisible(
      find.text('Missed set-aside goes to the due month'),
      find.byType(Scrollable).last,
      const Offset(0, -300),
    );
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/43_settings_profile.png'));
  });

  testWidgets('save flow adds to ledger', (t) async {
    phone(t);
    final s = await _seeded();
    final before = s.entries.length;
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    await t.tap(find.text('Add a payment'));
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

  Future<void> openPlan(WidgetTester t, String tab) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.text('Plan').last);
    await _settle(t);
    if (tab != 'Upcoming') {
      await t.tap(find.text(tab).last);
      await _settle(t);
    }
  }

  testWidgets('plan upcoming', (t) async {
    await openPlan(t, 'Upcoming');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/10_plan_upcoming.png'));
    // The top card splits bills into paid this month + still setting aside; both add up to the month's
    // bills & set-asides, and tapping it lists what they are made of.
    final s = AppScope.read(t.element(find.text('Paid this month')));
    final b = s.breakdown(s.currentPeriod);
    final split = s.commitmentsSplit(s.currentPeriod);
    expect(split.paid + split.aside, s.picture(s.currentPeriod).committed);
    expect(split.paid, greaterThan(0), reason: 'the seeded month has rent paid');
    await t.tap(find.text('Paid this month'));
    await _settle(t);
    expect(find.text('Where it went'), findsOneWidget);
    expect(b.total(Line.committed), s.picture(s.currentPeriod).committed);
    for (final g in b.groups(Line.committed).where((g) => g.total > 0)) {
      expect(find.text(g.label), findsWidgets);
    }
  });

  testWidgets('plan budget', (t) async {
    await openPlan(t, 'Budget');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/11_plan_budget.png'));
    // Each line opens in place to show what is inside it.
    await t.tap(find.text('Bills & set-asides'));
    await _settle(t);
    expect(find.text('Electricity'), findsWidgets);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/38_budget_open.png'));
  });

  testWidgets('plan goals', (t) async {
    await openPlan(t, 'Goals');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/12_plan_goals.png'));
  });

  testWidgets('plan income', (t) async {
    await openPlan(t, 'Income');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/13_plan_income.png'));
  });

  testWidgets('plan item sheet', (t) async {
    await openPlan(t, 'Upcoming');
    await t.tap(find.text('WiFi (Airtel)'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/14_plan_item.png'));
  });

  testWidgets('plan editor', (t) async {
    await openPlan(t, 'Upcoming');
    await t.dragUntilVisible(find.text('Add upcoming payment'), find.byType(ListView).last, const Offset(0, -300));
    await _settle(t);
    await t.tap(find.text('Add upcoming payment'));
    await _settle(t);
    await t.enterText(find.byType(TextField).first, 'Bike insurance');
    await t.enterText(find.byType(TextField).at(1), '3600');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.tap(find.text('Yearly'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/15_plan_editor.png'));
    // Icon and colour are picked from the icon at the top, not a folded section.
    expect(find.text('Icon and colour'), findsNothing);
    await t.tap(find.byIcon(Icons.edit_rounded).first);
    await _settle(t);
    expect(find.text('Icon and colour'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/39_plan_look.png'));
    await t.tap(find.text('Done').last); // the sheet's Done (plan cards behind have set-aside Done chips)
    await _settle(t);
    expect(find.text('Icon and colour'), findsNothing);
  });

  testWidgets('close period', (t) async {
    phone(t);
    // The card only shows in the first days of a new month.
    await t.pumpWidget(HisaabApp(state: await _seeded(today: DateTime(2026, 11, 4, 19))));
    await _settle(t);
    await t.tap(find.text('October 2026 is over'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/16_close_period.png'));
  });

  testWidgets('home scrolled', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/17_home_scrolled.png'));
  });

  testWidgets('split tab, a person, settle up', (t) async {
    phone(t);
    final s = await _seeded();
    final ravi = s.personNamed('Ravi')!, nisha = s.personNamed('Nisha')!;
    final house = await s.saveGroup(name: 'Flat 4B', members: [ravi.id, nisha.id]);
    await s.saveBill(
      Bill(
        id: newGid(),
        group: house.id,
        at: s.now(),
        title: 'DMart',
        paise: 330000,
        payer: nisha.id,
        shares: {me: 110000, ravi.id: 110000, nisha.id: 110000},
      ),
    );
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await t.tap(find.text('Split').last);
    await _settle(t);
    expect((s.owedTotal, s.youOweTotal), (900000, 0), reason: 'Ravi ₹8,000 + Nisha ₹2,100 − your ₹1,100 DMart share');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/20_split.png'));
    await t.tap(find.text('Flat 4B'));
    await _settle(t);
    expect(find.textContaining('pays'), findsWidgets);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/21_group.png'));
    await t.pageBack();
    await _settle(t);
    await t.tap(find.text('Ravi'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/22_person.png'));
    await t.tap(find.text('Settle up'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/23_settle_up.png'));
    await t.tap(find.text('Save payment'));
    await _settle(t);
    expect(s.balanceWith(ravi.id).owesYou, 0);
  });

  testWidgets('the + opens one menu with everything', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    expect(find.text('Split a bill'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/41_quick_menu.png'));
  });

  testWidgets('UPI QR screen', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    await t.tap(find.text('My UPI QR'));
    await _settle(t);
    await t.enterText(find.byType(TextField).first, '600');
    await _settle(t);
    // Apps first, no codes until one is picked; the note is not filled in for you.
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('Hisaab'), findsNothing);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/30_qr.png'));
    final s = AppScope.read(t.element(find.text('Scan to pay me')));
    final app = s.upiIds.first.app;
    await t.tap(find.text(app).first);
    await _settle(t);
    final mine = s.upiIds.where((i) => i.app == app).toList();
    expect(find.byType(QrImageView), findsNWidgets(mine.length));
    for (final i in mine) {
      expect(find.text(i.vpa), findsOneWidget);
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/31_qr_app.png'));
  });

  Future<void> openSettings(WidgetTester t, String page) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await t.tap(find.byType(Hero).first);
    await _settle(t);
    await t.tap(find.text(page));
    await _settle(t);
  }

  // Themes: a few on Home, plus the Appearance page. Money colours stay the same in all of them.
  for (final l in const [
    ('ocean_dark', Look(theme: ColorTheme.ocean), 'dark'),
    ('lavender_black', Look(theme: ColorTheme.violet, pureBlack: true), 'dark'),
    ('ember_dark', Look(theme: ColorTheme.sunset), 'dark'),
    ('rose_light', Look(theme: ColorTheme.rose), 'light'),
    ('graphite_light', Look(), 'light'),
  ]) {
    testWidgets('look ${l.$1}', (t) async {
      phone(t);
      final s = await _seeded();
      await s.saveLook(l.$2);
      await s.saveProfile(s.profile.copyWith(themeMode: l.$3));
      await t.pumpWidget(HisaabApp(state: s));
      await _settle(t);
      expect(t.element(find.byType(Scaffold).first).pal.accent, l.$3 == 'dark' ? l.$2.theme.dark.accent : l.$2.theme.light.accent);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/50_look_${l.$1}.png'));
    });
  }

  testWidgets('appearance page: picking a theme changes the accent, not money colours', (t) async {
    await openSettings(t, 'Appearance');
    final s = AppScope.read(t.element(find.text('Theme')));
    await t.tap(find.text('Lavender'));
    await _settle(t);
    expect(s.look.theme, ColorTheme.violet);
    final p = t.element(find.text('Theme')).pal;
    expect(p.accent, ColorTheme.violet.dark.accent);
    expect(p.mint, Palette.dark.mint);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/51_appearance.png'));
    // Changing theme again: the new one opens as a circle from the finger over the old one.
    await t.tap(find.text('Ember'));
    // Taking the still picture of the old look needs real time, not the test clock.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/53_theme_reveal.png'));
    await _settle(t);
    expect(s.look.theme, ColorTheme.sunset);
  });

  testWidgets('effects: still glow settles (no loop), aurora keeps drawing, off removes it', (t) async {
    phone(t);
    final s = await _seeded();
    await s.saveLook(const Look(glow: true, aurora: false));
    await t.pumpWidget(HisaabApp(state: s));
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 20),
    );
    final glow = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_GlowPainter');
    expect(glow, findsOneWidget);
    expect(t.binding.hasScheduledFrame, isFalse); // nothing keeps redrawing
    await s.saveLook(s.look.copyWith(aurora: true));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.binding.hasScheduledFrame, isTrue); // the aurora drifts
    await s.saveLook(s.look.copyWith(aurora: false, glow: false));
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 20),
    );
    expect(glow, findsNothing);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('effects: glass sheets follow the switch; motion Off and haptics Off are obeyed', (t) async {
    phone(t);
    final s = await _seeded();
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await t.tap(find.byIcon(Icons.add_rounded));
    await _settle(t);
    await t.tap(find.text('Add a payment'));
    await _settle(t);
    expect(find.byType(GlassSheet), findsNothing); // the entry sheet has its own frame
    Navigator.of(t.element(find.text('New entry'))).pop();
    await _settle(t);
    await t.tap(find.text('Spent').first);
    await _settle(t);
    expect(find.byType(GlassSheet), findsOneWidget);
    Navigator.of(t.element(find.text('Where it went'))).pop();
    await _settle(t);
    await s.saveLook(s.look.copyWith(glass: false, motion: MotionLevel.off, haptics: false));
    await _settle(t);
    await t.tap(find.text('Spent').first);
    await _settle(t);
    expect(find.byType(GlassSheet), findsNothing);
    expect(t.element(find.text('Where it went')).motion(300), Duration.zero);
    var buzzes = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') buzzes++;
      return null;
    });
    await Haptics.selectionClick();
    expect(buzzes, 0);
    await s.saveLook(s.look.copyWith(haptics: true));
    await t.pump();
    await Haptics.selectionClick();
    expect(buzzes, 1);
  });

  testWidgets('celebration: reaching a goal raises it once, and the shell shows it', (t) async {
    phone(t);
    final s = await _seeded();
    await s.savePlanItem(
      PlanItem(
        id: 'g-phone',
        type: PlanType.goal,
        name: 'New phone',
        icon: 'phone',
        color: 0xFF5AB4FF,
        paise: 100000,
        nextDue: DateTime(2027, 3, 1),
        createdAt: now,
      ),
    );
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    Entry save(int rupees) => Entry(
      gid: newGid(),
      kind: EntryKind.moved,
      paise: rupees * 100,
      title: 'Phone fund',
      category: 'Goal',
      method: 'UPI',
      at: now,
      createdAt: now,
      link: 'g-phone',
    );
    await s.add(save(600));
    await t.pump();
    expect(find.textContaining('Goal reached'), findsNothing);
    await s.add(save(400)); // crosses ₹1,000
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Goal reached: New phone'), findsOneWidget);
    await _settle(t);
    await s.add(save(100)); // already reached: no second celebration
    await t.pump();
    expect(s.celebration.value, isNull);
    await _settle(t);
    await _settle(t);
  });

  testWidgets('reminders page: settings change what gets booked', (t) async {
    await openSettings(t, 'Reminders');
    final s = AppScope.read(t.element(find.text('Before a bill is due')));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/41_reminders.png'));
    await t.tap(find.text('5 days').first);
    await _settle(t);
    expect(s.reminderPrefs.billDays, 5);
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    expect(s.reminderPrefs.on, isFalse);
    expect(s.reminderSpecs(), isEmpty);
    expect(find.text('Off: Hisaab sends no notifications'), findsOneWidget);
  });

  testWidgets('bank sms page: off, then on with catch-up and trusted senders', (t) async {
    const native = MethodChannel('hisaab/native');
    var granted = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(native, (call) async {
      return switch (call.method) {
        'smsPermission' => granted ? 'granted' : 'ask',
        'requestSmsPermission' => (granted = true) ? 'granted' : 'ask',
        _ => null,
      };
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(native, null));
    await openSettings(t, 'Bank SMS');
    final s = AppScope.read(t.element(find.text('Read bank SMS')));
    expect(s.smsOn, isFalse, reason: 'off until the person turns it on');
    expect(find.text('Off: Hisaab reads no SMS'), findsOneWidget);
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    expect(s.smsOn, isTrue);
    expect(find.text('Find past payments'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/52_bank_sms.png'));
  });

  testWidgets('budget: type an exact amount to save', (t) async {
    await openPlan(t, 'Budget');
    final s = AppScope.read(t.element(find.text('Save ✎')));
    await t.ensureVisible(find.text('Save ✎'));
    await t.tap(find.text('Save ✎'));
    await _settle(t);
    await t.enterText(find.byType(TextField).last, '1234');
    await t.tap(find.text('Save').last);
    await _settle(t);
    expect(s.plan.saveTarget, 123400);
    expect(find.text('₹1,234'), findsWidgets);
  });

  testWidgets('data & backup page', (t) async {
    await openSettings(t, 'Data & backup');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/31_data.png'));
  });

  testWidgets('security page', (t) async {
    await openSettings(t, 'Security');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/32_security.png'));
  });

  testWidgets('payments & upi page', (t) async {
    await openSettings(t, 'Payments & UPI');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/33_upi.png'));
  });

  testWidgets('goals and deposits', (t) async {
    await openPlan(t, 'Goals');
    await t.drag(find.byType(ListView).last, const Offset(0, -500));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/34_deposits.png'));
  });

  testWidgets('entry detail actions', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await _scrollHomeTo(t, 'Petrol'); // Home's recent list sits below the cards
    await _settle(t);
    await t.tap(find.text('Petrol').first);
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/35_entry_actions.png'));
  });

  testWidgets('split a bank payment: only your share stays in spending', (t) async {
    phone(t);
    final s = await _seeded();
    await s.saveGroup(name: 'Flat 4B', members: [s.personNamed('Ravi')!.id, s.personNamed('Nisha')!.id]);
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await _scrollHomeTo(t, 'Petrol');
    await _settle(t);
    await t.tap(find.text('Petrol').first);
    await _settle(t);
    await t.tap(find.text('Split').last); // the entry's button, above the tab bar
    await _settle(t);
    expect(find.text('3/3 selected'), findsOneWidget, reason: 'the only group is picked, everyone ticked');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/36_split.png'));
    final petrol = s.entries.firstWhere((e) => e.title == 'Petrol');
    final spentBefore = s.picture(s.currentPeriod).spent;
    await t.tap(find.text('Confirm split'));
    await _settle(t);
    final after = s.byGid(petrol.gid)!;
    expect(after.others, petrol.paise * 2 ~/ 3);
    expect(s.picture(s.currentPeriod).spent, spentBefore - after.others);
    expect(s.balanceWith(s.personNamed('Nisha')!.id).owesYou, 210000 + petrol.paise ~/ 3);
  });

  testWidgets('split screen modes: share and percent', (t) async {
    phone(t);
    final s = await _seeded();
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await t.tap(find.text('Split').last);
    await _settle(t);
    await t.tap(find.text('Split a bill'));
    await _settle(t);
    await t.enterText(find.byType(TextField).first, '900');
    await _settle(t);
    await t.tap(find.text('Share'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/36b_split_share.png'));
  });

  testWidgets('set aside sheet lists where the money went', (t) async {
    phone(t);
    await t.pumpWidget(HisaabApp(state: await _seeded()));
    await _settle(t);
    await _scrollHomeTo(t, 'Petrol');
    await _settle(t);
    await t.tap(find.text('Petrol').first);
    await _settle(t);
    await t.tap(find.text('Set aside'));
    await _settle(t);
    expect(find.text('My other account'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/37_set_aside.png'));
  });

  testWidgets('bank balance on Home, its page, and kept money on Owes me', (t) async {
    phone(t);
    final s = await _seeded();
    await s.setBank('Bank of Baroda', 70994);
    await s.setBank('Bank of India', 763700);
    final asha = await s.ensurePerson('Asha');
    await s.savePay(Pay(id: newGid(), at: s.now(), from: asha.id, to: me, paise: 3200000, kind: PayKind.keep));
    await s.setBalance(asha.id, owesYou: 0, youOwe: 3200000 + 871200);
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    expect(find.text('In bank'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/38_home_bank.png'));
    await t.tap(find.text('In bank'));
    await _settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/39_bank_page.png'));
    await t.pageBack();
    await _settle(t);
    await t.tap(find.text('Split').last);
    await _settle(t);
    await t.tap(find.text('Asha'));
    await _settle(t);
    expect(find.textContaining('their money with you ₹32,000'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/40_person_kept.png'));
  });

  testWidgets('overspend card and log show the same numbers', (t) async {
    phone(t);
    final s = await _seeded();
    final log = OverspendLog(s.picture(s.currentPeriod).dayChecks);
    expect(log.count, greaterThan(0)); // the seeded month has days over
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    final card = 'Over on ${log.count} of ${log.measured} days · ${rupees(log.totalOver)} extra';
    expect(find.text(card), findsOneWidget);
    // The card now sits below Recent: scroll it clear of the floating bottom bar before tapping.
    await t.ensureVisible(find.text('Daily budget'));
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -300));
    await _settle(t);
    await t.tap(find.text('Daily budget'));
    await _settle(t);
    expect(find.text('${log.count} of ${log.measured}'), findsOneWidget);
    expect(find.text(rupees(log.totalOver)), findsOneWidget);
    for (final d in log.overDays) {
      expect(find.text('+${rupees(d.over)}'), findsWidgets);
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/36_overspend.png'));
  });

  testWidgets('Home line opens what is inside it, and it adds up', (t) async {
    phone(t);
    final s = await _seeded();
    final b = s.breakdown(s.currentPeriod);
    final spent = b.groups(Line.spent);
    await t.pumpWidget(HisaabApp(state: s));
    await _settle(t);
    await t.tap(find.text('Spent').first);
    await _settle(t);
    expect(find.text('Where it went'), findsOneWidget);
    // The Spent line is open: one row per category with its own total.
    for (final g in spent.take(3)) {
      expect(find.text(g.label), findsWidgets);
      expect(find.text(rupees(g.total)), findsWidgets);
    }
    expect(spent.fold(0, (a, g) => a + g.total), s.picture(s.currentPeriod).spent);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/37_breakdown.png'));
  });
}
