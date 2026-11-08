/// Aylık faaliyet ve yıl sonu özet raporları (PDF).
library;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../data/models.dart';
import 'dates.dart';
import 'ledger.dart';
import 'money.dart';

class ReportData {
  final AppSettings settings;
  final List<Unit> units;
  final Map<String, UnitLedger> ledgers;
  final List<Payment> payments;
  final List<Income> incomes;
  final List<Expense> expenses;
  final String Function(String unitId) nameOf;

  const ReportData({
    required this.settings,
    required this.units,
    required this.ledgers,
    required this.payments,
    required this.incomes,
    required this.expenses,
    required this.nameOf,
  });

  int incomeIn(bool Function(DateTime) inRange) =>
      payments.where((p) => p.method.countsAsIncome && inRange(p.date)).fold<int>(0, (s, p) => s + p.amount) +
      incomes.where((i) => inRange(i.date)).fold<int>(0, (s, i) => s + i.amount);

  int duesIncomeIn(bool Function(DateTime) inRange) =>
      payments.where((p) => p.method.countsAsIncome && inRange(p.date)).fold<int>(0, (s, p) => s + p.amount);

  int expenseIn(bool Function(DateTime) inRange) =>
      expenses.where((e) => inRange(e.date)).fold<int>(0, (s, e) => s + e.amount);
}

/// Ay özeti sayıları (hem ekranda hem PDF'te kullanılır)
class MonthSummary {
  final int income, expense, collected, outstanding, paidCount, totalCount;
  const MonthSummary(this.income, this.expense, this.collected, this.outstanding, this.paidCount, this.totalCount);
  int get net => income - expense;
}

MonthSummary monthSummary(ReportData d, DateTime month) {
  bool inM(DateTime x) => sameMonth(x, month);
  final period = periodKey(month);
  var paid = 0, total = 0, outstanding = 0;
  for (final u in d.units) {
    final st = d.ledgers[u.id]?.statusForPeriod(period);
    if (st == null) continue;
    total++;
    if (st.isPaid) {
      paid++;
    } else {
      outstanding += st.remaining;
    }
  }
  return MonthSummary(d.incomeIn(inM), d.expenseIn(inM), d.duesIncomeIn(inM), outstanding, paid, total);
}

Future<pw.ThemeData> _theme() async {
  await _loadLogo();
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
  return pw.ThemeData.withFont(base: regular, bold: bold);
}

const _navy = PdfColor.fromInt(0xFF4A5D7E);
const _green = PdfColor.fromInt(0xFF2E9D47);
const _red = PdfColor.fromInt(0xFFE53935);

pw.MemoryImage? _logo;

Future<pw.MemoryImage> _loadLogo() async =>
    _logo ??= pw.MemoryImage((await rootBundle.load('assets/brand/app_logo.png')).buffer.asUint8List());

pw.Widget _header(AppSettings s, String title, String subtitle) => pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.circular(8)),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        if (_logo != null) pw.Padding(padding: const pw.EdgeInsets.only(right: 12), child: pw.Image(_logo!, width: 46, height: 46)),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(s.buildingName, style: pw.TextStyle(color: PdfColors.white, fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 2),
          pw.Text(title, style: const pw.TextStyle(color: PdfColors.white, fontSize: 12)),
        ])),
        pw.Text(subtitle, style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
      ]),
    );

pw.Widget _stat(String label, String value, PdfColor color) => pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.all(4),
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Column(children: [
          pw.Text(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: color)),
          pw.SizedBox(height: 2),
          pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        ]),
      ),
    );

pw.Widget _section(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(t, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _navy)),
    );

pw.Widget _table(List<String> headers, List<List<String>> rows, {Map<int, pw.Alignment>? align}) => pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: _navy),
      cellStyle: const pw.TextStyle(fontSize: 9),
      cellAlignments: align ?? {},
      oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF3F3F8)),
      border: null,
    );

pw.Widget _footer(pw.Context c, AppSettings s) => pw.Container(
      alignment: pw.Alignment.centerRight,
      margin: const pw.EdgeInsets.only(top: 8),
      child: pw.Text('${s.buildingName} • Oluşturma: ${fmtDateTime(DateTime.now())} • Sayfa ${c.pageNumber}/${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
    );

Future<Uint8List> buildMonthlyPdf(ReportData d, DateTime month) async {
  final doc = pw.Document(theme: await _theme());
  final sum = monthSummary(d, month);
  final period = periodKey(month);
  final monthExpenses = d.expenses.where((e) => sameMonth(e.date, month)).toList()..sort((a, b) => a.date.compareTo(b.date));

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    footer: (c) => _footer(c, d.settings),
    build: (c) => [
      _header(d.settings, 'Aylık Faaliyet Özeti', monthLabel(month)),
      pw.SizedBox(height: 12),
      pw.Row(children: [
        _stat('Gelir', formatTL(sum.income, showSign: true), _green),
        _stat('Gider', formatTL(-sum.expense), _red),
        _stat('Net', formatTL(sum.net), _navy),
      ]),
      pw.Row(children: [
        _stat('Aidat Tahsilatı', formatTL(sum.collected), _navy),
        _stat('Bekleyen Aidat', formatTL(sum.outstanding), PdfColors.orange),
        _stat('Ödeyen Daire', '${sum.paidCount}/${sum.totalCount}', _green),
      ]),
      _section('Aidat Durumu'),
      _table(
        ['Daire', 'Kişi', 'Aidat', 'Ödenen', 'Kalan', 'Durum'],
        [
          for (final u in d.units)
            if (d.ledgers[u.id]?.statusForPeriod(period) case final st?)
              [
                '${u.no}',
                d.nameOf(u.id),
                formatTL(st.charge.amount),
                formatTL(st.paid),
                formatTL(st.remaining > 0 ? st.remaining : 0),
                st.isPaid ? 'Ödendi' : (st.isPartial ? 'Kısmi' : 'Ödenmedi'),
              ],
        ],
        align: {2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight},
      ),
      _section('Giderler (${monthExpenses.length})'),
      if (monthExpenses.isEmpty)
        pw.Text('Bu ay gider kaydı yok.', style: const pw.TextStyle(fontSize: 10))
      else
        _table(
          ['Tarih', 'Açıklama', 'Kategori', 'Tür', 'Tutar'],
          [for (final e in monthExpenses) [fmtDateShort(e.date), e.title, e.category, e.frequency.label, formatTL(e.amount)]],
          align: {4: pw.Alignment.centerRight},
        ),
    ],
  ));
  return doc.save();
}

Future<Uint8List> buildYearlyPdf(ReportData d, int year) async {
  final doc = pw.Document(theme: await _theme());
  bool inY(DateTime x) => x.year == year;
  final income = d.incomeIn(inY);
  final expense = d.expenseIn(inY);
  final yearExpenses = d.expenses.where((e) => inY(e.date)).toList();
  final byCategory = <String, int>{};
  for (final e in yearExpenses) {
    byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amount;
  }
  final monthlyType = yearExpenses.where((e) => e.frequency == ExpenseFrequency.monthly).fold<int>(0, (s, e) => s + e.amount);
  final yearlyType = expense - monthlyType;
  final debtors = d.units.where((u) => (d.ledgers[u.id]?.totalDue ?? 0) > 0).toList();

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    footer: (c) => _footer(c, d.settings),
    build: (c) => [
      _header(d.settings, 'Yıl Sonu Özeti', '$year'),
      pw.SizedBox(height: 12),
      pw.Row(children: [
        _stat('Toplam Gelir', formatTL(income, showSign: true), _green),
        _stat('Toplam Gider', formatTL(-expense), _red),
        _stat('Net', formatTL(income - expense), _navy),
      ]),
      pw.Row(children: [
        _stat('Aylık Giderler', formatTL(monthlyType), _navy),
        _stat('Yıllık Giderler', formatTL(yearlyType), _navy),
        _stat('Güncel Alacak', formatTL(debtors.fold(0, (s, u) => s + d.ledgers[u.id]!.totalDue)), PdfColors.orange),
      ]),
      _section('Aylara Göre'),
      _table(
        ['Ay', 'Gelir', 'Gider', 'Net'],
        [
          for (var m = 1; m <= 12; m++)
            () {
              final mi = d.incomeIn((x) => x.year == year && x.month == m);
              final me = d.expenseIn((x) => x.year == year && x.month == m);
              return [trMonths[m - 1], formatTL(mi), formatTL(me), formatTL(mi - me)];
            }(),
        ],
        align: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
      ),
      _section('Gider Kategorileri'),
      _table(
        ['Kategori', 'Tutar', 'Pay'],
        [
          for (final e in (byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
            [e.key, formatTL(e.value), expense == 0 ? '-' : '%${(e.value * 100 / expense).toStringAsFixed(1)}'],
        ],
        align: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
      ),
      _section('Borçlu Daireler'),
      if (debtors.isEmpty)
        pw.Text('Borçlu daire yok.', style: const pw.TextStyle(fontSize: 10))
      else
        _table(
          ['Daire', 'Kişi', 'Anapara', 'Gecikme Tazm.', 'Toplam'],
          [
            for (final u in debtors)
              [
                '${u.no}',
                d.nameOf(u.id),
                formatTL(d.ledgers[u.id]!.principalDue),
                formatTL(d.ledgers[u.id]!.interestDue),
                formatTL(d.ledgers[u.id]!.totalDue),
              ],
          ],
          align: {2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight},
        ),
    ],
  ));
  return doc.save();
}

/// Dekont dökümü satırı
class ReceiptRow {
  final DateTime date;
  final String type, title, who, fileName;
  final int? unitNo, amount;
  final DateTime? uploadedAt;
  const ReceiptRow({
    required this.date,
    required this.type,
    required this.title,
    required this.who,
    required this.fileName,
    this.unitNo,
    this.amount,
    this.uploadedAt,
  });
}

Future<Uint8List> buildReceiptsPdf(AppSettings s, List<ReceiptRow> rows, String period, {required int total}) async {
  final doc = pw.Document(theme: await _theme());
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(24),
    footer: (c) => _footer(c, s),
    build: (c) => [
      _header(s, 'Dekont Dökümü', period),
      pw.SizedBox(height: 10),
      pw.Text('${rows.length} belge · toplam ${formatTL(total)}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      _table(
        ['Tarih', 'Tür', 'Açıklama', 'Kişi', 'Daire', 'Tutar', 'Dosya', 'Yüklenme'],
        [
          for (final r in rows)
            [
              fmtDateShort(r.date),
              r.type,
              r.title,
              r.who,
              r.unitNo == null ? '-' : '${r.unitNo}',
              r.amount == null ? '-' : formatTL(r.amount!),
              r.fileName,
              r.uploadedAt == null ? '-' : fmtDateTime(r.uploadedAt!),
            ],
        ],
        align: {4: pw.Alignment.center, 5: pw.Alignment.centerRight},
      ),
    ],
  ));
  return doc.save();
}

Future<void> sharePdf(Uint8List bytes, String filename) => Printing.sharePdf(bytes: bytes, filename: filename);
