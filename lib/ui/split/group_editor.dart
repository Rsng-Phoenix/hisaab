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
import 'people_picker.dart';

/// New group, or edit [group]: a name and who is in it (you always are). Returns the saved group.
Future<Group?> editGroup(BuildContext context, {Group? group}) =>
    showAppSheet<Group>(context, _GroupEditor(group: group));

class _GroupEditor extends StatefulWidget {
  const _GroupEditor({this.group});
  final Group? group;

  @override
  State<_GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends State<_GroupEditor> {
  late final _name = TextEditingController(text: widget.group?.name ?? '');
  late List<String> _members = [...?widget.group?.members.where((x) => x != me)];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final ids = await pickPeople(context, picked: _members, title: 'Who is in the group?');
    if (ids != null) setState(() => _members = ids);
  }

  Future<void> _save() async {
    final g = await AppScope.read(context).saveGroup(id: widget.group?.id, name: _name.text, members: _members);
    if (mounted) Navigator.pop(context, g);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final ready = _name.text.trim().isNotEmpty && _members.isNotEmpty;
    return SheetScaffold(
      title: widget.group == null ? 'New group' : 'Edit group',
      action: PrimaryButton(label: 'Save group', onTap: ready ? _save : null),
      children: [
        const FieldLabel('Name', top: 4),
        TextField(
          controller: _name,
          autofocus: widget.group == null,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          style: ts(15, 650, p.text),
          decoration: const InputDecoration(hintText: 'House, Goa trip...'),
        ),
        const FieldLabel('Members'),
        _Member(id: me, name: 'You'),
        for (final id in _members) _Member(id: id, name: s.nameOf(id)),
        Pressable(
          onTap: _pick,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(Icons.person_add_alt_1_rounded, color: p.accent),
                const SizedBox(width: 12),
                Text(_members.isEmpty ? 'Add people' : 'Change people', style: ts(14.5, 700, p.accent)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Member extends StatelessWidget {
  const _Member({required this.id, required this.name});
  final String id;
  final String name;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Avatar(id: id, name: name, size: 34),
        const SizedBox(width: 12),
        Text(name, style: ts(15, 650, context.pal.text)),
      ],
    ),
  );
}
