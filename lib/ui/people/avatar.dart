// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/people_models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';

/// Round avatar with the first letter, in the person's colour. "You" gets the mint mark.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.id, this.size = 44, this.ring = false});
  final String id;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final isMe = id == me;
    final person = isMe ? null : s.personById(id);
    final color = isMe ? p.accent : Color(person?.color ?? 0xFF9099A8);
    final letter = isMe
        ? (s.profile.name.trim().isEmpty ? 'Y' : String.fromCharCode(s.profile.name.trim().runes.first).toUpperCase())
        : (person?.initial ?? '?');
    final photo = person?.photo;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: .18),
        border: ring ? Border.all(color: p.surface, width: 2.5) : Border.all(color: color.withValues(alpha: .45)),
      ),
      child: photo != null
          ? Image.memory(
              photo,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true, // photos are stored at ~320 px, so decoding is already cheap
            )
          : person != null && person.isCompany
          ? Icon(Icons.work_rounded, size: size * .5, color: color)
          : Text(letter, style: ts(size * .42, 800, color)),
    );
  }
}

/// Overlapping avatars (group members).
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.ids, this.size = 28, this.max = 4});
  final List<String> ids;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shown = ids.take(max).toList();
    final extra = ids.length - shown.length;
    final step = size * .66;
    final width = step * (shown.length - 1) + size + (extra > 0 ? step : 0);
    return SizedBox(
      width: width,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: step * i,
              child: PersonAvatar(id: shown[i], size: size, ring: true),
            ),
          if (extra > 0)
            Positioned(
              left: step * shown.length,
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.surface2,
                  border: Border.all(color: p.surface, width: 2.5),
                ),
                child: Text('+$extra', style: ts(size * .36, 800, p.textDim)),
              ),
            ),
        ],
      ),
    );
  }
}
