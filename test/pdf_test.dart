import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/pdf_reports.dart';
import 'package:papatya_apt/data/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('dekont dökümü PDF (logolu) üretilir', () async {
    final bytes = await buildReceiptsPdf(
      const AppSettings(),
      [
        ReceiptRow(date: DateTime(2026, 11, 5), type: 'Gider', title: 'Asansör bakımı', who: 'Yönetici', fileName: 'fatura.pdf', amount: 250000),
        ReceiptRow(date: DateTime(2026, 11, 7), type: 'Aidat Tahsilatı', title: 'Havale', who: 'Ayşe', unitNo: 5, fileName: 'dekont.jpg', amount: 350000, uploadedAt: DateTime(2026, 11, 7, 12)),
      ],
      '2026',
      total: 600000,
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(20000)); // gömülü font + logo
  });

  test('aylık ve yıllık rapor PDF üretilir', () async {
    final d = ReportData(
      settings: const AppSettings(),
      units: const [Unit(id: 'd01', no: 1, floor: 1)],
      ledgers: const {},
      payments: const [],
      incomes: const [],
      expenses: [Expense(id: 'e', title: 'Elektrik', category: 'Elektrik', amount: 100000, date: DateTime(2026, 11, 3))],
      nameOf: (_) => '',
    );
    expect(String.fromCharCodes((await buildMonthlyPdf(d, DateTime(2026, 11))).take(5)), '%PDF-');
    expect(String.fromCharCodes((await buildYearlyPdf(d, 2026)).take(5)), '%PDF-');
  });
}
