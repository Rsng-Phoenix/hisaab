// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/split.dart';
import '../../data/store.dart';
import '../../logic/split_math.dart';
import '../../state/app_state.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/effects.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import 'group_editor.dart';
import 'people_picker.dart';

/// Opens the split screen. [entry]: a payment from your bank (its amount, paid by you). [bill]: edit a
/// bill. [group]: start in that group. [pick]: people ticked at the start (outside a group).
Future<Bill?> openSplit(BuildContext context, {Entry? entry, Bill? bill, String? group, List<String> pick = const []}) =>
    Navigator.push<Bill>(
      context,
      MaterialPageRoute(builder: (_) => SplitScreen(entry: entry, bill: bill, group: group, pick: pick)),
    );

/// Split a bill, the PhonePe way: total, what for, paid by, then Amount / Share / Percent with a tick
/// per person and "Split equally". Confirm saves it; a bank payment then counts only your share.
class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key, this.entry, this.bill, this.group, this.pick = const []});
  final Entry? entry;
  final Bill? bill;
  final String? group;
  final List<String> pick;

  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  late final Bill? _old = widget.bill;
  late final Entry? _entry = widget.entry ?? (_old?.entry == null ? null : AppScope.read(context).byGid(_old!.entry!));
  late final _total = TextEditingController(text: _startTotal == 0 ? '' : paiseToTyped(_startTotal));
  late final _title = TextEditingController(text: _old?.title ?? widget.entry?.title ?? '');

  late String? _group = _old?.group ?? widget.group ?? _lastGroup();
  late String _payer = _old?.payer ?? me;
  late SplitMode _mode = _old?.mode ?? SplitMode.amount;

  /// Everyone on screen, you first; [_on] are the ticked ones.
  late List<String> _people = _startPeople();
  late Set<String> _on = _old == null ? {..._people} : {..._old.shares.keys};

  final _amounts = <String, TextEditingController>{};
  final _pcts = <String, TextEditingController>{};
  final _parts = <String, int>{};

  int get _startTotal => _old?.paise ?? widget.entry?.paise ?? 0;
  int get _totalPaise => parsePaise(_total.text);
  bool get _locked => _entry != null; // a bank payment: amount and payer are what the bank says

  String? _lastGroup() {
    final s = AppScope.read(context);
    if (widget.pick.isNotEmpty) return null;
    final gs = s.groups;
    return gs.length == 1 ? gs.single.id : null;
  }

  List<String> _startPeople() {
    final s = AppScope.read(context);
    final g = s.groupById(_group);
    final ids = <String>[me, ...?g?.members, ...?_old?.shares.keys, ...widget.pick, if (_old != null) _old.payer];
    return ids.toSet().toList();
  }

  @override
  void initState() {
    super.initState();
    final b = _old;
    if (b != null) {
      for (final id in _people) {
        _amounts[id] = TextEditingController(text: b.shareOf(id) == 0 ? '' : paiseToTyped(b.shareOf(id)));
        _parts[id] = b.mode == SplitMode.share ? (b.weights[id] ?? 0) : 1;
        _pcts[id] = TextEditingController(text: b.mode == SplitMode.percent ? _pctText(b.weights[id] ?? 0) : '');
      }
    } else {
      _equalize();
    }
  }

  @override
  void dispose() {
    _total.dispose();
    _title.dispose();
    for (final c in [..._amounts.values, ..._pcts.values]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _pctText(int x100) {
    final s = (x100 / 100).toStringAsFixed(2);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static int _parsePct(String t) => ((double.tryParse(t.trim()) ?? 0) * 100).round();

  List<String> get _ticked => [for (final id in _people) if (_on.contains(id)) id];

  /// "Split equally": everyone ticked gets the same amount, 1 part, the same percent.
  void _equalize() {
    final ticked = _ticked;
    final eq = equalShares(_totalPaise, ticked);
    final pct = ticked.isEmpty ? <String, int>{} : spread(10000, {for (final id in ticked) id: 1});
    for (final id in _people) {
      (_amounts[id] ??= TextEditingController()).text = eq[id] == null ? '' : paiseToTyped(eq[id]!);
      (_pcts[id] ??= TextEditingController()).text = pct[id] == null ? '' : _pctText(pct[id]!);
      _parts[id] = _on.contains(id) ? 1 : 0;
    }
  }

  Map<String, int> get _weights => switch (_mode) {
    SplitMode.amount => {for (final id in _ticked) id: parsePaise(_amounts[id]!.text)},
    SplitMode.share => {for (final id in _ticked) id: _parts[id] ?? 0},
    SplitMode.percent => {for (final id in _ticked) id: _parsePct(_pcts[id]!.text)},
  };

  Map<String, int>? get _shares => computeShares(_totalPaise, _mode, _ticked, _weights);

  /// What each person's part comes to right now (shown under the name, even while it doesn't add up).
  int _partOf(String id) {
    final ok = _shares;
    if (ok != null) return ok[id] ?? 0;
    if (!_on.contains(id)) return 0;
    return switch (_mode) {
      SplitMode.amount => parsePaise(_amounts[id]!.text),
      SplitMode.percent => _totalPaise * _parsePct(_pcts[id]!.text) ~/ 10000,
      SplitMode.share => 0,
    };
  }

  /// Plain words on what's still wrong, or null when it adds up.
  String? get _problem {
    final total = _totalPaise;
    if (total <= 0) return 'Type the total amount';
    if (_ticked.isEmpty) return 'Tick at least one person';
    switch (_mode) {
      case SplitMode.amount:
        final sum = _weights.values.fold(0, (a, v) => a + v);
        if (sum < total) return '${rupees(total - sum)} left to split';
        if (sum > total) return '${rupees(sum - total)} more than the total';
      case SplitMode.percent:
        final sum = _weights.values.fold(0, (a, v) => a + v);
        if (sum != 10000) return '${_pctText(sum)}% of 100%';
      case SplitMode.share:
        if (_weights.values.every((v) => v <= 0)) return 'Give someone at least 1 part';
    }
    final shares = _shares;
    if (shares == null) return 'It doesn\'t add up yet';
    if (shares.keys.every((id) => id == _payer)) return 'Only ${_payer == me ? 'you are' : 'the payer is'} in it';
    return null;
  }

  Future<void> _pickGroup() async {
    final s = AppScope.read(context);
    final picked = await showAppSheet<String>(context, _GroupSheet(current: _group));
    if (picked == null || !mounted) return;
    var id = picked == '-' ? null : picked;
    if (picked == '+') {
      final g = await editGroup(context);
      if (g == null || !mounted) return;
      id = g.id;
    }
    setState(() {
      _group = id;
      final g = s.groupById(id);
      _people = g == null ? [me, ..._people.where((x) => x != me && _on.contains(x))] : [...g.members];
      _on = {..._people};
      if (!_people.contains(_payer)) _payer = me;
      _equalize();
    });
  }

  Future<void> _pickPayer() async {
    if (_locked) {
      toast(context, 'Paid from your bank, so paid by you');
      return;
    }
    final s = AppScope.read(context);
    final picked = await showAppSheet<String>(
      context,
      SheetScaffold(
        title: 'Paid by',
        children: [
          for (final id in _people)
            Pressable(
              onTap: () => Navigator.pop(context, id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Avatar(id: id, name: s.nameOf(id)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s.nameOf(id), style: ts(15, 650, context.pal.text))),
                    if (id == _payer) Icon(Icons.check_rounded, color: context.pal.mint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (picked != null) setState(() => _payer = picked);
  }

  Future<void> _addPeople() async {
    final ids = await pickPeople(context, picked: _people);
    if (ids == null || !mounted) return;
    setState(() {
      _people = [me, ...ids];
      _on = {..._on.where(_people.contains), ...ids.where((x) => !_people.contains(x) || !_on.contains(x))};
      _on.addAll(ids);
      _equalize();
    });
  }

  void _toggle(String id) {
    Haptics.selectionClick();
    setState(() {
      _on.contains(id) ? _on.remove(id) : _on.add(id);
      if (_mode != SplitMode.share) {
        _equalize();
      } else {
        _parts[id] = _on.contains(id) ? 1 : 0;
      }
    });
  }

  void _toggleAll() {
    setState(() {
      _on = _on.length == _people.length ? {} : {..._people};
      _equalize();
    });
  }

  Future<void> _save() async {
    final s = AppScope.read(context);
    final shares = _shares;
    if (shares == null || _problem != null) return;
    final title = _title.text.trim().isEmpty ? 'Split bill' : _title.text.trim();
    final bill = Bill(
      id: _old?.id ?? newGid(),
      group: _group,
      at: _old?.at ?? _entry?.at ?? s.now(),
      title: title,
      paise: _totalPaise,
      payer: _payer,
      shares: shares,
      mode: _mode,
      weights: _mode == SplitMode.amount ? const {} : _weights,
      entry: _payer == me ? _entry?.gid : null,
      counted: _old?.counted ?? (_payer == me && _entry == null),
    );
    await s.saveBill(bill);
    if (!mounted) return;
    Haptics.mediumImpact();
    Navigator.pop(context, bill);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final g = s.groupById(_group);
    final problem = _problem;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(
          children: [
            // ---- top: back · title · group
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 16, 0),
              child: Row(
                children: [
                  IconButton(icon: Icon(Icons.arrow_back_rounded, color: p.text), onPressed: () => Navigator.pop(context)),
                  Expanded(
                    child: Column(
                      children: [
                        Text(_old == null ? 'Split a bill' : 'Edit split', style: ts(17, 750, p.text)),
                        const SizedBox(height: 4),
                        PillChip(
                          dense: true,
                          dropdown: true,
                          icon: g == null ? Icons.person_rounded : Icons.groups_rounded,
                          label: g?.name ?? 'No group',
                          onTap: _pickGroup,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                children: [
                  // ---- amount
                  Center(child: Text('Total amount', style: ts(13, 700, p.accent))),
                  const SizedBox(height: 4),
                  Center(
                    child: IntrinsicWidth(
                      child: TextField(
                        controller: _total,
                        enabled: !_locked,
                        autofocus: _startTotal == 0,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,2})?'))],
                        onChanged: (_) => setState(_equalize),
                        style: ts(40, 800, p.text, tabular: true),
                        decoration: InputDecoration(
                          hintText: '0',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.accent, width: 2)),
                          prefixIcon: Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Text('₹', style: ts(40, 800, p.textDim)),
                          ),
                          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                        ),
                      ),
                    ),
                  ),
                  if (_locked)
                    Center(
                      child: Text(
                        'From your bank · ${_entry!.title}',
                        style: ts(12.5, 600, p.textDim),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _title,
                    textAlign: TextAlign.center,
                    textCapitalization: TextCapitalization.sentences,
                    style: ts(15, 650, p.text),
                    decoration: const InputDecoration(hintText: 'What is this for?'),
                  ),
                  const SizedBox(height: 16),
                  // ---- paid by
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Paid by', style: ts(15, 700, p.text)),
                      const SizedBox(width: 10),
                      Pressable(
                        onTap: _pickPayer,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: p.line, width: 1.4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Avatar(id: _payer, name: s.nameOf(_payer), size: 30),
                              const SizedBox(width: 8),
                              Text(s.nameOf(_payer), style: ts(14.5, 700, p.text)),
                              if (!_locked) Icon(Icons.arrow_drop_down_rounded, color: p.textDim),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(child: Divider(color: p.line)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text('SPLIT BY', style: ts(12, 750, p.textDim, spacing: 1.2)),
                      ),
                      Expanded(child: Divider(color: p.line)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentSwitch(
                    labels: const ['₹ Amount', 'Share', '% Percent'],
                    index: _mode.index,
                    onChanged: (i) => setState(() {
                      _mode = SplitMode.values[i];
                      _equalize();
                    }),
                  ),
                  const SizedBox(height: 12),
                  // ---- everyone / split equally
                  Row(
                    children: [
                      Pressable(
                        onTap: _toggleAll,
                        child: Row(
                          children: [
                            _Check(on: _on.length == _people.length, some: _on.isNotEmpty),
                            const SizedBox(width: 10),
                            Text('${_on.length}/${_people.length} selected', style: ts(13.5, 650, p.textDim)),
                          ],
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => setState(_equalize),
                        icon: Icon(Icons.refresh_rounded, size: 18, color: p.accent),
                        label: Text('Split equally', style: ts(13.5, 750, p.accent)),
                      ),
                    ],
                  ),
                  for (final id in _people) _row(s, id),
                  if (_group == null)
                    Pressable(
                      onTap: _addPeople,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            const SizedBox(width: 34),
                            Icon(Icons.person_add_alt_1_rounded, color: p.accent, size: 22),
                            const SizedBox(width: 12),
                            Text('Add people', style: ts(14.5, 700, p.accent)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // ---- bottom: what's wrong, or confirm
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
              child: Column(
                children: [
                  AnimatedSwitcher(
                    duration: context.motion(180),
                    child: Text(
                      problem ?? _summary(s),
                      key: ValueKey(problem ?? 'ok'),
                      textAlign: TextAlign.center,
                      style: ts(13, 650, problem == null ? p.mint : p.amber),
                    ),
                  ),
                  const SizedBox(height: 8),
                  PrimaryButton(label: 'Confirm split', onTap: problem == null ? _save : null),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Ravi and Asha owe you ₹500" / "You owe Nisha ₹200".
  String _summary(AppState s) {
    final shares = _shares ?? const {};
    if (_payer == me) {
      final back = shares.entries.where((e) => e.key != me).fold(0, (a, e) => a + e.value);
      return 'You get back ${rupees(back)}';
    }
    final mine = shares[me] ?? 0;
    return mine > 0 ? 'You owe ${s.nameOf(_payer)} ${rupees(mine)}' : 'Not involved: you are not in it';
  }

  Widget _row(AppState s, String id) {
    final p = context.pal;
    final on = _on.contains(id);
    final part = _partOf(id);
    final name = s.nameOf(id);
    final Widget right = switch (_mode) {
      SplitMode.amount => _Field(controller: _amounts[id]!, enabled: on, prefix: '₹', onChanged: () => setState(() {})),
      SplitMode.percent => _Field(controller: _pcts[id]!, enabled: on, suffix: '%', onChanged: () => setState(() {})),
      SplitMode.share => _Stepper(
        value: _parts[id] ?? 0,
        enabled: on,
        onChanged: (v) => setState(() => _parts[id] = v),
      ),
    };
    return AnimatedOpacity(
      duration: context.motion(160),
      opacity: on ? 1 : .45,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Pressable(onTap: () => _toggle(id), child: _Check(on: on)),
            const SizedBox(width: 12),
            Avatar(id: id, name: name, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, 650, p.text)),
                  if (_mode != SplitMode.amount) Text(rupees(part), style: ts(13, 600, p.textDim, tabular: true)),
                ],
              ),
            ),
            right,
          ],
        ),
      ),
    );
  }
}

/// Green tick box ([some]: a dash when only some are ticked).
class _Check extends StatelessWidget {
  const _Check({required this.on, this.some = false});
  final bool on;
  final bool some;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final filled = on || some;
    return AnimatedContainer(
      duration: context.motion(160),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: filled ? p.mint : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: filled ? p.mint : p.textFaint, width: 1.6),
      ),
      child: filled ? Icon(on ? Icons.check_rounded : Icons.remove_rounded, size: 18, color: p.onMint) : null,
    );
  }
}

/// Small underlined number field for one person's amount or percent.
class _Field extends StatelessWidget {
  const _Field({required this.controller, required this.enabled, required this.onChanged, this.prefix, this.suffix});
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onChanged;
  final String? prefix, suffix;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      width: 112,
      child: TextField(
        controller: controller,
        enabled: enabled,
        textAlign: TextAlign.right,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,2})?'))],
        onChanged: (_) => onChanged(),
        style: ts(17, 750, p.text, tabular: true),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          hintText: '0',
          prefixText: prefix,
          suffixText: suffix,
          prefixStyle: ts(17, 750, p.textDim),
          suffixStyle: ts(17, 750, p.textDim),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          border: UnderlineInputBorder(borderSide: BorderSide(color: p.line)),
          enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.line)),
          focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.accent, width: 2)),
        ),
      ),
    );
  }
}

/// − n + for parts.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.enabled, required this.onChanged});
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget btn(IconData icon, int next) => Pressable(
      onTap: enabled && next >= 0 ? () => onChanged(next) : null,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.accent.withValues(alpha: enabled ? .7 : .25), width: 1.4),
        ),
        child: Icon(icon, size: 20, color: p.accent),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(Icons.remove_rounded, value - 1),
        SizedBox(
          width: 36,
          child: Text('$value', textAlign: TextAlign.center, style: ts(17, 750, p.text, tabular: true)),
        ),
        btn(Icons.add_rounded, value + 1),
      ],
    );
  }
}

/// Group picker: your groups, "No group", or a new one. Returns a group id, '-' or '+'.
class _GroupSheet extends StatelessWidget {
  const _GroupSheet({required this.current});
  final String? current;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    Widget row(String value, IconData icon, String label, String? sub, bool on) => Pressable(
      onTap: () => Navigator.pop(context, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconBubble(icon: icon, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: ts(15, 700, p.text)),
                  if (sub != null) Text(sub, style: ts(12.5, 500, p.textDim)),
                ],
              ),
            ),
            if (on) Icon(Icons.check_rounded, color: p.mint),
          ],
        ),
      ),
    );
    return SheetScaffold(
      title: 'Split with',
      children: [
        for (final g in s.groups)
          row(g.id, Icons.groups_rounded, g.name, g.members.map(s.nameOf).join(', '), g.id == current),
        row('-', Icons.person_rounded, 'No group', 'Pick people one by one', current == null),
        row('+', Icons.group_add_rounded, 'New group', null, false),
      ],
    );
  }
}
