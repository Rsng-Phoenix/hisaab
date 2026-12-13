// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/money.dart';
import 'package:hisaab/theme/look.dart';
import 'package:hisaab/theme/palette.dart';
import 'package:hisaab/ui/widgets/common.dart';

void main() {
  test('old Appearance saves (accent + backdrop) open in the matching theme', () {
    const old =
        '{"accent":"sunset","backdrop":"amoled","glow":true,"aurora":true,"motion":"calm","glass":false,'
        '"celebrate":true,"haptics":false}';
    final l = Look.decode(old);
    expect(l.theme, ColorTheme.sunset);
    expect(l.pureBlack, isTrue);
    expect(l.glow, isFalse, reason: 'the new look has no wash; it can be turned back on');
    expect(l.aurora, isFalse);
    expect(l.motion, MotionLevel.calm);
    expect(l.glass, isFalse);
    expect(l.haptics, isFalse);
  });

  test('old saves with other backgrounds are not Pure black', () {
    expect(Look.decode('{"accent":"ocean","backdrop":"midnight"}').pureBlack, isFalse);
    expect(Look.decode('{"accent":"ocean","backdrop":"midnight"}').theme, ColorTheme.ocean);
  });

  test('new saves round-trip, glow included', () {
    const l = Look(theme: ColorTheme.rose, pureBlack: true, glow: true, motion: MotionLevel.off);
    expect(Look.decode(l.encode()), l);
  });

  test('empty or broken saves fall back to the default', () {
    expect(Look.decode(null), const Look());
    expect(Look.decode('not json'), const Look());
  });

  test('Pure black only changes dark mode', () {
    const l = Look(pureBlack: true);
    expect(Palette.build(Brightness.dark, l).bg, const Color(0xFF000000));
    expect(Palette.build(Brightness.light, l).bg, ColorTheme.mint.light.bg);
  });

  test('money colours are the same in every theme', () {
    for (final t in ColorTheme.values) {
      for (final b in Brightness.values) {
        final p = Palette.build(b, Look(theme: t));
        final base = b == Brightness.dark ? Palette.dark : Palette.light;
        expect(p.mint, base.mint);
        expect(p.coral, base.coral);
      }
    }
  });

  testWidgets('rolling money lands on the exact number (no digit left half-turned)', (t) async {
    for (final paise in [209800, 3104700, 999900, 100000, 0]) {
      await t.pumpWidget(
        MaterialApp(home: Center(child: CountUpMoney(paise, key: ValueKey(paise), style: const TextStyle(fontSize: 20)))),
      );
      await t.pumpAndSettle();
      // At rest each wheel draws exactly one digit, and together they read the real amount.
      final visible = find
          .byType(Text)
          .evaluate()
          .where((e) => e.findAncestorWidgetOfExactType<Opacity>()?.opacity != 0)
          .map((e) => (e.widget as Text).data)
          .join();
      expect(visible, rupees(paise));
    }
  });
}

