// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../data/money.dart';
import '../logic/period.dart';
import '../state/app_state.dart';

/// PDF statement for one period, shared via the share menu. (CSV lives in csv_io.dart.)
class Exporter {
  /// PDF statement for [p]: summary, where it went, every entry, people balances.
  static Future<void> pdf(AppState s, Period p) async {
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Manrope-Variable.ttf'));
    final theme = pw.ThemeData.withFont(base: font, bold: font);
    final pic = s.picture(p);
    final items = s.entriesIn(p).where((e) => !e.voided).toList()..sort((a, b) => a.at.compareTo(b.at));
    final cats = s.byCategory(p);
    const ink = PdfColor.fromInt(0xFF0B0D11), mint = PdfColor.fromInt(0xFF0DA673), dim = PdfColor.fromInt(0xFF5B6473);
    final name = s.profile.name.trim();

    pw.Widget kv(String k, String v, {PdfColor? c, bool strong = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(k, style: pw.TextStyle(color: dim, fontSize: 10)),
          ),
          pw.Text(
            v,
            style: pw.TextStyle(color: c ?? ink, fontSize: strong ? 12 : 10),
          ),
        ],
      ),
    );

    final doc = pw.Document(title: 'Hisaab statement ${p.label}', author: 'Hisaab');
    doc.addPage(
      pw.MultiPage(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (_) => pw.Row(
          children: [
            pw.Text('Hisaab', style: pw.TextStyle(fontSize: 18, color: mint)),
            pw.Spacer(),
            pw.Text('${name.isEmpty ? '' : '$name · '}${p.label}', style: pw.TextStyle(fontSize: 10, color: dim)),
          ],
        ),
        footer: (c) => pw.Row(
          children: [
            pw.Text('Made with Hisaab · BlackWolf', style: pw.TextStyle(fontSize: 8, color: dim)),
            pw.Spacer(),
            pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: pw.TextStyle(fontSize: 8, color: dim)),
          ],
        ),
        build: (_) => [
          pw.SizedBox(height: 14),
          pw.Text('Statement', style: pw.TextStyle(fontSize: 22, color: ink)),
          pw.Text(
            '${DateFormat('d MMM y').format(p.start)} to ${DateFormat('d MMM y').format(p.lastDay)}',
            style: pw.TextStyle(fontSize: 10, color: dim),
          ),
          pw.SizedBox(height: 14),
          kv('Money in', rupees(pic.moneyIn)),
          kv('Bills & set-asides', rupees(pic.committed)),
          kv('Spent', rupees(pic.spent)),
          kv('Saved', rupees(pic.savingsBucket)),
          if (pic.withPeople != 0) kv('With people (lent − returned)', rupees(pic.withPeople)),
          pw.Divider(color: dim),
          kv(
            pic.left >= 0 ? 'Left' : 'Over by',
            rupees(pic.left.abs()),
            c: pic.left >= 0 ? mint : PdfColors.red,
            strong: true,
          ),
          if (cats.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text('Where it went', style: pw.TextStyle(fontSize: 13, color: ink)),
            pw.SizedBox(height: 6),
            for (final c in cats) kv(c.key, rupees(c.value)),
          ],
          pw.SizedBox(height: 16),
          pw.Text('Entries (${items.length})', style: pw.TextStyle(fontSize: 13, color: ink)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Name', 'Category', 'Via', 'Amount'],
            data: [
              for (final e in items)
                [
                  DateFormat('d MMM, h:mm a').format(e.at),
                  e.title,
                  e.category,
                  e.method,
                  '${switch (e.kind) {
                    EntryKind.spent => '-',
                    EntryKind.received => '+',
                    EntryKind.moved => '',
                  }}${rupees(e.paise)}',
                ],
            ],
            headerStyle: pw.TextStyle(fontSize: 9, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: ink),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            cellAlignments: {4: pw.Alignment.centerRight},
            border: null,
            oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F3F6)),
          ),
          if (s.balances.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text('People', style: pw.TextStyle(fontSize: 13, color: ink)),
            pw.SizedBox(height: 6),
            for (final b in s.balances)
              kv(
                s.nameOf(b.key),
                '${b.value > 0 ? 'owes you' : 'you owe'} ${rupees(b.value.abs())}',
                c: b.value > 0 ? mint : PdfColors.red,
              ),
          ],
        ],
      ),
    );
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/Hisaab-statement-${DateFormat('yyyy-MM').format(p.start)}.pdf');
    await f.writeAsBytes(await doc.save());
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'application/pdf')],
        subject: 'Hisaab statement ${p.label}',
      ),
    );
  }
}
