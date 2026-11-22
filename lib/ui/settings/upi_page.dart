// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/upi.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../qr/qr_screen.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Payments & UPI: your UPI IDs, each labelled with its app. The first one is your default for QR.
class UpiPage extends StatelessWidget {
  const UpiPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final ids = s.upiIds;
    return Scaffold(
      appBar: AppBar(title: const Text('Payments & UPI')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            child: Text(
              'Your UPI IDs, one place. People scan your QR and pay the exact amount, in any UPI app.',
              style: ts(13.5, 500, p.textDim, height: 1.45),
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < ids.length; i++)
            FadeSlideIn(
              index: i + 1,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Pressable(
                  scale: .98,
                  onTap: () => showAppSheet(context, _UpiEditor(index: i)),
                  child: Panel(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        IconBubble(icon: Icons.account_balance_wallet_rounded, color: p.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      ids[i].bank.isEmpty ? ids[i].app : '${ids[i].app} · ${ids[i].bank}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ts(15, 750, p.text),
                                    ),
                                  ),
                                  if (i == 0) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: p.accent.withValues(alpha: .14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text('default', style: ts(11, 700, p.accent)),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                ids[i].vpa,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(13, 600, p.textDim),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.textFaint),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 6),
          FadeSlideIn(
            index: ids.length + 1,
            child: PillChip(
              label: 'Add UPI ID',
              icon: Icons.add_rounded,
              selected: true,
              onTap: () => showAppSheet(context, const _UpiEditor()),
            ),
          ),
          if (ids.isNotEmpty) ...[
            const SizedBox(height: 18),
            PrimaryButton(label: 'Show my QR', icon: Icons.qr_code_2_rounded, onTap: () => showUpiQr(context)),
          ],
        ],
      ),
    );
  }
}

class _UpiEditor extends StatefulWidget {
  const _UpiEditor({this.index});
  final int? index;

  @override
  State<_UpiEditor> createState() => _UpiEditorState();
}

class _UpiEditorState extends State<_UpiEditor> {
  static const _apps = ['PhonePe', 'GPay', 'POP', 'Amazon Pay', 'Paytm', 'BHIM', 'Bank app', 'Other'];
  late final UpiId? _base = widget.index == null ? null : AppScope.read(context).upiIds[widget.index!];
  late String _app = _base?.app ?? 'PhonePe';
  late String _bank = _base?.bank ?? '';
  late final TextEditingController _vpa = TextEditingController(text: _base?.vpa ?? '');
  late final TextEditingController _name = TextEditingController(text: _base?.name ?? '');
  bool _default = false;

  @override
  void dispose() {
    _vpa.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final ok = validVpa(_vpa.text);
    return SheetScaffold(
      title: widget.index == null ? 'Add UPI ID' : 'Edit UPI ID',
      trailing: widget.index == null
          ? null
          : IconButton(
              tooltip: 'Remove',
              icon: Icon(Icons.delete_outline_rounded, color: p.coral),
              onPressed: () async {
                final list = [...s.upiIds]..removeAt(widget.index!);
                await s.saveUpiIds(list);
                if (context.mounted) Navigator.pop(context);
              },
            ),
      action: PrimaryButton(
        label: 'Save',
        icon: Icons.check_rounded,
        onTap: !ok
            ? null
            : () async {
                final id = UpiId(app: _app, vpa: _vpa.text.trim(), name: _name.text.trim(), bank: _bank);
                final list = [...s.upiIds];
                if (widget.index == null) {
                  list.add(id);
                } else {
                  list[widget.index!] = id;
                }
                if (_default) {
                  list
                    ..remove(id)
                    ..insert(0, id);
                }
                await s.saveUpiIds(list);
                if (context.mounted) Navigator.pop(context);
              },
      ),
      children: [
        const FieldLabel('App', top: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in _apps)
              PillChip(dense: true, label: a, selected: a == _app, onTap: () => setState(() => _app = a)),
          ],
        ),
        const FieldLabel('Money lands in (bank)'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final b in upiBanks)
              PillChip(
                dense: true,
                label: b,
                icon: b == _bank ? Icons.account_balance_rounded : null,
                selected: b == _bank,
                onTap: () => setState(() => _bank = b == _bank ? '' : b),
              ),
          ],
        ),
        const FieldLabel('UPI ID'),
        TextField(
          controller: _vpa,
          onChanged: (_) => setState(() {}),
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          style: ts(16, 650, p.text),
          decoration: InputDecoration(
            hintText: 'yourname@ybl',
            errorText: _vpa.text.isNotEmpty && !ok ? 'Looks like name@bank' : null,
          ),
        ),
        const FieldLabel('Name shown to the payer (optional)'),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          style: ts(15, 600, p.text),
          decoration: InputDecoration(hintText: s.profile.name.isEmpty ? 'Your name' : s.profile.name),
        ),
        if (widget.index != 0 && s.upiIds.isNotEmpty) ...[
          const SizedBox(height: 12),
          SwitchRow(
            title: 'Use as default',
            sub: 'Shown first on your QR',
            value: _default,
            onChanged: (v) => setState(() => _default = v),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}
