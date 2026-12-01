/// Daire cari hesabı ve gecikme tazminatı (faiz) hesaplama motoru.
///
/// Kurallar (docs/ARCHITECTURE.md ile aynı):
/// * Faiz hiçbir yerde saklanmaz; her zaman tahakkuk + ödemelerden yeniden hesaplanır.
/// * Daire tek hesaptır: malik ve kiracı aynı borcu görür, ödemeyi herhangi biri yapabilir.
/// * Aidat ile demirbaş/ek ödeme/diğer borçlar **ayrı kalemlerdir** ([PaymentTarget]):
///   aidat ödemesi yalnızca aidat borçlarına, demirbaş ödemesi yalnızca diğer borçlara sayılır.
///   Kalemi belirtilmemiş eski ödemeler önce aidata, sonra diğer borçlara gider.
/// * Kalem içinde ödeme önce **en eski vadeli** anaparaya, sonra o kalemin birikmiş faizine,
///   artan kısım **alacak (avans)** olarak aynı kalemin sonraki borçlarına uygulanır.
/// * Gecikme tazminatı basit faizdir: kalan anapara × aylık oran × gecikme günü / 30.
///   (Kat Mülkiyeti Kanunu md. 20 → aylık %5)
/// * Geç ödenen anaparanın işlemiş faizi ödeme anında "kesinleşir" ve borç olarak kalır.
/// * `interestFree` işaretli tahakkuklara veya ayarlardan kapatıldığında faiz işlemez.
library;

import '../data/models.dart';
import 'dates.dart';

/// Avans parçası: hangi tarihte, hangi kalemden kalan ne kadar tutar (null kalem → her borca)
class CreditChunk {
  final DateTime date;
  int amount;
  final PaymentTarget? target;
  CreditChunk(this.date, this.amount, this.target);
}

class ChargeStatus {
  final Charge charge;
  int paid = 0;
  int interestAccrued = 0; // kesinleşmiş + işleyen (kuruş)
  DateTime? fullyPaidAt;

  ChargeStatus(this.charge);

  PaymentTarget get target => charge.kind.target;
  int get remaining => charge.amount - paid;
  bool get isPaid => remaining <= 0;
  bool get isPartial => paid > 0 && remaining > 0;

  /// Vade geçmiş ve hâlâ borç varsa gecikme günü, yoksa 0.
  int overdueDays(DateTime now) {
    if (isPaid) return 0;
    final d = daysBetween(charge.dueDate, now);
    return d > 0 ? d : 0;
  }

  bool isOverdue(DateTime now) => overdueDays(now) > 0;
}

class UnitLedger {
  final String unitId;
  final List<ChargeStatus> charges; // vade sırasına göre
  final int totalCharged;
  final int totalPaid;
  final int principalDue; // kalan anapara
  final int interestDue; // ödenmemiş faiz
  final int credit; // avans / fazla ödeme
  final DateTime now;

  /// Kalem bazında ödenmemiş faiz
  final Map<PaymentTarget, int> interestByTarget;

  const UnitLedger({
    required this.unitId,
    required this.charges,
    required this.totalCharged,
    required this.totalPaid,
    required this.principalDue,
    required this.interestDue,
    required this.credit,
    required this.now,
    this.interestByTarget = const {},
  });

  int get totalDue => principalDue + interestDue;
  bool get hasDebt => totalDue > 0;

  /// Bir kalemin (aidat / demirbaş & diğer) toplam borcu: kalan anapara + faiz
  int dueFor(PaymentTarget t) =>
      charges.where((c) => c.target == t && c.remaining > 0).fold(0, (s, c) => s + c.remaining) + (interestByTarget[t] ?? 0);

  /// Ödeme formunda varsayılan kalem: aidat borcu varsa aidat, yoksa borcu olan diğer kalem
  PaymentTarget get suggestedTarget =>
      dueFor(PaymentTarget.dues) == 0 && dueFor(PaymentTarget.other) > 0 ? PaymentTarget.other : PaymentTarget.dues;

  List<ChargeStatus> get openCharges => charges.where((c) => !c.isPaid).toList();
  List<ChargeStatus> get overdueCharges => charges.where((c) => c.isOverdue(now)).toList();

  /// Vadesi geçmiş anapara toplamı
  int get overduePrincipal => overdueCharges.fold(0, (s, c) => s + c.remaining);

  /// En eski gecikmenin gün sayısı (yoksa 0)
  int get maxOverdueDays => overdueCharges.fold(0, (m, c) => c.overdueDays(now) > m ? c.overdueDays(now) : m);

  /// Henüz vadesi gelmemiş en yakın ödenmemiş borcun vadesi
  DateTime? get nextDueDate {
    final upcoming = openCharges.where((c) => !c.isOverdue(now)).toList()
      ..sort((a, b) => a.charge.dueDate.compareTo(b.charge.dueDate));
    return upcoming.isEmpty ? null : upcoming.first.charge.dueDate;
  }

  ChargeStatus? statusForPeriod(String period) {
    for (final c in charges) {
      if (c.charge.kind == ChargeKind.dues && c.charge.period == period) return c;
    }
    return null;
  }

  static UnitLedger empty(String unitId, DateTime now) => UnitLedger(
        unitId: unitId,
        charges: const [],
        totalCharged: 0,
        totalPaid: 0,
        principalDue: 0,
        interestDue: 0,
        credit: 0,
        now: now,
      );
}

/// Dairenin cari hesabı. Malik/kiracı ayrımı yapılmaz: daire tek hesaptır.
UnitLedger computeUnitLedger({
  required String unitId,
  required List<Charge> charges,
  required List<Payment> payments,
  required DateTime now,
  required bool interestEnabled,
  required double monthlyRate,
}) =>
    computeLedger(
      unitId: unitId,
      charges: charges,
      payments: payments,
      now: now,
      interestEnabled: interestEnabled,
      monthlyRate: monthlyRate,
    );

/// Kalem sırası: belirli kalem → yalnızca o; belirtilmemiş → önce aidat, sonra diğer
List<PaymentTarget> _targetsOf(PaymentTarget? t) => t == null ? PaymentTarget.values : [t];

UnitLedger computeLedger({
  required String unitId,
  required List<Charge> charges,
  required List<Payment> payments,
  required DateTime now,
  required bool interestEnabled,
  required double monthlyRate,
}) {
  final dailyRate = interestEnabled ? monthlyRate / 30.0 : 0.0;

  final statuses = charges.where((c) => c.unitId == unitId).map(ChargeStatus.new).toList()
    ..sort((a, b) {
      final c = a.charge.dueDate.compareTo(b.charge.dueDate);
      return c != 0 ? c : a.charge.issueDate.compareTo(b.charge.issueDate);
    });
  final pays = payments.where((p) => p.unitId == unitId).toList();

  // Kronolojik olay listesi. Aynı gün: önce tahakkuk, sonra ödeme.
  final events = <_Event>[
    for (final s in statuses) _Event(dateOnly(s.charge.issueDate), 0, charge: s),
    for (final p in pays) _Event(dateOnly(p.date), 1, payment: p),
  ]..sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : a.order.compareTo(b.order);
    });

  // Kalem bazında: geç ödenen anaparadan kesinleşen faiz ve ödenen faiz
  final crystallized = {for (final t in PaymentTarget.values) t: 0.0};
  final interestPaid = {for (final t in PaymentTarget.values) t: 0};
  final chunks = <CreditChunk>[];
  final issued = <ChargeStatus>[];

  double interestFor(ChargeStatus s, int portion, DateTime at) {
    if (s.charge.interestFree || dailyRate == 0) return 0;
    final late = daysBetween(s.charge.dueDate, at);
    return late > 0 ? portion * dailyRate * late : 0;
  }

  void settle(ChargeStatus s, int portion, DateTime at) {
    final i = interestFor(s, portion, at);
    crystallized[s.target] = crystallized[s.target]! + i;
    s.interestAccrued += i.round();
    s.paid += portion;
    if (s.remaining <= 0) s.fullyPaidAt = at;
  }

  for (final e in events) {
    if (e.charge != null) {
      final s = e.charge!;
      issued.add(s);
      issued.sort((a, b) => a.charge.dueDate.compareTo(b.charge.dueDate));
      // Aynı kalemin (veya kalemsiz) avansı yeni borca uygulanır, en eski parçadan başlayarak
      for (final c in chunks) {
        if (s.remaining <= 0) break;
        if (c.amount <= 0 || (c.target != null && c.target != s.target)) continue;
        final portion = c.amount < s.remaining ? c.amount : s.remaining;
        settle(s, portion, e.date);
        c.amount -= portion;
      }
      chunks.removeWhere((c) => c.amount <= 0);
      continue;
    }

    final p = e.payment!;
    var amount = p.amount;
    for (final t in _targetsOf(p.target)) {
      // 1) Anapara (en eski vade önce)
      for (final s in issued) {
        if (amount <= 0) break;
        if (s.target != t || s.remaining <= 0) continue;
        final portion = amount < s.remaining ? amount : s.remaining;
        settle(s, portion, e.date);
        amount -= portion;
      }
      // 2) Kesinleşmiş faiz
      if (amount > 0) {
        final owed = crystallized[t]!.round() - interestPaid[t]!;
        if (owed > 0) {
          final portion = amount < owed ? amount : owed;
          interestPaid[t] = interestPaid[t]! + portion;
          amount -= portion;
        }
      }
    }
    // 3) Avans
    if (amount > 0) chunks.add(CreditChunk(e.date, amount, p.target));
  }

  // İşleyen faiz (henüz ödenmemiş, vadesi geçmiş anapara)
  final running = {for (final t in PaymentTarget.values) t: 0.0};
  for (final s in issued) {
    if (s.remaining > 0) {
      final i = interestFor(s, s.remaining, now);
      running[s.target] = running[s.target]! + i;
      s.interestAccrued += i.round();
    }
  }
  final interestByTarget = {
    for (final t in PaymentTarget.values)
      t: ((crystallized[t]! + running[t]!).round() - interestPaid[t]!).clamp(0, 1 << 53),
  };

  final principalDue = statuses.fold<int>(0, (sum, s) => sum + (s.remaining > 0 ? s.remaining : 0));

  return UnitLedger(
    unitId: unitId,
    charges: statuses,
    totalCharged: statuses.fold(0, (s, c) => s + c.charge.amount),
    totalPaid: pays.fold(0, (s, p) => s + p.amount),
    principalDue: principalDue,
    interestDue: interestByTarget.values.fold(0, (s, v) => s + v),
    credit: chunks.fold(0, (s, c) => s + c.amount),
    now: now,
    interestByTarget: interestByTarget,
  );
}

class _Event {
  final DateTime date;
  final int order;
  final ChargeStatus? charge;
  final Payment? payment;
  _Event(this.date, this.order, {this.charge, this.payment});
}

/// Bir dönem için aidat tahakkuklarını üretir (zaten var olanları atlar).
///
/// [payerByUnit]: aidatın sorumlusu (genelde kiracı varsa kiracı, yoksa malik).
/// Verilmeyen daireler için aidat "ortak" yazılır.
List<Charge> buildDuesCharges({
  required String period,
  required List<Unit> units,
  required AppSettings settings,
  required Set<String> existingChargeIds,
  Map<String, ResidentType> payerByUnit = const {},
  Set<String> exemptUnitIds = const {},
}) {
  final issue = periodStart(period);
  final due = issue.add(Duration(days: settings.paymentTermDays));
  return [
    for (final u in units)
      if (u.duesEnabled &&
          !exemptUnitIds.contains(u.id) &&
          u.duesAmount(settings) > 0 &&
          !existingChargeIds.contains(Charge.duesId(u.id, period)))
        Charge(
          id: Charge.duesId(u.id, period),
          unitId: u.id,
          kind: ChargeKind.dues,
          period: period,
          title: '${periodLabel(period)} Aidatı',
          amount: u.duesAmount(settings),
          issueDate: issue,
          dueDate: due,
          party: payerByUnit[u.id],
          createdAt: DateTime.now(),
        ),
  ];
}

/// Aylık aidattan muaf daireler: ayar açıksa onaylı yöneticilerin oturduğu daireler.
Set<String> duesExemptUnits(AppSettings s, List<AppUser> users) => !s.managerDuesExempt
    ? const {}
    : {for (final u in users) if (u.isManager && u.unitId != null) u.unitId!};

/// Aidatın varsayılan sorumlusu: dairede aktif kiracı varsa kiracı, yoksa malik.
Map<String, ResidentType> duesPayers(List<Resident> residents) {
  final out = <String, ResidentType>{};
  for (final r in residents.where((r) => r.active)) {
    if (r.type == ResidentType.tenant) {
      out[r.unitId] = ResidentType.tenant;
    } else {
      out.putIfAbsent(r.unitId, () => ResidentType.owner);
    }
  }
  return out;
}
