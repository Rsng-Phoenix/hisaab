// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/categories.dart';
import '../../data/money.dart';
import '../../data/upi.dart';
import '../../services/native.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../people/share.dart' show shareCapture;
import '../settings/upi_page.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/effects.dart';

/// "Scan to pay me": your payment apps first; tap one to see its QR codes, one per bank account.
/// The note starts empty, so nothing is sent that you didn't type.
Future<void> showUpiQr(BuildContext context, {int? paise, String? forWhom}) => Navigator.of(context).push(
  PageRouteBuilder(
    transitionDuration: context.motion(380),
    reverseTransitionDuration: context.motion(260),
    pageBuilder: (_, a, _) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(begin: .96, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: QrScreen(paise: paise, forWhom: forWhom),
      ),
    ),
  ),
);

class QrScreen extends StatefulWidget {
  const QrScreen({super.key, this.paise, this.forWhom});
  final int? paise;
  final String? forWhom;

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.paise == null || widget.paise! <= 0 ? '' : paiseToTyped(widget.paise!),
  );
  final _note = TextEditingController();
  String? _app; // the payment app whose QR codes are showing

  @override
  void initState() {
    super.initState();
    NativeBridge.brightness(1.0); // scans first time, even in a dim room
  }

  @override
  void dispose() {
    NativeBridge.brightness(null);
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final ids = s.upiIds;
    if (ids.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Scan to pay me')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              EmptyState(
                icon: IconBubble(icon: Icons.qr_code_2_rounded, color: p.accent, size: 64),
                title: 'Add your UPI ID first',
                body:
                    'Add the UPI IDs from PhonePe, GPay, POP or Amazon Pay once. Then anyone can scan and pay you here.',
              ),
              PrimaryButton(
                label: 'Add UPI ID',
                icon: Icons.add_rounded,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UpiPage())),
              ),
            ],
          ),
        ),
      );
    }
    // Apps in the order you added them; with only one app, its codes show straight away.
    final byApp = <String, List<UpiId>>{};
    for (final id in ids) {
      byApp.putIfAbsent(id.app, () => []).add(id);
    }
    final app = byApp.length == 1 ? byApp.keys.first : _app;
    final shown = app == null ? const <UpiId>[] : (byApp[app] ?? const <UpiId>[]);
    final amount = parsePaise(_amount.text);

    return Scaffold(
      appBar: AppBar(title: const Text('Scan to pay me')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.3,
            children: [
              for (final e in byApp.entries)
                _AppTile(
                  app: e.key,
                  ids: e.value,
                  selected: e.key == app,
                  onTap: () => setState(() => _app = e.key == _app ? null : e.key),
                ),
            ],
          ),
          const SizedBox(height: 14),
          const FieldLabel('Amount (optional)', top: 0),
          MoneyField(controller: _amount, onChanged: (_) => setState(() {}), hint: 'Leave empty for any amount'),
          const FieldLabel('Note (optional)'),
          TextField(
            controller: _note,
            onChanged: (_) => setState(() {}),
            maxLength: 50,
            style: ts(15, 600, p.text),
            decoration: InputDecoration(
              counterText: '',
              hintText: widget.forWhom == null ? 'e.g. Dinner split' : 'e.g. From ${widget.forWhom}',
            ),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: context.motion(260),
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SizeTransition(sizeFactor: a, axisAlignment: -1, child: c),
            ),
            child: shown.isEmpty
                ? Padding(
                    key: const ValueKey('pick'),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'Tap an app to show its QR codes.',
                      textAlign: TextAlign.center,
                      style: ts(13.5, 600, p.textDim),
                    ),
                  )
                : Column(
                    key: ValueKey(app),
                    children: [
                      for (final id in shown) ...[
                        _QrCard(id: id, amount: amount, note: _note.text.trim()),
                        const SizedBox(height: 16),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// One payment app, filled in with the banks its IDs pay into.
class _AppTile extends StatelessWidget {
  const _AppTile({required this.app, required this.ids, required this.selected, required this.onTap});
  final String app;
  final List<UpiId> ids;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final banks = ids.map((i) => i.bank.isEmpty ? i.vpa : i.bank).join(' · ');
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: context.motion(200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? p.accent.withValues(alpha: .14) : p.surface2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? p.accent.withValues(alpha: .7) : Colors.transparent, width: 1.2),
        ),
        child: Row(
          children: [
            IconBubble(icon: methodNamed(app).icon, color: selected ? p.accent : p.sky, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(app, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, 750, p.text)),
                  Text(banks, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11.5, 600, p.textDim)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A white, scannable card for one UPI ID, with copy and share under it.
class _QrCard extends StatefulWidget {
  const _QrCard({required this.id, required this.amount, required this.note});
  final UpiId id;
  final int amount;
  final String note;

  @override
  State<_QrCard> createState() => _QrCardState();
}

class _QrCardState extends State<_QrCard> {
  final _card = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final id = widget.id;
    final amount = widget.amount;
    final name = id.name.isEmpty ? (s.profile.name.isEmpty ? 'Pay me' : s.profile.name) : id.name;
    final link = upiLink(vpa: id.vpa, name: name, paise: amount > 0 ? amount : null, note: widget.note);
    return Column(
      children: [
        RepaintBoundary(
          key: _card,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
            child: Column(
              children: [
                Text(
                  id.bank.isEmpty ? id.app : '${id.app} · ${id.bank}',
                  style: ts(12.5, 750, const Color(0xFF0DA673)),
                ),
                const SizedBox(height: 2),
                Text(name, style: ts(18, 800, const Color(0xFF0B0D11))),
                Text(id.vpa, style: ts(13.5, 600, const Color(0xFF5B6473))),
                const SizedBox(height: 12),
                QrImageView(
                  key: ValueKey(link),
                  data: link,
                  size: 220,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF0B0D11)),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF0B0D11),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  amount > 0 ? rupees(amount) : 'Any amount',
                  style: ts(22, 800, amount > 0 ? const Color(0xFF0DA673) : const Color(0xFF5B6473), tabular: true),
                ),
                if (widget.note.isNotEmpty) Text(widget.note, style: ts(13, 600, const Color(0xFF5B6473))),
                const SizedBox(height: 4),
                Text(
                  id.bank.isEmpty ? 'Scan with any UPI app' : 'Scan with any UPI app · money lands in ${id.bank}',
                  style: ts(11.5, 600, const Color(0xFF9AA2AF)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: id.vpa));
                Haptics.selectionClick();
                toast(context, 'UPI ID copied');
              },
              icon: Icon(Icons.copy_rounded, size: 16, color: p.textDim),
              label: Text('Copy ID', style: ts(13, 650, p.textDim)),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () => shareCapture(
                _card,
                amount > 0 ? 'Pay ${rupees(amount)} to ${id.vpa}\n$link' : 'Pay me on UPI: ${id.vpa}\n$link',
              ),
              icon: Icon(Icons.ios_share_rounded, size: 16, color: p.sky),
              label: Text('Share', style: ts(13, 650, p.sky)),
            ),
          ],
        ),
      ],
    );
  }
}
