// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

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

/// "Scan to pay me": pick one of your UPI IDs (shown with its app), optional amount and note.
Future<void> showUpiQr(BuildContext context, {int? paise, String note = '', String? forWhom}) =>
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: context.motion(380),
        reverseTransitionDuration: context.motion(260),
        pageBuilder: (_, a, _) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
            scale: Tween(begin: .96, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: QrScreen(paise: paise, note: note, forWhom: forWhom),
          ),
        ),
      ),
    );

class QrScreen extends StatefulWidget {
  const QrScreen({super.key, this.paise, this.note = '', this.forWhom});
  final int? paise;
  final String note;
  final String? forWhom;

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.paise == null || widget.paise! <= 0 ? '' : paiseToTyped(widget.paise!),
  );
  late final TextEditingController _note = TextEditingController(text: widget.note);
  int _pick = 0;
  final _card = GlobalKey();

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
                icon: IconBubble(icon: Icons.qr_code_2_rounded, color: p.mint, size: 64),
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
    final id = ids[_pick.clamp(0, ids.length - 1)];
    final amount = parsePaise(_amount.text);
    final link = upiLink(
      vpa: id.vpa,
      name: id.name.isEmpty ? s.profile.name : id.name,
      paise: amount > 0 ? amount : null,
      note: _note.text.trim(),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan to pay me'),
        actions: [
          IconButton(
            tooltip: 'Share QR',
            icon: Icon(Icons.ios_share_rounded, color: p.sky),
            onPressed: () => shareCapture(
              _card,
              amount > 0 ? 'Pay ${rupees(amount)} to ${id.vpa}\n$link' : 'Pay me on UPI: ${id.vpa}\n$link',
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: ids.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => PillChip(
                dense: true,
                label: ids[i].label,
                icon: Icons.account_balance_wallet_rounded,
                selected: i == _pick,
                onTap: () => setState(() => _pick = i),
              ),
            ),
          ),
          const SizedBox(height: 16),
          RepaintBoundary(
            key: _card,
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
              child: Column(
                children: [
                  Text(
                    id.name.isEmpty ? (s.profile.name.isEmpty ? 'Pay me' : s.profile.name) : id.name,
                    style: ts(18, 800, const Color(0xFF0B0D11)),
                  ),
                  Text(id.vpa, style: ts(13.5, 600, const Color(0xFF5B6473))),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: context.motion(260),
                    transitionBuilder: (c, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(a), child: c),
                    ),
                    child: QrImageView(
                      key: ValueKey(link),
                      data: link,
                      size: 240,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF0B0D11)),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Color(0xFF0B0D11),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    amount > 0 ? rupees(amount) : 'Any amount',
                    style: ts(24, 800, amount > 0 ? const Color(0xFF0DA673) : const Color(0xFF5B6473), tabular: true),
                  ),
                  if (_note.text.trim().isNotEmpty)
                    Text(_note.text.trim(), style: ts(13, 600, const Color(0xFF5B6473))),
                  const SizedBox(height: 6),
                  Text(
                    id.bank.isEmpty ? 'Scan with any UPI app · ${id.app}' : 'Scan with any UPI app · to ${id.bank}',
                    style: ts(11.5, 600, const Color(0xFF9AA2AF)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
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
          const SizedBox(height: 14),
          Pressable(
            onTap: () {
              Clipboard.setData(ClipboardData(text: id.vpa));
              HapticFeedback.selectionClick();
              toast(context, 'UPI ID copied');
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.copy_rounded, size: 16, color: p.textDim),
                const SizedBox(width: 6),
                Text('Copy ${id.vpa}', style: ts(13, 650, p.textDim)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
