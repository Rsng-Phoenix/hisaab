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
import '../../logic/reminder_prefs.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../people/people_editors.dart' show PeoplePicker;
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
  late List<String> _with; // others sharing it
  String? _group;
  late bool _renews;
  late final TextEditingController _keep;
  late final TextEditingController _note;
  bool _iconPicked = false; // once you choose an icon, the name stops changing it
  bool _customCycle = false;
  int? _remind; // null = follow Settings > Reminders

  bool get _goal => widget.type == PlanType.goal;
  bool get _deposit => widget.type == PlanType.deposit;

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
    _with = [...?i?.splitWith];
    _group = i?.splitGroup;
    _renews = i?.renews ?? true;
    _keep = TextEditingController(text: i == null || i.keep == 0 ? '' : paiseToTyped(i.keep));
    _note = TextEditingController(text: i?.note ?? '');
    _remind = i?.remindDays;
    if (_deposit) {
      _icon = i?.icon ?? 'home';
      _cycle = 0;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _keep.dispose();
    _note.dispose();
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
      cycleMonths: _goal || _deposit ? 0 : _cycle,
      nextDue: DateTime(_due.year, _due.month, _due.day),
      spread: _goal ? true : (_deposit ? false : _spread),
      category: _goal ? 'Goal' : (_deposit ? depositCategory : _category),
      archived: base?.archived ?? false,
      createdAt: base?.createdAt ?? DateTime.now(),
      note: _note.text.trim(),
      splitWith: _goal ? const [] : _with,
      splitGroup: _goal ? null : _group,
      renews: _goal || _deposit ? true : (_cycle == 0 ? true : _renews),
      keep: _deposit ? parsePaise(_keep.text) : 0,
      remindDays: _goal || _deposit ? null : _remind,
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

  /// Icon and colour, in a window opened from the icon at the top.
  Future<void> _pickLook() async {
    final picked = await showAppSheet<(String, int)>(context, _LookPicker(icon: _icon, color: _color));
    if (picked == null) return;
    setState(() {
      if (picked.$1 != _icon) _iconPicked = true;
      _icon = picked.$1;
      _color = picked.$2;
    });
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
      splitWith: _with,
      renews: _renews,
      createdAt: DateTime.now(),
    );

    return SheetScaffold(
      fixed: true,
      title: widget.item == null ? (_goal ? 'New goal' : (_deposit ? 'New deposit' : 'New upcoming payment')) : 'Edit',
      action: PrimaryButton(label: 'Save', icon: Icons.check_rounded, onTap: _valid ? _save : null),
      children: [
        // Live preview of the card.
        Row(
          children: [
            // Tap the icon to pick another icon and colour.
            Pressable(
              onTap: _pickLook,
              child: Stack(
                clipBehavior: Clip.none,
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
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: p.surface2,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.bg, width: 2),
                      ),
                      child: Icon(Icons.edit_rounded, size: 12, color: p.text),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TextField(
                controller: _name,
                onChanged: (v) => setState(() {
                  if (widget.item == null && !_iconPicked) _icon = iconForName(v) ?? _icon;
                }),
                textCapitalization: TextCapitalization.sentences,
                maxLength: 40,
                style: ts(17, 700, p.text),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: _goal ? 'e.g. New phone' : (_deposit ? 'e.g. Room deposit' : 'e.g. WiFi, Bike service'),
                ),
              ),
            ),
          ],
        ),
        FieldLabel(_goal ? 'Target amount' : (_deposit ? 'Deposit paid (total)' : 'Amount each time (whole bill)')),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {}), big: true, gst: !_goal && !_deposit),
        if (!_goal && !_deposit) ...[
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
        FieldLabel(_goal ? 'Reach it by' : (_deposit ? 'Paid on' : (_renews ? 'Next payment on' : 'Ends on'))),
        PillChip(
          label: DateFormat('EEE, d MMM y').format(_due),
          icon: Icons.event_rounded,
          selected: true,
          onTap: _pickDate,
        ),
        if (!_goal && !_deposit && _cycle != 0) ...[
          const SizedBox(height: 14),
          SwitchRow(
            title: 'Renews',
            sub: _renews
                ? 'Comes back every ${_cycle == 1 ? 'month' : '$_cycle months'}'
                : 'Prepaid and ends on that date. Nothing to save; a reminder 7 days before.',
            value: _renews,
            onChanged: (v) => setState(() => _renews = v),
          ),
        ],
        if (!_goal && !_deposit && _cycle != 1 && _renews) ...[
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
          const FieldLabel('Shared with'),
          _SharePicker(
            group: _group,
            people: _with,
            onChanged: (g, ppl) => setState(() {
              _group = g;
              _with = ppl;
            }),
          ),
          if (_with.isNotEmpty && amount > 0) ...[
            const SizedBox(height: 8),
            Text(
              _deposit
                  ? 'Split ${_with.length + 1} ways: ${rupees(amount ~/ (_with.length + 1))} is yours.'
                  : 'Split ${_with.length + 1} ways: you set aside only your ${rupees(((amount / (_with.length + 1) / 100).ceil()) * 100)}. Mark paid records the rest as owed to you.',
              style: ts(12.5, 650, p.mint, height: 1.4),
            ),
          ],
        ],
        if (_deposit) ...[
          const FieldLabel('Kept when you leave (optional)'),
          MoneyField(controller: _keep, onChanged: (_) => setState(() {}), hint: 'e.g. one month rent'),
          const FieldLabel('Notes'),
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            style: ts(14.5, 600, p.text),
            decoration: const InputDecoration(hintText: 'e.g. With the room owner. 2 months notice before leaving.'),
          ),
        ],
        if (!_goal && !_deposit) ...[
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
          // This bill's own reminder; "Like settings" follows Settings > Reminders.
          const FieldLabel('Remind me'),
          Builder(
            builder: (context) {
              final general = AppScope.of(context).reminderPrefs;
              final options = <(int?, String)>[
                (null, 'Like settings (${general.on ? '${general.billDays} days' : 'off'})'),
                for (final d in ReminderPrefs.dayChoices) (d, d == 1 ? '1 day before' : '$d days before'),
                (ReminderPrefs.billOff, 'Off'),
              ];
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in options)
                    PillChip(
                      dense: true,
                      label: o.$2,
                      icon: o.$1 == ReminderPrefs.billOff ? Icons.notifications_off_rounded : null,
                      selected: _remind == o.$1,
                      onTap: () => setState(() => _remind = o.$1),
                    ),
                ],
              );
            },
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

/// Every icon and colour, with a live preview; Done hands both back.
class _LookPicker extends StatefulWidget {
  const _LookPicker({required this.icon, required this.color});
  final String icon;
  final int color;

  @override
  State<_LookPicker> createState() => _LookPickerState();
}

class _LookPickerState extends State<_LookPicker> {
  late String _icon = widget.icon;
  late int _color = widget.color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final color = Color(_color);
    return SheetScaffold(
      title: 'Icon and colour',
      children: [
        Center(
          child: AnimatedContainer(
            duration: context.motion(220),
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: color.withValues(alpha: .5)),
            ),
            child: Icon(planIcon(_icon), color: color, size: 36),
          ),
        ),
        const FieldLabel('Icon'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final k in planIcons.keys)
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
          ],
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
        const SizedBox(height: 18),
        PrimaryButton(label: 'Done', icon: Icons.check_rounded, onTap: () => Navigator.pop(context, (_icon, _color))),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Pick a group (everyone in it shares, and it follows the group if people join) or individual people.
class _SharePicker extends StatelessWidget {
  const _SharePicker({required this.group, required this.people, required this.onChanged});
  final String? group;
  final List<String> people;
  final void Function(String? group, List<String> people) onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final groups = s.activeGroups;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillChip(
              dense: true,
              label: 'Just me',
              icon: Icons.person_rounded,
              selected: people.isEmpty,
              onTap: () => onChanged(null, const []),
            ),
            for (final g in groups)
              PillChip(
                dense: true,
                label: '${g.name} · ${g.everyone.length}',
                icon: planIcon(g.icon),
                color: Color(g.color),
                selected: group == g.id,
                onTap: () => onChanged(g.id, g.members),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text('or pick people', style: ts(12, 600, p.textFaint)),
        const SizedBox(height: 6),
        PeoplePicker(
          selected: people.toSet(),
          onToggle: (id) {
            final next = [...people];
            next.contains(id) ? next.remove(id) : next.add(id);
            onChanged(null, next);
          },
        ),
      ],
    );
  }
}
