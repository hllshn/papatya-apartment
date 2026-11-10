/// Daire cari hesabı ve gecikme tazminatı (faiz) hesaplama motoru.
///
/// Kurallar (docs/ARCHITECTURE.md ile aynı):
/// * Faiz hiçbir yerde saklanmaz; her zaman tahakkuk + ödemelerden yeniden hesaplanır.
/// * Ödemeler önce **en eski vadeli** anaparaya (FIFO), sonra birikmiş faize,
///   artan kısım ise **alacak (avans)** olarak sonraki borçlara uygulanır.
/// * Gecikme tazminatı basit faizdir: kalan anapara × aylık oran × gecikme günü / 30.
///   (Kat Mülkiyeti Kanunu md. 20 → aylık %5)
/// * Geç ödenen anaparanın işlemiş faizi ödeme anında "kesinleşir" ve borç olarak kalır.
/// * `interestFree` işaretli tahakkuklara veya ayarlardan kapatıldığında faiz işlemez.
/// * Taraflar (malik / kiracı / ortak) ayrı hesaplanır: bir tarafın ödemesi yalnızca
///   o tarafın borcuna sayılır. Taraf belirtilmemiş eski kayıtlar "ortak" hesaptadır.
library;

import '../data/models.dart';
import 'dates.dart';

/// Avans parçası: hangi tarihte, kimin ödemesinden kalan ne kadar tutar
class CreditChunk {
  final DateTime date;
  int amount;
  final ResidentType? source;
  CreditChunk(this.date, this.amount, this.source);
}

class ChargeStatus {
  final Charge charge;
  int paid = 0;
  int interestAccrued = 0; // kesinleşmiş + işleyen (kuruş)
  DateTime? fullyPaidAt;

  ChargeStatus(this.charge);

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

  /// Taraf bazında hesaplar (null anahtarı = ortak). Sadece birleşik daire hesabında dolu.
  final Map<ResidentType?, UnitLedger> byParty;

  /// Kullanılmamış avansın parçaları (tarih, tutar, kaynak taraf) — taraflar arası aktarım için
  final List<CreditChunk> creditChunks;

  const UnitLedger({
    required this.unitId,
    required this.charges,
    required this.totalCharged,
    required this.totalPaid,
    required this.principalDue,
    required this.interestDue,
    required this.credit,
    required this.now,
    this.byParty = const {},
    this.creditChunks = const [],
  });

  UnitLedger withCredit(int c) => UnitLedger(
        unitId: unitId,
        charges: charges,
        totalCharged: totalCharged,
        totalPaid: totalPaid,
        principalDue: principalDue,
        interestDue: interestDue,
        credit: c,
        now: now,
        byParty: byParty,
        creditChunks: creditChunks,
      );

  int get totalDue => principalDue + interestDue;

  /// Bir tarafın borç durumu (o tarafa ait hiç kayıt yoksa boş hesap)
  UnitLedger party(ResidentType? p) => byParty[p] ?? UnitLedger.empty(unitId, now);

  /// Sakinin göreceği hesap: kendi payı + ortak borçlar. Rolü bilinmiyorsa tüm daire.
  UnitLedger forViewer(ResidentType? viewer) {
    if (viewer == null || byParty.isEmpty) return this;
    return _merge(unitId, now, [party(null), party(viewer)]);
  }

  /// Malik ve kiracının ayrı kaydı var mı (ekranda ayrı kart göstermek için)
  bool get hasPartySplit => byParty.keys.any((k) => k != null);
  bool get hasDebt => totalDue > 0;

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

UnitLedger _merge(String unitId, DateTime now, List<UnitLedger> parts, [Map<ResidentType?, UnitLedger> byParty = const {}]) {
  final charges = [for (final p in parts) ...p.charges]..sort((a, b) {
      final c = a.charge.dueDate.compareTo(b.charge.dueDate);
      return c != 0 ? c : a.charge.issueDate.compareTo(b.charge.issueDate);
    });
  int sum(int Function(UnitLedger) f) => parts.fold(0, (s, p) => s + f(p));
  return UnitLedger(
    unitId: unitId,
    charges: charges,
    totalCharged: sum((p) => p.totalCharged),
    totalPaid: sum((p) => p.totalPaid),
    principalDue: sum((p) => p.principalDue),
    interestDue: sum((p) => p.interestDue),
    credit: sum((p) => p.credit),
    now: now,
    byParty: byParty,
  );
}

/// Dairenin birleşik hesabı: ortak + malik + kiracı hesapları ayrı ayrı hesaplanıp toplanır.
UnitLedger computeUnitLedger({
  required String unitId,
  required List<Charge> charges,
  required List<Payment> payments,
  required DateTime now,
  required bool interestEnabled,
  required double monthlyRate,
}) {
  UnitLedger run(List<Charge> c, List<Payment> p) => computeLedger(
        unitId: unitId,
        charges: c,
        payments: p,
        now: now,
        interestEnabled: interestEnabled,
        monthlyRate: monthlyRate,
      );

  // 1) Malik ve kiracı önce kendi borçlarını kapatır
  final byParty = <ResidentType?, UnitLedger>{};
  for (final p in const [ResidentType.owner, ResidentType.tenant]) {
    final c = charges.where((x) => x.unitId == unitId && x.party == p).toList();
    final pay = payments.where((x) => x.unitId == unitId && x.party == p).toList();
    if (c.isEmpty && pay.isEmpty) continue;
    byParty[p] = run(c, pay);
  }

  // 2) Kalan avansları ortak (daire geneli) borçlara aktarılır — ör. taraf belirtilmeden
  //    oluşmuş aidatı kiracı ödediyse borç kapanır
  final sharedCharges = charges.where((x) => x.unitId == unitId && x.party == null).toList();
  final sharedPayments = payments.where((x) => x.unitId == unitId && x.party == null).toList();
  if (sharedCharges.isNotEmpty || sharedPayments.isNotEmpty) {
    var i = 0;
    final transfers = <Payment>[
      for (final l in byParty.values)
        for (final c in l.creditChunks)
          if (c.amount > 0)
            Payment(id: 'transfer_${i++}', unitId: unitId, amount: c.amount, date: c.date, party: c.source),
    ];
    final shared = run(sharedCharges, [...sharedPayments, ...transfers]);
    byParty[null] = shared.withCredit(
      shared.creditChunks.where((c) => c.source == null).fold(0, (s, c) => s + c.amount),
    );
    // 3) Ortak borçlarda kullanılmayan aktarım, sahibinin avansı olarak geri döner
    if (transfers.isNotEmpty) {
      for (final p in const [ResidentType.owner, ResidentType.tenant]) {
        final l = byParty[p];
        if (l == null) continue;
        byParty[p] = l.withCredit(shared.creditChunks.where((c) => c.source == p).fold(0, (s, c) => s + c.amount));
      }
    }
  }

  return _merge(unitId, now, byParty.values.toList(), byParty);
}

/// Tek bir hesabın (tek taraf) cari hesabını hesaplar.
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

  double crystallized = 0; // geç ödenen anaparadan kesinleşen faiz
  int interestPaid = 0;
  final chunks = <CreditChunk>[];
  int creditTotal() => chunks.fold(0, (s, c) => s + c.amount);
  final issued = <ChargeStatus>[];

  double interestFor(ChargeStatus s, int portion, DateTime at) {
    if (s.charge.interestFree || dailyRate == 0) return 0;
    final late = daysBetween(s.charge.dueDate, at);
    return late > 0 ? portion * dailyRate * late : 0;
  }

  void settle(ChargeStatus s, int portion, DateTime at) {
    final i = interestFor(s, portion, at);
    crystallized += i;
    s.interestAccrued += i.round();
    s.paid += portion;
    if (s.remaining <= 0) s.fullyPaidAt = at;
  }

  for (final e in events) {
    if (e.charge != null) {
      final s = e.charge!;
      issued.add(s);
      issued.sort((a, b) => a.charge.dueDate.compareTo(b.charge.dueDate));
      // Avans (en eski parçadan başlayarak) yeni borca uygulanır
      for (final c in chunks) {
        if (s.remaining <= 0) break;
        if (c.amount <= 0) continue;
        final portion = c.amount < s.remaining ? c.amount : s.remaining;
        settle(s, portion, e.date);
        c.amount -= portion;
      }
      chunks.removeWhere((c) => c.amount <= 0);
      continue;
    }

    var amount = e.payment!.amount;
    // 1) Anapara (en eski vade önce)
    for (final s in issued) {
      if (amount <= 0) break;
      if (s.remaining <= 0) continue;
      final portion = amount < s.remaining ? amount : s.remaining;
      settle(s, portion, e.date);
      amount -= portion;
    }
    // 2) Kesinleşmiş faiz
    if (amount > 0) {
      final owed = crystallized.round() - interestPaid;
      if (owed > 0) {
        final portion = amount < owed ? amount : owed;
        interestPaid += portion;
        amount -= portion;
      }
    }
    // 3) Avans
    if (amount > 0) chunks.add(CreditChunk(e.date, amount, e.payment!.party));
  }

  // İşleyen faiz (henüz ödenmemiş, vadesi geçmiş anapara)
  double running = 0;
  for (final s in issued) {
    if (s.remaining > 0) {
      final i = interestFor(s, s.remaining, now);
      running += i;
      s.interestAccrued += i.round();
    }
  }

  final principalDue = statuses.fold<int>(0, (sum, s) => sum + (s.remaining > 0 ? s.remaining : 0));
  final interestDue = (crystallized + running).round() - interestPaid;

  return UnitLedger(
    unitId: unitId,
    charges: statuses,
    totalCharged: statuses.fold(0, (s, c) => s + c.charge.amount),
    totalPaid: pays.fold(0, (s, p) => s + p.amount),
    principalDue: principalDue,
    interestDue: interestDue > 0 ? interestDue : 0,
    credit: creditTotal(),
    now: now,
    creditChunks: chunks,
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
