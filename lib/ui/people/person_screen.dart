// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../data/upi.dart';
import '../qr/qr_screen.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import 'deal_detail.dart';
import 'deal_sheet.dart';
import 'people_editors.dart';
import 'share.dart';

/// One person: net balance, quick actions, and every deal between you.
class PersonScreen extends StatelessWidget {
  const PersonScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final person = s.personById(id);
    if (person == null) return const Scaffold();
    final b = s.balanceOf(id);
    final deals = s.dealsWith(id);
    final color = b > 0 ? p.mint : (b < 0 ? p.coral : p.textDim);

    Widget action(IconData icon, String label, VoidCallback onTap, {Color? c}) => Expanded(
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 70,
          decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(18)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: c ?? p.text, size: 22),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(child: Text(label, style: ts(12, 700, p.text))),
              ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => showPersonEditor(context, person: person),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: Icon(Icons.person_remove_rounded, color: p.coral),
            onPressed: () async {
              final ok = await confirm(
                context,
                'Remove ${person.name}?',
                b != 0
                    ? 'You still have ${rupees(b.abs())} open with them. Removing hides them; the history stays in the ledger.'
                    : 'Hides them from the list. Their history stays in the ledger.',
                yes: 'Remove',
                danger: true,
              );
              if (!ok || !context.mounted) return;
              await s.savePerson(person.copyWith(archived: true));
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          Center(
            child: Hero(
              tag: 'person-$id',
              child: PersonAvatar(id: id, size: 84),
            ),
          ),
          const SizedBox(height: 10),
          Center(child: Text(person.name, style: ts(22, 800, p.text))),
          if (person.phone.isNotEmpty || person.upi.isNotEmpty)
            Center(
              child: Text(
                [person.phone, person.upi].where((x) => x.isNotEmpty).join(' · '),
                style: ts(13, 500, p.textDim),
              ),
            ),
          const SizedBox(height: 16),
          FadeSlideIn(
            child: Panel(
              color: color.withValues(alpha: .08),
              child: Column(
                children: [
                  Text(
                    b == 0 ? 'All settled up' : (b > 0 ? '${person.name} owes you' : 'You owe ${person.name}'),
                    style: ts(14, 650, p.textDim),
                  ),
                  const SizedBox(height: 4),
                  CountUpMoney(b.abs(), style: ts(34, 800, color, tabular: true)),
                  if (b != 0) ...[
                    const SizedBox(height: 4),
                    Text('after netting everything both ways', style: ts(12, 500, p.textFaint)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          FadeSlideIn(
            index: 1,
            child: Row(
              children: [
                action(
                  Icons.handshake_rounded,
                  'Settle',
                  () => showDealSheet(context, mode: DealMode.settle, personId: id),
                  c: p.mint,
                ),
                const SizedBox(width: 8),
                action(
                  Icons.call_split_rounded,
                  'Split',
                  () => showDealSheet(context, mode: DealMode.expense, personId: id),
                ),
                const SizedBox(width: 8),
                action(
                  Icons.north_east_rounded,
                  'Lent',
                  () => showDealSheet(context, mode: DealMode.lend, personId: id),
                ),
                const SizedBox(width: 8),
                action(
                  Icons.south_west_rounded,
                  'Borrowed',
                  () => showDealSheet(context, mode: DealMode.borrow, personId: id),
                ),
                const SizedBox(width: 8),
                action(Icons.ios_share_rounded, 'Share', () => showPersonShare(context, id), c: p.sky),
              ],
            ),
          ),
          if (b > 0 || (b < 0 && person.upi.isNotEmpty)) ...[
            const SizedBox(height: 10),
            FadeSlideIn(
              index: 2,
              child: PrimaryButton(
                label: b > 0 ? 'Ask ${rupees(b)} · show my QR' : 'Pay ${rupees(-b)} on UPI',
                icon: b > 0 ? Icons.qr_code_2_rounded : Icons.send_to_mobile_rounded,
                color: b > 0 ? p.mint : p.coral,
                onTap: () async {
                  if (b > 0) {
                    await showUpiQr(context, paise: b, note: 'Hisaab', forWhom: person.name);
                    return;
                  }
                  // Opens your UPI apps with their ID and the exact amount filled in.
                  final link = upiLink(vpa: person.upi, name: person.name, paise: -b, note: 'Hisaab');
                  final opened = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
                  if (!context.mounted) return;
                  if (!opened) {
                    toast(context, 'No UPI app found');
                    return;
                  }
                  // Back from the UPI app: record it.
                  await showDealSheet(context, mode: DealMode.settle, personId: id, from: me, to: id, amount: -b);
                },
              ),
            ),
          ],
          const SizedBox(height: 20),
          SectionTitle('Between you · ${deals.length}'),
          if (deals.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Text(
                'Nothing yet. Split a bill or log money you lent or borrowed.',
                style: ts(13, 500, p.textDim),
              ),
            ),
          for (var i = 0; i < deals.length; i++)
            FadeSlideIn(
              key: ValueKey(deals[i].gid),
              index: i + 2,
              child: DealTile(deal: deals[i], viewer: id),
            ),
        ],
      ),
    );
  }
}
