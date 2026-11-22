// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../data/plan_icons.dart';
import '../../logic/people_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import 'people_editors.dart';

/// Opens the split setup for an amount. Returns null if dismissed; a config with no people clears the split.
Future<SplitConfig?> showSplitSheet(BuildContext context, {required int total, SplitConfig? initial}) =>
    showAppSheet<SplitConfig>(context, _SplitSheet(total: total, initial: initial));

class _SplitSheet extends StatefulWidget {
  const _SplitSheet({required this.total, this.initial});
  final int total;
  final SplitConfig? initial;

  @override
  State<_SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<_SplitSheet> {
  late SplitConfig _c = widget.initial ?? const SplitConfig(payer: me, people: [me]);

  @override
  Widget build(BuildContext context) {
    final ok = computeShares(widget.total, _c) != null && _c.people.any((x) => x != me || _c.payer != me);
    return SheetScaffold(
      fixed: true,
      title: 'Split ${rupees(widget.total)}',
      trailing: widget.initial == null
          ? null
          : TextButton(
              onPressed: () => Navigator.pop(context, const SplitConfig(payer: me, people: [])),
              child: const Text('Just me'),
            ),
      action: PrimaryButton(
        label: 'Done',
        icon: Icons.check_rounded,
        onTap: ok ? () => Navigator.pop(context, _c) : null,
      ),
      children: [
        SplitEditor(total: widget.total, config: _c, onChanged: (c) => setState(() => _c = c)),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Paid by · who's in · how to split · live "who owes whom" line.
class SplitEditor extends StatelessWidget {
  const SplitEditor({super.key, required this.total, required this.config, required this.onChanged});
  final int total;
  final SplitConfig config;
  final ValueChanged<SplitConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final c = config;
    final shares = computeShares(total, c);
    final groups = s.activeGroups;
    // People that can pay: you + whoever is in the split.
    final payers = <String>{me, ...c.people}.toList();

    void toggle(String id) {
      HapticFeedback.selectionClick();
      final list = [...c.people];
      list.contains(id) ? list.remove(id) : list.add(id);
      var payer = c.payer;
      if (!list.contains(payer) && payer != me) payer = me;
      onChanged(c.copyWith(people: list, payer: payer, clearGroup: true));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (groups.isNotEmpty) ...[
          const FieldLabel('Group', top: 4),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final g in groups)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PillChip(
                      dense: true,
                      label: g.name,
                      icon: planIcon(g.icon),
                      color: Color(g.color),
                      selected: c.groupId == g.id,
                      onTap: () => onChanged(
                        c.groupId == g.id
                            ? c.copyWith(clearGroup: true)
                            : c.copyWith(groupId: g.id, people: g.everyone, payer: me),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const FieldLabel('Who\'s in'),
        PeoplePicker(includeMe: true, selected: c.people.toSet(), onToggle: toggle),
        const FieldLabel('Paid by'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final id in payers)
              Pressable(
                onTap: () => onChanged(c.copyWith(payer: id)),
                child: AnimatedContainer(
                  duration: context.motion(200),
                  padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
                  decoration: BoxDecoration(
                    color: c.payer == id ? p.amber.withValues(alpha: .15) : p.surface2,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: c.payer == id ? p.amber : Colors.transparent, width: 1.3),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PersonAvatar(id: id, size: 26),
                      const SizedBox(width: 7),
                      Text(s.nameOf(id), style: ts(13.5, 700, p.text)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const FieldLabel('Split'),
        _ModeSwitch(
          value: c.mode,
          onChanged: (m) => onChanged(c.copyWith(mode: m, values: _defaults(m, c.people, total))),
        ),
        const SizedBox(height: 10),
        for (final id in c.people)
          _PersonRow(
            key: ValueKey('${c.mode.name}$id'),
            id: id,
            mode: c.mode,
            value: c.values[id],
            amount: shares?[id] ?? 0,
            onValue: (v) => onChanged(c.copyWith(values: {...c.values, id: v})),
          ),
        const SizedBox(height: 6),
        _Summary(total: total, config: c, shares: shares),
      ],
    );
  }

  static Map<String, int> _defaults(SplitMode m, List<String> people, int total) {
    if (people.isEmpty) return const {};
    return switch (m) {
      SplitMode.equal => const {},
      SplitMode.shares => {for (final x in people) x: 1},
      SplitMode.percent => {
        for (final x in people) x: 10000 ~/ people.length,
      }..update(people.first, (v) => v + 10000 - (10000 ~/ people.length) * people.length),
      SplitMode.exact => computeShares(total, SplitConfig(payer: me, people: people)) ?? const {},
    };
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.value, required this.onChanged});
  final SplitMode value;
  final ValueChanged<SplitMode> onChanged;

  @override
  Widget build(BuildContext context) {
    const labels = {
      SplitMode.equal: 'Equally',
      SplitMode.exact: 'Exact ₹',
      SplitMode.percent: '%',
      SplitMode.shares: 'Shares',
    };
    return Row(
      children: [
        for (final m in SplitMode.values) ...[
          Expanded(
            child: PillChip(dense: true, label: labels[m]!, selected: value == m, onTap: () => onChanged(m)),
          ),
          if (m != SplitMode.shares) const SizedBox(width: 6),
        ],
      ],
    );
  }
}

class _PersonRow extends StatefulWidget {
  const _PersonRow({
    super.key,
    required this.id,
    required this.mode,
    required this.value,
    required this.amount,
    required this.onValue,
  });
  final String id;
  final SplitMode mode;
  final int? value;
  final int amount;
  final ValueChanged<int> onValue;

  @override
  State<_PersonRow> createState() => _PersonRowState();
}

class _PersonRowState extends State<_PersonRow> {
  late final TextEditingController _c = TextEditingController(text: _text(widget.value));

  String _text(int? v) {
    if (v == null) return '';
    return switch (widget.mode) {
      SplitMode.exact => paiseToTyped(v),
      SplitMode.percent => paiseToTyped(v), // percent x100 reads like rupees x100: 3333 -> 33.33
      SplitMode.shares => '$v',
      SplitMode.equal => '',
    };
  }

  int _parse(String t) => switch (widget.mode) {
    SplitMode.shares => int.tryParse(t) ?? 0,
    _ => parsePaise(t),
  };

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final editable = widget.mode != SplitMode.equal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          PersonAvatar(id: widget.id, size: 34),
          const SizedBox(width: 10),
          Expanded(child: Text(s.nameOf(widget.id), style: ts(14.5, 650, p.text))),
          if (editable)
            SizedBox(
              width: 92,
              height: 42,
              child: TextField(
                controller: _c,
                textAlign: TextAlign.end,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (t) => widget.onValue(_parse(t)),
                style: ts(14, 700, p.text, tabular: true),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  prefixText: widget.mode == SplitMode.exact ? '₹' : null,
                  suffixText: switch (widget.mode) {
                    SplitMode.percent => '%',
                    SplitMode.shares => '×',
                    _ => null,
                  },
                ),
              ),
            ),
          const SizedBox(width: 10),
          SizedBox(
            width: 78,
            child: Text(
              rupees(widget.amount),
              textAlign: TextAlign.end,
              style: ts(14, 750, widget.id == me ? p.mint : p.text, tabular: true),
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.total, required this.config, required this.shares});
  final int total;
  final SplitConfig config;
  final Map<String, int>? shares;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final c = config;
    String msg;
    Color color = p.textDim;
    if (c.people.isEmpty) {
      msg = 'Pick who shares this.';
    } else if (shares == null) {
      color = p.coral;
      msg = switch (c.mode) {
        SplitMode.exact =>
          'Amounts add up to ${rupees(c.people.fold<int>(0, (a, x) => a + (c.values[x] ?? 0)))} — need ${rupees(total)}',
        SplitMode.percent =>
          'Percentages add up to ${(c.people.fold<int>(0, (a, x) => a + (c.values[x] ?? 0)) / 100).toStringAsFixed(2)}% — need 100%',
        _ => 'Give at least one person a share',
      };
    } else {
      final lines = <String>[];
      shares!.forEach((who, amt) {
        if (who == c.payer || amt == 0) return;
        lines.add(
          '${s.nameOf(who)} ${who == me ? 'owe' : 'owes'} ${c.payer == me ? 'you' : s.nameOf(c.payer)} ${rupees(amt)}',
        );
      });
      msg = lines.isEmpty ? 'Nobody owes anything on this one.' : lines.join('\n');
      color = p.mint;
    }
    return AnimatedContainer(
      duration: context.motion(220),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(14)),
      child: Text(msg, style: ts(13, 650, color, height: 1.45)),
    );
  }
}
