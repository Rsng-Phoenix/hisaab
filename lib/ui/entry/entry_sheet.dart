// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../data/plan_icons.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../people/split_editor.dart';
import '../widgets/entry_tile.dart';
import '../widgets/fields.dart' show fixedSheetHeight;

/// Opens the add / edit sheet. Returns the saved entry, or null if dismissed.
/// [preset] pre-fills a new entry (e.g. "Add money" to a goal) without editing anything.
Future<Entry?> showEntrySheet(BuildContext context, {Entry? editing, Entry? preset, EntryKind kind = EntryKind.spent}) {
  return showModalBottomSheet<Entry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.pal.surface,
    sheetAnimationStyle: AnimationStyle(
      duration: context.motion(420),
      curve: Curves.easeOutCubic,
      reverseDuration: context.motion(260),
    ),
    builder: (_) => EntrySheet(editing: editing, preset: preset, initialKind: kind),
  );
}

class EntrySheet extends StatefulWidget {
  const EntrySheet({super.key, this.editing, this.preset, this.initialKind = EntryKind.spent});
  final Entry? editing;
  final Entry? preset;
  final EntryKind initialKind;

  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  late EntryKind _kind;
  late String _typed;
  late final TextEditingController _name;
  final _nameFocus = FocusNode();
  late String _category;
  bool _categoryPicked = false;
  late String _method;
  DateTime? _at; // null = "now" at save time
  bool _important = false;
  DateTime? _remindAt;
  String _note = '';
  bool _saving = false;
  String? _link; // plan item this entry pays (spent) or saves towards (moved)
  SplitConfig? _split; // shared with people (new Spent entries only)
  bool _reimburse = false; // paid for the company, coming back

  /// Extra chips show when asked for, or when one of them is already set (editing, presets).
  /// How many of the "More" options are switched on (shown on the More chip).
  int get _extrasOn =>
      [_reimburse, _important, _remindAt != null, _note.isNotEmpty, _link != null].where((on) => on).length;
  int _shake = 0;

  bool get _editing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing ?? widget.preset;
    _kind = e?.kind ?? widget.initialKind;
    _typed = e == null || e.paise == 0 ? '' : paiseToTyped(e.paise);
    _name = TextEditingController(text: e?.title ?? '');
    _category = e?.category ?? defaultCategory(_kind);
    _categoryPicked = e != null;
    _method = e?.method ?? 'UPI';
    _at = e?.at;
    _important = e?.important ?? false;
    _remindAt = e?.remindAt;
    _note = e?.note ?? '';
    _link = e?.link;
    _nameFocus.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_editing && _method == 'UPI') _method = AppScope.read(context).usualMethod;
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  int get _paise => parsePaise(_typed);

  void _key(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      if (k == '⌫') {
        if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
        return;
      }
      if (k == '.') {
        if (_typed.contains('.')) return;
        _typed = _typed.isEmpty ? '0.' : '$_typed.';
        return;
      }
      final parts = _typed.split('.');
      if (parts.length == 2 && parts[1].length >= 2) return;
      if (parts.length == 1 && parts[0].length >= 9) return;
      if (_typed == '0') {
        _typed = k;
      } else {
        _typed += k;
      }
    });
  }

  void _setKind(EntryKind k) {
    if (k == _kind) return;
    setState(() {
      _kind = k;
      if (!categoryNamed(_category).kinds.contains(k)) {
        _category = defaultCategory(k);
        _categoryPicked = false;
      }
    });
  }

  void _onNameChanged(String v) {
    if (_categoryPicked) return;
    final s = AppScope.read(context).suggestCategory(v, _kind);
    if (s != null && s != _category) setState(() => _category = s);
  }

  Future<void> _save() async {
    if (_paise <= 0) {
      HapticFeedback.heavyImpact();
      setState(() => _shake++);
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final state = AppScope.read(context);
    final title = _name.text.trim().isEmpty ? _category : _name.text.trim();
    final base = widget.editing;
    final split = _split;
    if (base == null && _kind == EntryKind.spent && _reimburse) {
      // Paid on the company's behalf: not your spending; "Office owes you" until it's paid back.
      await state.addReimbursable(
        title: title,
        paise: _paise,
        category: _category,
        at: _at ?? state.now(),
        note: _note,
      );
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      toast(context, '${rupees(_paise)} to get reimbursed · see People');
      Navigator.pop(context);
      return;
    }
    if (base == null && _kind == EntryKind.spent && split != null) {
      // Shared: record the deal; your share lands in the ledger as a Spent entry automatically.
      final deal = state.buildSplit(
        title: title,
        total: _paise,
        config: split,
        at: _at ?? state.now(),
        category: _category,
        note: _note,
      );
      if (deal == null) {
        setState(() => _saving = false);
        HapticFeedback.heavyImpact();
        return;
      }
      final saved = await state.addDeal(deal);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      final mine = state.entryForDeal(saved.gid);
      if (mine == null) {
        final who = saved.shares.keys.where((k) => k != me).map(state.nameOf).join(', ');
        toast(context, 'Paid ${rupees(saved.total)} for $who · added to People');
      }
      Navigator.pop(context, mine);
      return;
    }
    final Entry saved;
    if (base == null) {
      saved = await state.add(
        Entry(
          gid: newGid(),
          kind: _kind,
          paise: _paise,
          title: title,
          category: _category,
          method: _method,
          at: _at ?? state.now(),
          note: _note,
          important: _important,
          remindAt: _remindAt,
          createdAt: state.now(),
          link: _linkFor(state, _kind),
        ),
      );
    } else {
      final next = base.copyWith(
        kind: _kind,
        paise: _paise,
        title: title,
        category: _category,
        method: _method,
        at: _at ?? base.at,
        note: _note,
        important: _important,
        remindAt: _remindAt,
        clearRemind: _remindAt == null,
        link: _linkFor(state, _kind),
        clearLink: _linkFor(state, _kind) == null,
      );
      if (Entry.diff(base, next, rupees).isEmpty) {
        if (mounted) Navigator.pop(context);
        return;
      }
      saved = await state.revise(next);
    }
    HapticFeedback.mediumImpact();
    if (mounted) Navigator.pop(context, saved);
  }

  /// The link only makes sense for matching kinds: payments for Spent, goals for Moved.
  String? _linkFor(AppState state, EntryKind k) {
    final item = _link == null ? null : state.planById(_link!);
    if (item == null) return null;
    if (k == EntryKind.spent && !item.isGoal) return item.id;
    if (k == EntryKind.moved && item.isGoal) return item.id;
    return null;
  }

  Future<void> _pickLink() async {
    final state = AppScope.read(context);
    final p = context.pal;
    final items = _kind == EntryKind.moved ? state.activeGoals : state.activePayments;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.surface,
      builder: (_) => _SheetFrame(
        title: _kind == EntryKind.moved ? 'Towards a goal' : 'Pays an upcoming payment',
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final i in items)
              Pressable(
                onTap: () => Navigator.pop(context, i.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  child: Row(
                    children: [
                      IconBubble(icon: planIcon(i.icon), color: Color(i.color), size: 38),
                      const SizedBox(width: 12),
                      Expanded(child: Text(i.name, style: ts(15, 650, p.text))),
                      if (i.id == _link) Icon(Icons.check_circle_rounded, color: p.mint),
                    ],
                  ),
                ),
              ),
            Pressable(
              onTap: () => Navigator.pop(context, ''),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                child: Row(
                  children: [
                    Icon(Icons.link_off_rounded, color: p.textDim),
                    const SizedBox(width: 12),
                    Text('Not linked', style: ts(15, 650, p.textDim)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() {
      _link = picked.isEmpty ? null : picked;
      final item = _link == null ? null : state.planById(_link!);
      if (item != null) {
        if (_name.text.trim().isEmpty) _name.text = item.name;
        if (_paise == 0 && !item.isGoal) _typed = paiseToTyped(item.paise);
        if (!item.isGoal && !_categoryPicked) _category = item.category;
        if (item.isGoal) _category = 'Goal';
      }
    });
  }

  String _splitLabel(AppState state) {
    final c = _split;
    if (c == null) return 'Just me';
    final others = c.people.where((x) => x != me).toList();
    if (c.payer != me) return 'Paid by ${state.nameOf(c.payer)}';
    if (!c.people.contains(me) && others.length == 1) return 'For ${state.nameOf(others.first)}';
    if (c.groupId != null) return state.groupById(c.groupId!)?.name ?? 'Split';
    return 'Split · ${c.people.length}';
  }

  // ---------- pickers ----------

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.pal.surface,
      builder: (_) => _CategoryGrid(kind: _kind, selected: _category),
    );
    if (picked != null) {
      setState(() {
        _category = picked;
        _categoryPicked = true;
      });
    }
  }

  Future<void> _pickWhen() async {
    final state = AppScope.read(context);
    final base = _at ?? state.now();
    final d = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(2000),
      lastDate: DateTime(state.now().year + 5),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (!mounted) return;
    final tt = t ?? TimeOfDay.fromDateTime(base);
    setState(() => _at = DateTime(d.year, d.month, d.day, tt.hour, tt.minute));
  }

  Future<void> _pickMethod() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.pal.surface,
      builder: (_) => _MethodPicker(selected: _method),
    );
    if (picked != null) setState(() => _method = picked);
  }

  Future<void> _pickRemind() async {
    final state = AppScope.read(context);
    if (_remindAt != null) {
      final keep = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: context.pal.surface,
        builder: (c) => _ActionList(
          title: 'Reminder · ${_fmtWhen(_remindAt!, state.now())}',
          actions: const [
            ('Change time', Icons.edit_calendar_rounded, true),
            ('Remove reminder', Icons.notifications_off_rounded, false),
          ],
        ),
      );
      if (keep == null) return;
      if (keep == false) {
        setState(() => _remindAt = null);
        return;
      }
    }
    if (!mounted) return;
    final now = state.now();
    final def = _remindAt ?? DateTime(now.year, now.month, now.day + 1, 10);
    final d = await showDatePicker(
      context: context,
      helpText: 'Remind me on',
      initialDate: def,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, helpText: 'At', initialTime: TimeOfDay.fromDateTime(def));
    if (t == null) return;
    setState(() => _remindAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _editNote() async {
    final c = TextEditingController(text: _note);
    final p = context.pal;
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Note'),
        content: TextField(
          controller: c,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          style: ts(15, 500, p.text),
          decoration: const InputDecoration(hintText: 'Anything to remember about this'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Done')),
        ],
      ),
    );
    if (v != null) setState(() => _note = v);
  }

  /// Star, reminder, note, link and reimbursable, in a window that closes with Done.
  Future<void> _openMore() async {
    final state = AppScope.read(context);
    final p = context.pal;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (_) => StatefulBuilder(
        builder: (sheet, refresh) {
          Future<void> run(Future<void> Function() action) async {
            await action();
            if (sheet.mounted) refresh(() {});
          }

          void flip(VoidCallback change) {
            setState(change);
            refresh(() {});
          }

          final links = _kind == EntryKind.moved ? state.activeGoals : state.activePayments;
          final linked = _linkFor(state, _kind) == null ? null : state.planById(_link!);
          final options = <_MoreOption>[
            _MoreOption(
              label: _important ? 'Starred' : 'Star',
              icon: _important ? Icons.star_rounded : Icons.star_outline_rounded,
              color: p.amber,
              on: _important,
              onTap: () => flip(() => _important = !_important),
            ),
            _MoreOption(
              label: _remindAt == null ? 'Remind' : _fmtWhen(_remindAt!, state.now()),
              icon: _remindAt == null ? Icons.notifications_none_rounded : Icons.notifications_active_rounded,
              color: p.violet,
              on: _remindAt != null,
              onTap: () => run(_pickRemind),
            ),
            _MoreOption(
              label: _note.isEmpty ? 'Note' : _note,
              icon: Icons.sticky_note_2_outlined,
              color: p.sky,
              on: _note.isNotEmpty,
              onTap: () => run(_editNote),
            ),
            if (_kind != EntryKind.received && links.isNotEmpty)
              _MoreOption(
                label: linked?.name ?? (_kind == EntryKind.moved ? 'Goal' : 'Upcoming'),
                icon: linked == null ? Icons.link_rounded : planIcon(linked.icon),
                color: linked == null ? p.mint : Color(linked.color),
                on: linked != null,
                onTap: () => run(_pickLink),
              ),
            if (!_editing && _kind == EntryKind.spent)
              _MoreOption(
                label: 'Reimbursable',
                icon: Icons.work_outline_rounded,
                color: p.violet,
                on: _reimburse,
                onTap: () => flip(() {
                  _reimburse = !_reimburse;
                  if (_reimburse) _split = null;
                }),
              ),
          ];
          return _SheetFrame(
            title: 'More',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: options.length,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 120,
                    mainAxisExtent: 96,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemBuilder: (_, i) => FadeSlideIn(
                    index: i,
                    dy: 8,
                    child: _MoreTile(option: options[i]),
                  ),
                ),
                const SizedBox(height: 14),
                PrimaryButton(label: 'Done', icon: Icons.check_rounded, onTap: () => Navigator.pop(sheet)),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final state = AppScope.of(context);
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom > 0;
    final accent = kindColor(context, _kind);
    final keyH = (mq.size.height * .062).clamp(40.0, 60.0);
    final cat = categoryNamed(_category);
    final method = methodNamed(_method);

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SafeArea(
        top: false,
        // Fixed height: switching Spent / Received / Moved never resizes the sheet or moves a button.
        child: SizedBox(
          height: fixedSheetHeight(mq),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text(_editing ? 'Edit entry' : 'New entry', style: ts(18, 750, p.text)),
                          const Spacer(),
                          if (_editing) Text('rev ${widget.editing!.rev + 1}', style: ts(12, 600, p.textFaint)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // The number pad hides while the text keyboard is up; tapping the amount brings it back.
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                        child: Column(
                          children: [
                            _AmountDisplay(typed: _typed, color: accent, shake: _shake),
                            if (keyboard)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text('Tap the amount to type it', style: ts(12, 600, p.textFaint)),
                              ),
                          ],
                        ),
                      ),
                      TextField(
                        controller: _name,
                        focusNode: _nameFocus,
                        onChanged: _onNameChanged,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        maxLength: 60,
                        style: ts(16, 600, p.text),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: switch (_kind) {
                            EntryKind.spent => 'What was it for?',
                            EntryKind.received => 'Where did it come from?',
                            EntryKind.moved => 'Saved where?',
                          },
                          prefixIcon: Icon(Icons.edit_rounded, size: 18, color: p.textFaint),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _BumpOnChange(
                            value: _category,
                            child: PillChip(
                              label: cat.name,
                              icon: cat.icon,
                              color: cat.color,
                              selected: true,
                              dropdown: true,
                              onTap: _pickCategory,
                            ),
                          ),
                          PillChip(
                            label: _at == null ? 'Now' : _fmtWhen(_at!, state.now()),
                            icon: Icons.schedule_rounded,
                            selected: _at != null,
                            onTap: _pickWhen,
                          ),
                          PillChip(label: method.name, icon: method.icon, onTap: _pickMethod),
                          if (!_editing && _kind == EntryKind.spent && !_reimburse)
                            PillChip(
                              label: _splitLabel(state),
                              icon: _split == null ? Icons.person_rounded : Icons.call_split_rounded,
                              color: p.sky,
                              selected: _split != null,
                              onTap: () async {
                                final c = await showSplitSheet(
                                  context,
                                  total: _paise <= 0 ? 100 : _paise,
                                  initial: _split,
                                );
                                if (c == null) return;
                                setState(() => _split = c.people.isEmpty ? null : c);
                              },
                            ),
                          // Less-used options live in their own window, like the category picker.
                          PillChip(
                            label: _extrasOn == 0 ? 'More' : 'More · $_extrasOn on',
                            icon: Icons.more_horiz_rounded,
                            selected: _extrasOn > 0,
                            dropdown: true,
                            onTap: _openMore,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
              // Pinned bottom block: number pad, type switch, Save. These never move.
              if (!keyboard)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                  child: NumPad(onKey: _key, keyHeight: keyH),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 0),
                child: KindSwitch(value: _kind, onChanged: _setKind),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                child: PrimaryButton(
                  label: _saving
                      ? 'Saving…'
                      : (_editing ? 'Save changes' : 'Save ${_paise > 0 ? rupees(_paise) : ''}'.trim()),
                  icon: Icons.check_rounded,
                  onTap: _paise > 0 ? _save : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _fmtWhen(DateTime t, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = day.difference(today).inDays;
  final time = DateFormat('h:mm a').format(t);
  if (diff == 0) return 'Today $time';
  if (diff == -1) return 'Yesterday $time';
  if (diff == 1) return 'Tomorrow $time';
  return '${DateFormat(t.year == now.year ? 'd MMM' : 'd MMM y').format(t)}, $time';
}

/// Spent / Received / Moved: sliding, colour-changing thumb, clipped so it never leaves the box.
class KindSwitch extends StatelessWidget {
  const KindSwitch({super.key, required this.value, required this.onChanged});
  final EntryKind value;
  final ValueChanged<EntryKind> onChanged;

  @override
  Widget build(BuildContext context) {
    const kinds = EntryKind.values;
    return SegmentSwitch(
      labels: [for (final k in kinds) k.label],
      colors: [for (final k in kinds) kindColor(context, k)],
      index: kinds.indexOf(value),
      onChanged: (i) => onChanged(kinds[i]),
    );
  }
}

/// Big amount readout. The newest digit pops in; an empty Save shakes it.
class _AmountDisplay extends StatelessWidget {
  const _AmountDisplay({required this.typed, required this.color, required this.shake});
  final String typed;
  final Color color;
  final int shake;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final parts = typed.split('.');
    var shown = groupDigits(parts[0]);
    if (parts.length > 1) shown = '$shown.${parts[1]}';
    final empty = typed.isEmpty;
    final head = empty ? shown : shown.substring(0, shown.length - 1);
    final last = empty ? '' : shown.substring(shown.length - 1);
    final style = ts(46, 800, empty ? p.textFaint : p.text, tabular: true, spacing: -1);

    return TweenAnimationBuilder<double>(
      key: ValueKey(shake),
      tween: Tween(begin: shake == 0 ? 1 : 0, end: 1),
      duration: context.motion(420),
      builder: (_, t, child) {
        final dx = shake == 0 ? 0.0 : (1 - t) * 14 * (((t * 10).floor().isEven) ? 1 : -1);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height < 700 ? 60 : 76,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text('₹', style: ts(30, 700, color)),
              const SizedBox(width: 6),
              Text(head, style: style),
              if (last.isNotEmpty)
                TweenAnimationBuilder<double>(
                  key: ValueKey('${typed.length}$last'),
                  tween: Tween(begin: 0, end: 1),
                  duration: context.motion(180),
                  curve: Curves.easeOutBack,
                  builder: (_, v, child) => Opacity(
                    opacity: v.clamp(0, 1),
                    child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: child),
                  ),
                  child: Text(last, style: style),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Number pad: 1-9, ., 0, backspace (hold to clear).
class NumPad extends StatelessWidget {
  const NumPad({super.key, required this.onKey, this.keyHeight = 56});
  final ValueChanged<String> onKey;
  final double keyHeight;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['.', '0', '⌫'],
    ];
    return Column(
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                for (var i = 0; i < r.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Pressable(
                      haptic: false,
                      scale: .92,
                      onTap: () => onKey(r[i]),
                      onLongPress: r[i] == '⌫'
                          ? () {
                              for (var n = 0; n < 12; n++) {
                                onKey('⌫');
                              }
                            }
                          : null,
                      child: Container(
                        height: keyHeight,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(18)),
                        child: r[i] == '⌫'
                            ? Icon(Icons.backspace_outlined, color: p.textDim, size: 22)
                            : Text(r[i], style: ts(24, 650, p.text)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Gives a child a small pop whenever [value] changes (e.g. auto-picked category).
class _BumpOnChange extends StatelessWidget {
  const _BumpOnChange({required this.value, required this.child});
  final Object value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(value),
      tween: Tween(begin: .88, end: 1),
      duration: context.motion(380),
      curve: Curves.elasticOut,
      builder: (_, s, c) => Transform.scale(scale: s, child: c),
      child: child,
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 14),
            Text(title, style: ts(17, 750, p.text)),
            const SizedBox(height: 14),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

class _MoreOption {
  const _MoreOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.on,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final bool on;
  final VoidCallback onTap;
}

/// One option in the More window: same look as a category tile, lit up when it is on.
class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.option});
  final _MoreOption option;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final o = option;
    return Pressable(
      onTap: o.onTap,
      child: AnimatedContainer(
        duration: context.motion(200),
        decoration: BoxDecoration(
          color: o.on ? o.color.withValues(alpha: .14) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: o.on ? o.color.withValues(alpha: .7) : Colors.transparent),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconBubble(icon: o.icon, color: o.color, size: 44),
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                o.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(12, 650, o.on ? p.text : p.textDim),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.kind, required this.selected});
  final EntryKind kind;
  final String selected;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final list = categoriesFor(kind);
    return _SheetFrame(
      title: 'Category',
      child: GridView.builder(
        shrinkWrap: true,
        itemCount: list.length,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 96,
          mainAxisExtent: 92,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemBuilder: (_, i) {
          final c = list[i];
          final on = c.name == selected;
          return FadeSlideIn(
            index: i,
            dy: 8,
            child: Pressable(
              onTap: () => Navigator.pop(context, c.name),
              child: AnimatedContainer(
                duration: context.motion(200),
                decoration: BoxDecoration(
                  color: on ? c.color.withValues(alpha: .14) : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: on ? c.color.withValues(alpha: .7) : Colors.transparent),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconBubble(icon: c.icon, color: c.color, size: 44),
                    const SizedBox(height: 7),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(12, 650, on ? p.text : p.textDim),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MethodPicker extends StatelessWidget {
  const _MethodPicker({required this.selected});
  final String selected;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    // 4 per row: your UPI apps on top, cash / card / bank below.
    return _SheetFrame(
      title: 'Paid via',
      child: GridView.builder(
        shrinkWrap: true,
        itemCount: methods.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisExtent: 84,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemBuilder: (_, i) {
          final m = methods[i];
          final on = m.name == selected;
          return FadeSlideIn(
            index: i,
            dy: 8,
            child: Pressable(
              onTap: () => Navigator.pop(context, m.name),
              child: Container(
                decoration: BoxDecoration(
                  color: on ? p.mint.withValues(alpha: .14) : p.surface2,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: on ? p.mint.withValues(alpha: .7) : Colors.transparent),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(m.icon, color: on ? p.mint : p.textDim),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(child: Text(m.name, style: ts(13, 700, p.text))),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ActionList<T> extends StatelessWidget {
  const _ActionList({required this.title, required this.actions});
  final String title;
  final List<(String, IconData, T)> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return _SheetFrame(
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final a in actions)
            Pressable(
              onTap: () => Navigator.pop(context, a.$3),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                child: Row(
                  children: [
                    Icon(a.$2, color: p.textDim),
                    const SizedBox(width: 14),
                    Text(a.$1, style: ts(15, 650, p.text)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
