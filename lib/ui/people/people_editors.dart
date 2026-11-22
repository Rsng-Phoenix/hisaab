// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/people_models.dart';
import '../../data/plan_icons.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import '../widgets/effects.dart';

/// Person photos are kept small: enough to recognise a face in a round avatar, ~20 KB each.
const _photoPx = 320.0;
const _photoQuality = 80;

const _personColors = [0xFF5AB4FF, 0xFFA594FF, 0xFFFF6FB5, 0xFFFF9F43, 0xFF7BD389, 0xFF4DD4E8, 0xFFFFC857, 0xFFFF6B6B];

Future<Person?> showPersonEditor(BuildContext context, {Person? person, String initialName = ''}) =>
    showAppSheet<Person>(context, _PersonEditor(person: person, initialName: initialName));

class _PersonEditor extends StatefulWidget {
  const _PersonEditor({this.person, this.initialName = ''});
  final Person? person;
  final String initialName;

  @override
  State<_PersonEditor> createState() => _PersonEditorState();
}

class _PersonEditorState extends State<_PersonEditor> {
  late final TextEditingController _name = TextEditingController(text: widget.person?.name ?? widget.initialName);
  late final TextEditingController _phone = TextEditingController(text: widget.person?.phone ?? '');
  late final TextEditingController _upi = TextEditingController(text: widget.person?.upi ?? '');
  late int _color = widget.person?.color ?? _personColors[DateTime.now().millisecondsSinceEpoch % _personColors.length];
  late Uint8List? _photo = widget.person?.photo;

  Future<void> _pickPhoto(ImageSource from) async {
    try {
      final x = await ImagePicker().pickImage(
        source: from,
        maxWidth: _photoPx,
        maxHeight: _photoPx,
        imageQuality: _photoQuality,
        requestFullMetadata: false,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (mounted) setState(() => _photo = bytes);
    } catch (_) {
      if (mounted) toast(context, 'Could not open photos');
    }
  }

  Future<void> _photoMenu() async {
    final p = context.pal;
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.surface,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: p.text),
              title: Text('Choose from photos', style: ts(15, 650, p.text)),
              onTap: () => Navigator.pop(c, 'gallery'),
            ),
            ListTile(
              leading: Icon(Icons.photo_camera_outlined, color: p.text),
              title: Text('Take a photo', style: ts(15, 650, p.text)),
              onTap: () => Navigator.pop(c, 'camera'),
            ),
            if (_photo != null)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: p.coral),
                title: Text('Remove photo', style: ts(15, 650, p.coral)),
                onTap: () => Navigator.pop(c, 'remove'),
              ),
          ],
        ),
      ),
    );
    switch (pick) {
      case 'gallery':
        await _pickPhoto(ImageSource.gallery);
      case 'camera':
        await _pickPhoto(ImageSource.camera);
      case 'remove':
        setState(() => _photo = null);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _upi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final valid = _name.text.trim().isNotEmpty;
    final letter = _name.text.trim().isEmpty ? '?' : String.fromCharCode(_name.text.trim().runes.first).toUpperCase();
    return SheetScaffold(
      title: widget.person == null ? 'New person' : 'Edit ${widget.person!.name}',
      action: PrimaryButton(
        label: 'Save',
        icon: Icons.check_rounded,
        onTap: !valid
            ? null
            : () async {
                Haptics.mediumImpact();
                final base = widget.person;
                final x = Person(
                  id: base?.id ?? newGid(),
                  name: _name.text.trim(),
                  phone: _phone.text.trim(),
                  upi: _upi.text.trim(),
                  color: _color,
                  archived: base?.archived ?? false,
                  createdAt: base?.createdAt ?? DateTime.now(),
                  kind: base?.kind ?? 'person', // keep companies as companies
                  photo: _photo,
                );
                await AppScope.read(context).savePerson(x);
                if (context.mounted) Navigator.pop(context, x);
              },
      ),
      children: [
        Row(
          children: [
            // Tap the circle to add a photo.
            Pressable(
              onTap: _photoMenu,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: context.motion(220),
                    width: 60,
                    height: 60,
                    alignment: Alignment.center,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Color(_color).withValues(alpha: .18)),
                    child: _photo != null
                        ? Image.memory(_photo!, width: 60, height: 60, fit: BoxFit.cover, gaplessPlayback: true)
                        : Text(letter, style: ts(26, 800, Color(_color))),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.accent,
                        border: Border.all(color: p.surface, width: 2),
                      ),
                      child: Icon(Icons.photo_camera_rounded, size: 13, color: p.onAccent),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TextField(
                controller: _name,
                autofocus: widget.person == null && widget.initialName.isEmpty,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.words,
                style: ts(17, 700, p.text),
                decoration: const InputDecoration(hintText: 'Name'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in _personColors)
              Pressable(
                onTap: () => setState(() => _color = c),
                child: AnimatedContainer(
                  duration: context.motion(200),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: c == _color ? p.text : Colors.transparent, width: 2.5),
                  ),
                ),
              ),
          ],
        ),
        const FieldLabel('Phone (optional)'),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          style: ts(15, 600, p.text),
          decoration: const InputDecoration(hintText: '98xxxxxxxx'),
        ),
        const FieldLabel('Their UPI ID (optional)'),
        TextField(
          controller: _upi,
          keyboardType: TextInputType.emailAddress,
          style: ts(15, 600, p.text),
          decoration: const InputDecoration(hintText: 'name@okaxis'),
        ),
        const SizedBox(height: 8),
        Text('Used to pay them back straight from Hisaab later.', style: ts(12, 500, p.textFaint)),
        const SizedBox(height: 8),
      ],
    );
  }
}

Future<Group?> showGroupEditor(BuildContext context, {Group? group}) =>
    showAppSheet<Group>(context, _GroupEditor(group: group));

class _GroupEditor extends StatefulWidget {
  const _GroupEditor({this.group});
  final Group? group;

  @override
  State<_GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends State<_GroupEditor> {
  late final TextEditingController _name = TextEditingController(text: widget.group?.name ?? '');
  late String _icon = widget.group?.icon ?? 'home';
  late int _color = widget.group?.color ?? planColors[2];
  late final Set<String> _members = {...?widget.group?.members};

  static const _icons = ['home', 'travel', 'beach', 'food', 'party', 'family', 'laptop', 'game', 'gym', 'car'];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final valid = _name.text.trim().isNotEmpty && _members.isNotEmpty;
    return SheetScaffold(
      title: widget.group == null ? 'New group' : 'Edit group',
      action: PrimaryButton(
        label: 'Save group',
        icon: Icons.check_rounded,
        onTap: !valid
            ? null
            : () async {
                final base = widget.group;
                final g = Group(
                  id: base?.id ?? newGid(),
                  name: _name.text.trim(),
                  icon: _icon,
                  color: _color,
                  members: _members.toList(),
                  archived: base?.archived ?? false,
                  createdAt: base?.createdAt ?? DateTime.now(),
                );
                await s.saveGroup(g);
                if (context.mounted) Navigator.pop(context, g);
              },
      ),
      children: [
        TextField(
          controller: _name,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.words,
          style: ts(17, 700, p.text),
          decoration: const InputDecoration(hintText: 'e.g. Flat 3B, Goa trip'),
        ),
        const FieldLabel('Icon & colour'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final k in _icons)
              Pressable(
                onTap: () => setState(() => _icon = k),
                child: AnimatedContainer(
                  duration: context.motion(180),
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: k == _icon ? Color(_color).withValues(alpha: .18) : p.surface2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: k == _icon ? Color(_color) : Colors.transparent, width: 1.4),
                  ),
                  child: Icon(planIcon(k), size: 20, color: k == _icon ? Color(_color) : p.textDim),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in planColors.take(8))
              Pressable(
                onTap: () => setState(() => _color = c),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: c == _color ? p.text : Colors.transparent, width: 2.5),
                  ),
                ),
              ),
          ],
        ),
        const FieldLabel('Members (you are always in)'),
        PeoplePicker(
          selected: _members,
          onToggle: (id) => setState(() => _members.contains(id) ? _members.remove(id) : _members.add(id)),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Chips for every person + a "New person" chip. Used by groups and splits.
class PeoplePicker extends StatelessWidget {
  const PeoplePicker({super.key, required this.selected, required this.onToggle, this.includeMe = false});
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final bool includeMe;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final ids = [if (includeMe) me, ...s.activePeople.map((x) => x.id)];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final id in ids)
          Pressable(
            onTap: () => onToggle(id),
            child: AnimatedContainer(
              duration: context.motion(200),
              padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
              decoration: BoxDecoration(
                color: selected.contains(id) ? p.accent.withValues(alpha: .14) : p.surface2,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: selected.contains(id) ? p.accent : Colors.transparent, width: 1.3),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PersonAvatar(id: id, size: 28),
                  const SizedBox(width: 7),
                  Text(s.nameOf(id), style: ts(13.5, 700, p.text)),
                  if (selected.contains(id)) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.check_rounded, size: 16, color: p.accent),
                  ],
                ],
              ),
            ),
          ),
        Pressable(
          onTap: () async {
            final x = await showPersonEditor(context);
            if (x != null) onToggle(x.id);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: p.accent.withValues(alpha: .5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.person_add_alt_1_rounded, size: 17, color: p.accent),
                const SizedBox(width: 6),
                Text('New person', style: ts(13.5, 700, p.accent)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
