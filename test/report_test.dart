import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/ledger.dart';
import 'package:papatya_apt/core/messages.dart';
import 'package:papatya_apt/data/models.dart';

Charge dues(String unit, String period, {int amount = 50000}) {
  final issue = DateTime.parse('$period-01');
  return Charge(
    id: '$unit-$period',
    unitId: unit,
    kind: ChargeKind.dues,
    period: period,
    title: '$period Aidatı',
    amount: amount,
    issueDate: issue,
    dueDate: issue.add(const Duration(days: 30)),
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  final now = DateTime(2026, 12, 16);
  const units = [Unit(id: 'd01', no: 1, floor: 1), Unit(id: 'd02', no: 2, floor: 1), Unit(id: 'd03', no: 3, floor: 1)];
  final charges = [
    // d01: Ekim, Kasım, Aralık ödenmedi
    dues('d01', '2026-10'), dues('d01', '2026-11'), dues('d01', '2026-12'),
    // d02: Aralık ödendi, Ekim'i geç ödedi (kesinleşmiş faiz kaldı)
    dues('d02', '2026-10'), dues('d02', '2026-12'),
    // d03: her şey zamanında + demirbaş borcu gecikmede
    dues('d03', '2026-12'),
    Charge(id: 'x', unitId: 'd03', kind: ChargeKind.extra, title: 'Çatı tamiri', amount: 100000,
        issueDate: DateTime(2026, 10, 1), dueDate: DateTime(2026, 10, 31)),
  ];
  final payments = [
    Payment(id: 'p1', unitId: 'd02', amount: 50000, date: DateTime(2026, 11, 30), target: PaymentTarget.dues), // Ekim, 30 gün geç
    Payment(id: 'p2', unitId: 'd02', amount: 50000, date: DateTime(2026, 12, 5), target: PaymentTarget.dues), // Aralık
    Payment(id: 'p3', unitId: 'd03', amount: 50000, date: DateTime(2026, 12, 2), target: PaymentTarget.dues),
  ];
  final ledgers = {
    for (final u in units)
      u.id: computeLedger(unitId: u.id, charges: charges, payments: payments, now: now, interestEnabled: true, monthlyRate: 0.05),
  };
  String nameOf(String id) => {'d01': 'Ayşe', 'd02': 'Mehmet', 'd03': 'Fatma'}[id]!;

  test('rapor satırları: geçmiş aylar ve gecikme faizi dahil', () {
    final rows = duesReportRows(period: '2026-12', units: units, ledgers: ledgers, nameOf: nameOf);
    final r1 = rows.firstWhere((r) => r.unitNo == 1);
    expect(r1.remaining, 50000);
    expect(r1.otherMonths, ['Ekim', 'Kasım']);
    expect(r1.otherMonthsDue, 100000);
    // Ekim: 46 gün → 500 × %5/30 × 46 = 38,33 ₺; Kasım: 15 gün → 12,50 ₺
    expect(r1.interest, 3833 + 1250);
    expect(r1.overdueDays, 46);
    expect(r1.totalDue, 150000 + 5083);

    // Aralık'ı ödedi ama Ekim'i 30 gün geç ödediği için 25 ₺ faiz borcu var → borçlu sayılır
    final r2 = rows.firstWhere((r) => r.unitNo == 2);
    expect(r2.isPaid, isTrue);
    expect(r2.interest, 2500);
    expect(r2.hasDebt, isTrue);

    final r3 = rows.firstWhere((r) => r.unitNo == 3);
    expect(r3.hasDebt, isFalse);

    final others = otherDebtRows(units: units, ledgers: ledgers, nameOf: nameOf);
    expect(others.single.unitNo, 3);
    expect(others.single.interest, 7667); // 1.000 ₺ × %5/30 × 46 gün
    expect(others.single.amount, 107667);
  });

  test('metin raporu faizi ve geçmiş ayları gösterir', () {
    final t = monthlyDuesReportText(s: const AppSettings(), period: '2026-12', units: units, ledgers: ledgers, nameOf: nameOf);
    expect(t, contains('Daire 1 (Ayşe): *1.550,83 TL*'));
    expect(t, contains('Aralık 500 TL · Ekim, Kasım 1.000 TL · Gecikme faizi 50,83 TL · 46 gün'));
    expect(t, contains('Daire 2 (Mehmet): *25 TL*'));
    expect(t, contains('Aralık ödendi · Gecikme faizi 25 TL'));
    expect(t, contains('BORCU OLMAYANLAR (1):*\n- Daire 3 (Fatma)'));
    expect(t, contains('Çatı tamiri · Gecikme faizi 76,67 TL · 46 gün'));
    expect(t, contains('aylık %5'));
  });
}
