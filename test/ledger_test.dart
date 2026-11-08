import 'package:flutter_test/flutter_test.dart';
import 'package:papatya_apt/core/ledger.dart';
import 'package:papatya_apt/core/money.dart';
import 'package:papatya_apt/data/models.dart';

Charge ch(String id, int amount, DateTime issue, {int term = 30, bool free = false}) => Charge(
      id: id,
      unitId: 'd01',
      kind: ChargeKind.dues,
      period: '${issue.year}-${issue.month.toString().padLeft(2, '0')}',
      title: id,
      amount: amount,
      issueDate: issue,
      dueDate: issue.add(Duration(days: term)),
      interestFree: free,
    );

Payment pay(int amount, DateTime date, {String unit = 'd01'}) =>
    Payment(id: '$amount${date.millisecondsSinceEpoch}', unitId: unit, amount: amount, date: date);

UnitLedger run(List<Charge> c, List<Payment> p, DateTime now, {bool interest = true}) => computeLedger(
      unitId: 'd01',
      charges: c,
      payments: p,
      now: now,
      interestEnabled: interest,
      monthlyRate: 0.05,
    );

void main() {
  group('money', () {
    test('formatTL', () {
      expect(formatTL(350000), '3.500 ₺');
      expect(formatTL(350050), '3.500,50 ₺');
      expect(formatTL(-6500000), '-65.000 ₺');
      expect(formatTL(7316700, showSign: true), '+73.167 ₺');
    });
    test('parseTL', () {
      expect(parseTL('3500'), 350000);
      expect(parseTL('3.500'), 350000);
      expect(parseTL('3.500,50'), 350050);
      expect(parseTL('3500,5'), 350050);
      expect(parseTL('3500.50'), 350050);
      expect(parseTL('1.234.567'), 123456700);
      expect(parseTL('abc'), null);
      expect(parseTL(''), null);
    });
  });

  group('ledger', () {
    final oct = DateTime(2026, 10, 1); // vade 31 Ekim

    test('vadesi gelmemiş borç faizsiz', () {
      final l = run([ch('a', 350000, oct)], [], DateTime(2026, 10, 20));
      expect(l.principalDue, 350000);
      expect(l.interestDue, 0);
      expect(l.overdueCharges, isEmpty);
      expect(l.nextDueDate, DateTime(2026, 10, 31));
    });

    test('30 gün gecikme → aylık %5', () {
      final l = run([ch('a', 350000, oct)], [], DateTime(2026, 11, 30));
      expect(l.maxOverdueDays, 30);
      expect(l.interestDue, 17500); // 3.500 × %5 = 175 TL
      expect(l.totalDue, 367500);
    });

    test('zamanında tam ödeme → borç yok', () {
      final l = run([ch('a', 350000, oct)], [pay(350000, DateTime(2026, 10, 10))], DateTime(2026, 12, 1));
      expect(l.totalDue, 0);
      expect(l.charges.single.isPaid, true);
    });

    test('geç ödenen anaparanın faizi kesinleşir ve borç kalır', () {
      final l = run([ch('a', 300000, oct)], [pay(300000, DateTime(2026, 11, 15))], DateTime(2026, 12, 31));
      // 15 gün gecikme: 3000 × 0.05/30 × 15 = 75 TL
      expect(l.principalDue, 0);
      expect(l.interestDue, 7500);
    });

    test('fazla ödeme önce faizi kapatır, sonra avans olur', () {
      final l = run(
        [ch('a', 300000, oct), ch('b', 300000, DateTime(2026, 12, 1))],
        [pay(300000 + 7500 + 100000, DateTime(2026, 11, 15))],
        DateTime(2026, 12, 5),
      );
      expect(l.interestDue, 0);
      // 1000 TL avans aralık aidatına uygulanır
      expect(l.credit, 0);
      expect(l.principalDue, 200000);
    });

    test('ödemeler FIFO (en eski vade önce)', () {
      final l = run(
        [ch('a', 100000, DateTime(2026, 8, 1)), ch('b', 100000, DateTime(2026, 9, 1))],
        [pay(150000, DateTime(2026, 8, 20))],
        DateTime(2026, 9, 10),
      );
      expect(l.charges[0].isPaid, true);
      expect(l.charges[1].remaining, 50000);
      expect(l.interestDue, 0);
    });

    test('faizsiz borç ve kapalı faiz ayarı', () {
      final now = DateTime(2027, 1, 30);
      expect(run([ch('a', 350000, oct, free: true)], [], now).interestDue, 0);
      expect(run([ch('a', 350000, oct)], [], now, interest: false).interestDue, 0);
    });

    test('borç silme (waiver) de bakiyeyi düşer', () {
      final l = run([ch('a', 350000, oct)],
          [Payment(id: 'w', unitId: 'd01', amount: 350000, date: DateTime(2026, 10, 5), method: PaymentMethod.waiver)],
          DateTime(2026, 12, 1));
      expect(l.totalDue, 0);
    });

    test('başka dairenin kayıtları karışmaz', () {
      final l = run([ch('a', 350000, oct)], [pay(350000, DateTime(2026, 10, 5), unit: 'd02')], DateTime(2026, 10, 10));
      expect(l.principalDue, 350000);
    });
  });

  group('aidat üretimi', () {
    test('idempotent ve daireye özel tutar', () {
      const s = AppSettings(defaultDues: 350000, paymentTermDays: 30);
      final units = [
        const Unit(id: 'd01', no: 1, floor: 1),
        const Unit(id: 'd02', no: 2, floor: 1, monthlyDues: 400000),
        const Unit(id: 'd03', no: 3, floor: 2, duesEnabled: false),
      ];
      final first = buildDuesCharges(period: '2026-11', units: units, settings: s, existingChargeIds: {});
      expect(first.length, 2);
      expect(first[1].amount, 400000);
      expect(first[0].dueDate, DateTime(2026, 12, 1));
      final again = buildDuesCharges(
          period: '2026-11', units: units, settings: s, existingChargeIds: first.map((e) => e.id).toSet());
      expect(again, isEmpty);
    });
    test('kat hesabı', () {
      expect(Unit.floorFor(1), 1);
      expect(Unit.floorFor(2), 1);
      expect(Unit.floorFor(3), 2);
      expect(Unit.floorFor(16), 8);
    });
  });
}
