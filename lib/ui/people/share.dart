// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../data/upi.dart';
import '../../logic/people_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Plain-text statement for one person: net amount and the reasons, newest first.
String personStatement(AppState s, String personId) {
  final name = s.nameOf(personId);
  final bal = s.balanceOf(personId);
  final f = DateFormat('d MMM');
  final lines = <String>[];
  for (final d in s.dealsWith(personId).where((d) => !d.voided).take(25)) {
    final theyOwe = d.owes(personId, me);
    final iOwe = d.owes(me, personId);
    if (d.kind == DealKind.settle) {
      lines.add('${f.format(d.at)} · ${d.payer == me ? 'I paid you' : 'You paid me'} ${rupees(d.total)}');
    } else if (theyOwe > 0) {
      lines.add('${f.format(d.at)} · ${d.title} — your share ${rupees(theyOwe)}');
    } else if (iOwe > 0) {
      lines.add('${f.format(d.at)} · ${d.title} — my share ${rupees(iOwe)} (you paid)');
    }
  }
  final head = bal == 0
      ? 'Hi $name, we are all settled up.'
      : bal > 0
      ? 'Hi $name, you owe me ${rupees(bal)}.'
      : 'Hi $name, I owe you ${rupees(-bal)}.';
  return [head, if (lines.isNotEmpty) '', ...lines, '', '— sent from Hisaab'].join('\n');
}

/// Plain-text summary for a group chat: who pays whom.
String groupSummary(AppState s, Group g, {required bool simplified}) {
  final ds = s.dealsInGroup(g.id).where((d) => !d.voided).toList();
  final total = ds.where((d) => d.kind == DealKind.split).fold<int>(0, (a, d) => a + d.total);
  final transfers = simplified ? simplify(netPositions(ds)) : pairwise(ds);
  final lines = [
    '${g.name} — balances',
    'Total spent: ${rupees(total)}',
    '',
    if (transfers.isEmpty) 'Everyone is settled up.',
    for (final t in transfers) '${s.nameOf(t.from)} pays ${s.nameOf(t.to)} ${rupees(t.paise)}',
    '',
    '— sent from Hisaab',
  ];
  return lines.join('\n');
}

Future<void> shareText(String text, {String? subject}) =>
    SharePlus.instance.share(ShareParams(text: text, subject: subject));

/// Captures a widget behind [key] as a PNG and shares it (with the text as a caption).
Future<void> shareCapture(GlobalKey key, String text) async {
  final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return shareText(text);
  final image = await boundary.toImage(pixelRatio: 3);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  if (bytes == null) return shareText(text);
  await SharePlus.instance.share(
    ShareParams(
      text: text,
      files: [XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: 'hisaab.png')],
      fileNameOverrides: const ['hisaab.png'],
    ),
  );
}

/// Preview sheet for sharing what a person owes, as a card image or as text.
Future<void> showPersonShare(BuildContext context, String personId) =>
    showAppSheet(context, _PersonShareSheet(personId: personId));

class _PersonShareSheet extends StatefulWidget {
  const _PersonShareSheet({required this.personId});
  final String personId;

  @override
  State<_PersonShareSheet> createState() => _PersonShareSheetState();
}

class _PersonShareSheetState extends State<_PersonShareSheet> {
  final _card = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final id = widget.personId;
    final bal = s.balanceOf(id);
    final text = personStatement(s, id);
    final reasons = s
        .dealsWith(id)
        .where((d) => !d.voided && d.kind == DealKind.split && (d.owes(id, me) > 0 || d.owes(me, id) > 0))
        .take(6)
        .toList();
    final f = DateFormat('d MMM');

    return SheetScaffold(
      title: 'Share with ${s.nameOf(id)}',
      action: Row(
        children: [
          Expanded(
            child: Pressable(
              onTap: () => shareText(text),
              child: Container(
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(18)),
                child: Text('As text', style: ts(15, 750, p.text)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: PrimaryButton(
              label: 'Share card',
              icon: Icons.ios_share_rounded,
              onTap: () => shareCapture(_card, text),
            ),
          ),
        ],
      ),
      children: [
        RepaintBoundary(
          key: _card,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1A1F27), Color(0xFF0B0D11)],
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const HisaabLogo(size: 30),
                    const SizedBox(width: 10),
                    Text('Hisaab', style: ts(15, 800, const Color(0xFFEEF1F5))),
                    const Spacer(),
                    Text(f.format(s.now()), style: ts(12, 600, const Color(0xFF9099A8))),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  bal == 0
                      ? 'All settled'
                      : (bal > 0
                            ? '${s.nameOf(id)} owes ${s.profile.name.isEmpty ? 'me' : s.profile.name}'
                            : 'I owe ${s.nameOf(id)}'),
                  style: ts(14, 650, const Color(0xFF9099A8)),
                ),
                Text(
                  rupees(bal.abs()),
                  style: ts(38, 800, bal >= 0 ? const Color(0xFF3BE3A6) : const Color(0xFFFF6B6B), tabular: true),
                ),
                if (bal > 0 && s.upiIds.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                        child: QrImageView(
                          data: upiLink(
                            vpa: s.upiIds.first.vpa,
                            name: s.upiIds.first.name.isEmpty ? s.profile.name : s.upiIds.first.name,
                            paise: bal,
                            note: 'Hisaab',
                          ),
                          size: 92,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Scan to pay ${rupees(bal)} · ${s.upiIds.first.vpa}',
                          style: ts(12.5, 650, const Color(0xFFEEF1F5), height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ],
                if (reasons.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  for (final d in reasons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${f.format(d.at)} · ${d.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(13, 600, const Color(0xFFEEF1F5)),
                            ),
                          ),
                          Text(
                            d.owes(id, me) > 0 ? rupees(d.owes(id, me)) : '−${rupees(d.owes(me, id))}',
                            style: ts(13, 700, const Color(0xFFEEF1F5), tabular: true),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'The card shows the amount and the latest reasons. "As text" sends the full list.',
          style: ts(12.5, 500, p.textDim, height: 1.4),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
