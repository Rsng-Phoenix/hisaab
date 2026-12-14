// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/split.dart';
import '../../state/app_state.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';

/// Pick people (tick the ones you know, or type a new name). Returns their ids, or null if closed.
Future<List<String>?> pickPeople(BuildContext context, {List<String> picked = const [], String title = 'Who is in?'}) =>
    showAppSheet<List<String>>(context, _PeopleSheet(picked: picked, title: title));

class _PeopleSheet extends StatefulWidget {
  const _PeopleSheet({required this.picked, required this.title});
  final List<String> picked;
  final String title;

  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  late final _on = {...widget.picked}..remove(me);
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    final p = await AppScope.read(context).ensurePerson(n);
    _name.clear();
    setState(() => _on.add(p.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    return SheetScaffold(
      title: widget.title,
      action: PrimaryButton(label: _on.isEmpty ? 'Done' : 'Done · ${_on.length}', onTap: () => Navigator.pop(context, _on.toList())),
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _add(),
          style: ts(15, 650, p.text),
          decoration: InputDecoration(
            hintText: 'Add someone new',
            suffixIcon: IconButton(icon: Icon(Icons.person_add_alt_1_rounded, color: p.accent), onPressed: _add),
          ),
        ),
        const SizedBox(height: 8),
        for (final x in s.people)
          _Tick(
            person: x,
            on: _on.contains(x.id),
            onTap: () => setState(() => _on.contains(x.id) ? _on.remove(x.id) : _on.add(x.id)),
          ),
      ],
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick({required this.person, required this.on, required this.onTap});
  final Person person;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Avatar(id: person.id, name: person.name),
            const SizedBox(width: 12),
            Expanded(child: Text(person.name, style: ts(15, 650, p.text))),
            Icon(on ? Icons.check_circle_rounded : Icons.circle_outlined, color: on ? p.accent : p.textFaint),
          ],
        ),
      ),
    );
  }
}
