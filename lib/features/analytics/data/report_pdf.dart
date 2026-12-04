import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/money.dart';
import '../domain/monthly_report.dart';

/// Fonts embedded in the PDF (bundled OFL fonts).
class ReportFonts {
  const ReportFonts({
    required this.regular,
    required this.medium,
    required this.mono,
  });
  final ByteData regular;
  final ByteData medium;
  final ByteData mono;
}

/// Renders a lightweight, monochrome PDF of a [MonthlyReport].
Future<Uint8List> renderReportPdf(MonthlyReport r, ReportFonts fonts) async {
  final regular = pw.Font.ttf(fonts.regular);
  final medium = pw.Font.ttf(fonts.medium);
  final mono = pw.Font.ttf(fonts.mono);
  const ink = PdfColor.fromInt(0xFF111111);
  const grey = PdfColor.fromInt(0xFF666666);
  const line = PdfColor.fromInt(0xFFD8D8D8);
  const red = PdfColor.fromInt(0xFFD71920);

  pw.TextStyle body([PdfColor c = ink]) =>
      pw.TextStyle(font: regular, fontSize: 10, color: c);
  pw.TextStyle label() =>
      pw.TextStyle(font: mono, fontSize: 8, color: grey, letterSpacing: 1.6);
  pw.TextStyle num([double size = 10]) =>
      pw.TextStyle(font: mono, fontSize: size, color: ink);

  pw.Widget section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
    child: pw.Text(title.toUpperCase(), style: label()),
  );

  pw.Widget table(
    List<List<String>> rows, {
    List<int> numericCols = const [],
  }) => pw.Table(
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: line, width: 0.5),
    ),
    children: [
      for (final row in rows)
        pw.TableRow(
          children: [
            for (var i = 0; i < row.length; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Text(
                  row[i],
                  style: numericCols.contains(i) ? num(9.5) : body(),
                  textAlign: numericCols.contains(i)
                      ? pw.TextAlign.right
                      : pw.TextAlign.left,
                ),
              ),
          ],
        ),
    ],
  );

  final x = r.insights;
  final doc = pw.Document(
    title: 'OneVault report ${r.month.long()}',
    author: 'OneVault',
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Generated ${r.generatedOn.display()} · figures calculated on your device',
            style: label(),
          ),
          pw.Text('${ctx.pageNumber}/${ctx.pagesCount}', style: label()),
        ],
      ),
      build: (ctx) => [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'ONEVAULT',
              style: pw.TextStyle(font: medium, fontSize: 18, letterSpacing: 3),
            ),
            pw.Container(
              width: 8,
              height: 8,
              decoration: const pw.BoxDecoration(
                color: red,
                shape: pw.BoxShape.circle,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'MONTHLY REPORT · ${r.month.long().toUpperCase()}',
          style: label(),
        ),
        section('Totals by currency'),
        if (x.byCurrency.isEmpty)
          pw.Text('No charges recorded for this month.', style: body(grey))
        else
          table(
            [
              [
                'Currency',
                'Billed this month',
                'Monthly run rate',
                'Yearly run rate',
              ],
              for (final c in x.byCurrency.values)
                [
                  c.currency,
                  format(c.total, forceDecimals: true),
                  format(c.runRateMonthly, forceDecimals: true),
                  format(c.runRateYearly, forceDecimals: true),
                ],
            ],
            numericCols: const [1, 2, 3],
          ),
        pw.Text(
          'Amounts in different currencies are listed separately and never combined.',
          style: body(grey).copyWith(fontSize: 8),
        ),
        section('Subscriptions'),
        table(
          [
            [
              'Active',
              'Trials',
              'Paused',
              'Cancelled',
              'New this month',
              'Cancelled this month',
            ],
            [
              '${x.activeCount}',
              '${x.trialCount}',
              '${x.pausedCount}',
              '${x.cancelledCount}',
              '${x.newInPeriod.length}',
              '${x.cancelledInPeriod.length}',
            ],
          ],
          numericCols: const [0, 1, 2, 3, 4, 5],
        ),
        section('Active at month end'),
        if (r.activeSubscriptions.isEmpty)
          pw.Text('None.', style: body(grey))
        else
          table(
            [
              ['Service', 'Plan', 'Cycle', 'Price'],
              for (final s in r.activeSubscriptions)
                [
                  s.serviceName,
                  s.plan.isEmpty ? '-' : s.plan,
                  s.interval.label,
                  format(s.price, forceDecimals: true),
                ],
            ],
            numericCols: const [3],
          ),
        for (final c in x.byCurrency.values)
          if (c.categories.isNotEmpty) ...[
            section('Category breakdown (${c.currency}, monthly)'),
            table(
              [
                ['Category', 'Share', 'Per month'],
                for (final s in c.categories)
                  [
                    s.category.label,
                    '${s.percent}%',
                    format(
                      Money(s.monthlyMinor, c.currency),
                      forceDecimals: true,
                    ),
                  ],
              ],
              numericCols: const [1, 2],
            ),
          ],
        section('Price changes this month'),
        if (x.priceChanges.isEmpty)
          pw.Text('None recorded.', style: body(grey))
        else
          table(
            [
              ['Service', 'Before', 'After'],
              for (final p in x.priceChanges)
                [
                  p.subscription.serviceName,
                  format(
                    Money(p.change.previousMinor, p.change.currency),
                    forceDecimals: true,
                  ),
                  format(
                    Money(p.change.newMinor, p.change.currency),
                    forceDecimals: true,
                  ),
                ],
            ],
            numericCols: const [1, 2],
          ),
        section('Upcoming renewals (30 days after month end)'),
        if (x.upcoming.isEmpty)
          pw.Text('None.', style: body(grey))
        else
          table(
            [
              ['Service', 'Date', 'Amount'],
              for (final (s, d) in x.upcoming)
                [
                  s.serviceName,
                  d.display(),
                  format(s.price, forceDecimals: true),
                ],
            ],
            numericCols: const [2],
          ),
      ],
    ),
  );
  return doc.save();
}
