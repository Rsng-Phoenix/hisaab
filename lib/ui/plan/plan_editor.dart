// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/plan_icons.dart';
import '../../data/plan_models.dart';
import '../../data/store.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Add / edit an upcoming payment or a savings goal: name, icon, colour, amount, how often, next date.
Future<PlanItem?> showPlanEditor(BuildContext context, {PlanItem? item, PlanType type = PlanType.payment}) =>
    showAppSheet<PlanItem>(context, PlanEditor(item: item, type: item?.type ?? type));

class PlanEditor extends StatefulWidget {
  const PlanEditor({super.key, this.item, required this.type});
  final PlanItem? item;
  final PlanType type;

  @override
  State<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<PlanEditor> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late String _icon;
  late int _color;
  late int _cycle;
  late DateTime _due;
  late bool _spread;
  late String _category;
  bool _iconsOpen = false;
  bool _customCycle = false;

  bool get _goal => widget.type == PlanType.goal;

  static const _cycles = [(0, 'Once'), (1, 'Monthly'), (3, '3 months'), (6, '6 months'), (12, 'Yearly')];

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    final now = DateTime.now();
    _name = TextEditingController(text: i?.name ?? '');
    _amount = TextEditingController(text: i == null ? '' : paiseToTyped(i.paise));
    _icon = i?.icon ?? (_goal ? 'star' : 'wifi');
    _color = i?.color ?? planColors[_goal ? 2 : 1];
    _cycle = _goal ? 0 : (i?.cycleMonths ?? 1);
    _customCycle = !_cycles.any((c) => c.$1 == _cycle);
    _due = i?.nextDue ?? (_goal ? addMonths(now, 6) : addMonths(DateTime(now.year, now.month, now.day), 1));
    _spread = i?.spread ?? true;
    _category = i?.category ?? 'Bills';
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().isNotEmpty && parsePaise(_amount.text) > 0;

  void _save() {
    if (!_valid) return;
    HapticFeedback.mediumImpact();
    final base = widget.item;
    final item = PlanItem(
      id: base?.id ?? newGid(),
      type: widget.type,
      name: _name.text.trim(),
      icon: _icon,
      color: _color,
      paise: parsePaise(_amount.text),
      cycleMonths: _goal ? 0 : _cycle,
      nextDue: DateTime(_due.year, _due.month, _due.day),
      spread: _goal ? true : _spread,
      category: _goal ? 'Goal' : _category,
      archived: base?.archived ?? false,
      createdAt: base?.createdAt ?? DateTime.now(),
      note: base?.note ?? '',
    );
    AppScope.read(context).savePlanItem(item);
    Navigator.pop(context, item);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
      helpText: _goal ? 'Reach it by' : 'Next payment on',
    );
    if (d != null) setState(() => _due = d);
  }

  Future<void> _pickCategory() async {
    final list = categoriesFor(EntryKind.spent);
    final picked = await showAppSheet<String>(
      context,
      SheetScaffold(
        title: 'Logs under category',
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in list)
                PillChip(
                  label: c.name,
                  icon: c.icon,
                  color: c.color,
                  selected: c.name == _category,
                  onTap: () => Navigator.pop(context, c.name),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
    if (picked != null) setState(() => _category = picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final color = Color(_color);
    final amount = parsePaise(_amount.text);
    final preview = PlanItem(
      id: 'x',
      name: '',
      icon: _icon,
      color: _color,
      paise: amount,
      cycleMonths: _cycle,
      nextDue: _due,
      spread: _spread,
      createdAt: DateTime.now(),
    );
    final iconKeys = planIcons.keys.toList();

    return SheetScaffold(
      fixed: true,
      title: widget.item == null ? (_goal ? 'New goal' : 'New upcoming payment') : 'Edit',
      action: PrimaryButton(label: 'Save', icon: Icons.check_rounded, onTap: _valid ? _save : null),
      children: [
        // Live preview of the card.
        Row(
          children: [
            AnimatedContainer(
              duration: context.motion(260),
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: .5)),
              ),
              child: AnimatedSwitcher(
                duration: context.motion(220),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Icon(planIcon(_icon), key: ValueKey(_icon), color: color, size: 30),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TextField(
                controller: _name,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.sentences,
                maxLength: 40,
                style: ts(17, 700, p.text),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: _goal ? 'e.g. New phone' : 'e.g. WiFi, Bike service',
                ),
              ),
            ),
          ],
        ),
        const FieldLabel('Icon'),
        AnimatedSize(
          duration: context.motion(260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in (_iconsOpen ? iconKeys : iconKeys.take(11)))
                Pressable(
                  onTap: () => setState(() => _icon = k),
                  child: AnimatedContainer(
                    duration: context.motion(180),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: k == _icon ? color.withValues(alpha: .18) : p.surface2,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: k == _icon ? color : Colors.transparent, width: 1.4),
                    ),
                    child: Icon(planIcons[k], size: 21, color: k == _icon ? color : p.textDim),
                  ),
                ),
              Pressable(
                onTap: () => setState(() => _iconsOpen = !_iconsOpen),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(14)),
                  child: Icon(_iconsOpen ? Icons.expand_less_rounded : Icons.more_horiz_rounded, color: p.text),
                ),
              ),
            ],
          ),
        ),
        const FieldLabel('Colour'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in planColors)
              Pressable(
                onTap: () => setState(() => _color = c),
                child: AnimatedContainer(
                  duration: context.motion(200),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: c == _color ? p.text : Colors.transparent, width: 2.5),
                  ),
                  child: c == _color ? Icon(Icons.check_rounded, size: 18, color: p.bg) : null,
                ),
              ),
          ],
        ),
        FieldLabel(_goal ? 'Target amount' : 'Amount each time'),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {}), big: true),
        if (!_goal) ...[
          const FieldLabel('How often'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _cycles)
                PillChip(
                  dense: true,
                  label: c.$2,
                  selected: !_customCycle && _cycle == c.$1,
                  onTap: () => setState(() {
                    _customCycle = false;
                    _cycle = c.$1;
                  }),
                ),
              PillChip(
                dense: true,
                label: _customCycle ? 'Every $_cycle months' : 'Custom',
                selected: _customCycle,
                onTap: () => setState(() {
                  _customCycle = true;
                  if (_cycles.any((c) => c.$1 == _cycle)) _cycle = 2;
                }),
              ),
            ],
          ),
          if (_customCycle) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text('Every', style: ts(14, 600, p.textDim)),
                IconButton(
                  onPressed: _cycle > 2 ? () => setState(() => _cycle--) : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text('$_cycle', style: ts(18, 800, p.text)),
                IconButton(
                  onPressed: _cycle < 36 ? () => setState(() => _cycle++) : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
                Text('months', style: ts(14, 600, p.textDim)),
              ],
            ),
          ],
        ],
        FieldLabel(_goal ? 'Reach it by' : 'Next payment on'),
        PillChip(
          label: DateFormat('EEE, d MMM y').format(_due),
          icon: Icons.event_rounded,
          selected: true,
          onTap: _pickDate,
        ),
        if (!_goal && _cycle != 1) ...[
          const SizedBox(height: 14),
          SwitchRow(
            title: 'Save up for it every month',
            sub: amount > 0
                ? (_spread
                      ? 'Keeps ${rupees(preview.monthlyShare(AppScope.read(context).profile.salaryDay))} aside each month, so it never hits one month hard'
                      : 'The full ${rupees(amount)} comes out of the month it is due')
                : 'Spread the cost across the months before it is due',
            value: _spread,
            onChanged: (v) => setState(() => _spread = v),
          ),
        ],
        if (!_goal) ...[
          const FieldLabel('When paid, log it under'),
          Align(
            alignment: Alignment.centerLeft,
            child: PillChip(
              label: _category,
              icon: categoryNamed(_category).icon,
              color: categoryNamed(_category).color,
              selected: true,
              onTap: _pickCategory,
            ),
          ),
        ],
        if (_goal && amount > 0) ...[
          const SizedBox(height: 14),
          Text(
            'About ${rupees(ceilRupee(amount ~/ (monthsBetween(dayOf(DateTime.now()), dayOf(_due)) + 1).clamp(1, 1200)))} a month to get there.',
            style: ts(13, 600, p.mint),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}
