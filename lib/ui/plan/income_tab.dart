// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/money.dart';
import '../../data/plan_models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../settings/settings_screen.dart' show DaySelector;
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Salary breakdown (gross -> deductions -> in hand) or a simple "money I have each month".
class IncomeTab extends StatelessWidget {
  const IncomeTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final lines = s.plan.salary;
    final salaried = lines.isNotEmpty;
    final earnings = lines.where((l) => !l.deduction).toList();
    final deductions = lines.where((l) => l.deduction).toList();

    Widget lineRow(SalaryLine l, int idx) => Pressable(
      scale: .99,
      onTap: () => _editLine(context, existing: l),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(
              l.deduction ? Icons.remove_circle_outline_rounded : Icons.add_circle_outline_rounded,
              size: 18,
              color: l.deduction ? p.coral : p.mint,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(l.name, style: ts(14.5, 600, p.text))),
            Text(
              '${l.deduction ? '− ' : ''}${rupees(l.paise)}',
              style: ts(14.5, 700, l.deduction ? p.coral : p.text, tabular: true),
            ),
          ],
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
      children: [
        FadeSlideIn(
          child: Panel(
            gradient: LinearGradient(
              colors: [p.mintSoft, p.surface],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('In hand each month', style: ts(13, 650, p.textDim)),
                CountUpMoney(s.profile.monthlyPaise, style: ts(30, 800, p.text, tabular: true)),
                Text('Arrives on day ${s.profile.salaryDay}', style: ts(12.5, 600, p.mint)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          index: 1,
          child: SwitchRow(
            title: 'I get a salary slip',
            sub: salaried
                ? 'Breakdown below sets your monthly money'
                : 'Turn on to break it down: basic, HRA, PF, tax…',
            value: salaried,
            onChanged: (v) async {
              if (v) {
                final net = s.profile.monthlyPaise;
                await s.saveMoneyPlan(s.plan.copyWith(salary: [SalaryLine('Salary', net > 0 ? net : 0)]));
              } else {
                final ok = await confirm(
                  context,
                  'Remove the breakdown?',
                  'Your monthly money stays at ${rupees(s.profile.monthlyPaise)}; only the lines are removed.',
                  yes: 'Remove',
                  danger: true,
                );
                if (ok) await s.saveMoneyPlan(s.plan.copyWith(salary: const []));
              }
            },
          ),
        ),
        const SizedBox(height: 14),
        if (salaried)
          FadeSlideIn(
            index: 2,
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Earnings', style: ts(13, 700, p.textDim)),
                  for (var k = 0; k < earnings.length; k++) lineRow(earnings[k], k),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Divider(color: p.line),
                  ),
                  Row(
                    children: [
                      Expanded(child: Text('Gross', style: ts(14, 700, p.text))),
                      Text(rupees(s.plan.salaryGross), style: ts(14, 750, p.text, tabular: true)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text('Deductions', style: ts(13, 700, p.textDim)),
                  if (deductions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('PF, income tax, professional tax…', style: ts(13, 500, p.textFaint)),
                    ),
                  for (var k = 0; k < deductions.length; k++) lineRow(deductions[k], k),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Divider(color: p.line),
                  ),
                  Row(
                    children: [
                      Expanded(child: Text('In hand', style: ts(15, 800, p.text))),
                      Text(rupees(s.plan.salaryNet), style: ts(16, 800, p.mint, tabular: true)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: PillChip(
                          dense: true,
                          label: 'Earning',
                          icon: Icons.add_rounded,
                          onTap: () => _editLine(context, deduction: false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PillChip(
                          dense: true,
                          label: 'Deduction',
                          icon: Icons.remove_rounded,
                          color: p.coral,
                          onTap: () => _editLine(context, deduction: true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else
          FadeSlideIn(
            index: 2,
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Money I have each month', style: ts(14, 700, p.text)),
                  const SizedBox(height: 4),
                  Text(
                    'Freelance, business, pocket money — whatever you usually have to run the month.',
                    style: ts(12.5, 500, p.textDim, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  _MonthlyField(initial: s.profile.monthlyPaise),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),
        FadeSlideIn(
          index: 3,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Money arrives on day', style: ts(14, 700, p.text)),
                const SizedBox(height: 10),
                DaySelector(
                  value: s.profile.salaryDay,
                  onChanged: (d) => s.saveProfile(s.profile.copyWith(salaryDay: d)),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your periods run from this day to the day before it next month.',
                  style: ts(12, 500, p.textFaint),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _editLine(BuildContext context, {SalaryLine? existing, bool deduction = false}) =>
      showAppSheet(context, _LineEditor(existing: existing, deduction: existing?.deduction ?? deduction));
}

class _MonthlyField extends StatefulWidget {
  const _MonthlyField({required this.initial});
  final int initial;

  @override
  State<_MonthlyField> createState() => _MonthlyFieldState();
}

class _MonthlyFieldState extends State<_MonthlyField> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial == 0 ? '' : paiseToTyped(widget.initial),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    return MoneyField(
      controller: _c,
      big: true,
      onChanged: (v) => s.saveProfile(s.profile.copyWith(monthlyPaise: parsePaise(v))),
    );
  }
}

class _LineEditor extends StatefulWidget {
  const _LineEditor({this.existing, required this.deduction});
  final SalaryLine? existing;
  final bool deduction;

  @override
  State<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends State<_LineEditor> {
  late final TextEditingController _name = TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _amount = TextEditingController(
    text: widget.existing == null ? '' : paiseToTyped(widget.existing!.paise),
  );

  static const _earn = ['Basic', 'HRA', 'Special allowance', 'Bonus', 'Overtime'];
  static const _deduct = ['PF', 'Income tax (TDS)', 'Professional tax', 'Insurance', 'Loan EMI'];

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _write(List<SalaryLine> lines) async {
    final s = AppScope.read(context);
    final plan = s.plan.copyWith(salary: lines);
    await s.saveMoneyPlan(plan);
    await s.saveProfile(s.profile.copyWith(monthlyPaise: plan.salaryNet < 0 ? 0 : plan.salaryNet));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final valid = _name.text.trim().isNotEmpty && parsePaise(_amount.text) > 0;
    return SheetScaffold(
      title: widget.existing == null
          ? (widget.deduction ? 'Add deduction' : 'Add earning')
          : 'Edit ${widget.existing!.name}',
      trailing: widget.existing == null
          ? null
          : IconButton(
              tooltip: 'Remove',
              icon: Icon(Icons.delete_outline_rounded, color: p.coral),
              onPressed: () async {
                await _write(s.plan.salary.where((l) => !identical(l, widget.existing)).toList());
                if (context.mounted) Navigator.pop(context);
              },
            ),
      action: PrimaryButton(
        label: 'Save',
        icon: Icons.check_rounded,
        onTap: !valid
            ? null
            : () async {
                final line = SalaryLine(_name.text.trim(), parsePaise(_amount.text), deduction: widget.deduction);
                final lines = [...s.plan.salary];
                final at = widget.existing == null ? -1 : lines.indexWhere((l) => identical(l, widget.existing));
                if (at >= 0) {
                  lines[at] = line;
                } else {
                  lines.add(line);
                }
                await _write(lines);
                if (context.mounted) Navigator.pop(context);
              },
      ),
      children: [
        const FieldLabel('Name', top: 4),
        TextField(
          controller: _name,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.sentences,
          style: ts(16, 650, p.text),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final n in widget.deduction ? _deduct : _earn)
              PillChip(dense: true, label: n, onTap: () => setState(() => _name.text = n)),
          ],
        ),
        const FieldLabel('Amount per month'),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {}), big: true),
        const SizedBox(height: 8),
      ],
    );
  }
}
