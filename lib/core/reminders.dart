/// Otomatik borç hatırlatma planlayıcısı (saf Dart — Flutter'a bağımlı değil).
///
/// Hem sunucu görevi (tool/send_reminders.dart, GitHub Actions) hem de testler kullanır.
/// Borç hesabı uygulamayla birebir aynıdır (computeLedger).
///
/// Kurallar:
/// * Gecikme: son ödeme tarihinin ertesi günü (ör. 30 günlük süre dolunca) ilk bildirim,
///   sonra haftada bir (gecikmenin 1., 8., 15. ... günü).
/// * Yaklaşan: son ödeme tarihine 3 gün kala (henüz gecikmiş borcu yoksa).
/// * Yönetici özeti: o gün yeni geciken daire varsa veya pazartesi ise.
/// * Her bildirimin günlük bir anahtarı vardır; aynı anahtar ikinci kez gönderilmez.
library;

import '../data/models.dart';
import 'dates.dart';
import 'ledger.dart';
import 'money.dart';

enum ReminderKind { overdue, upcoming, managerSummary }

class ReminderRecipient {
  final String uid;
  final List<String> tokens;
  const ReminderRecipient(this.uid, this.tokens);
}

class ReminderPlan {
  final String key; // reminderLog doküman kimliği
  final ReminderKind kind;
  final String? unitId;
  final String title;
  final String body;
  final List<ReminderRecipient> recipients;

  const ReminderPlan({
    required this.key,
    required this.kind,
    required this.unitId,
    required this.title,
    required this.body,
    required this.recipients,
  });

  int get tokenCount => recipients.fold(0, (s, r) => s + r.tokens.length);

  Map<String, dynamic> toJson() => {
        'key': key,
        'kind': kind.name,
        'unitId': unitId,
        'title': title,
        'body': body,
        'recipients': [for (final r in recipients) {'uid': r.uid, 'tokens': r.tokens.length}],
      };
}

/// Kullanıcı + push adresleri (Firestore users dokümanından)
class PushUser {
  final AppUser user;
  final List<String> tokens;
  const PushUser(this.user, this.tokens);
}

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

List<ReminderPlan> planReminders({
  required AppSettings settings,
  required bool enabled,
  required List<Unit> units,
  required List<PushUser> users,
  required List<Charge> charges,
  required List<Payment> payments,
  required DateTime now,
  Set<String> alreadySent = const {},
}) {
  if (!enabled) return const [];
  final today = _day(now);
  final plans = <ReminderPlan>[];
  final approved = users.where((u) => u.user.isApproved).toList();

  /// Taraf borcu → o taraf (rolü bilinmeyen eski hesaplar da dahil); ortak borç → dairedeki herkes
  List<ReminderRecipient> recipientsFor(String unitId, ResidentType? party) => [
        for (final u in approved)
          if (u.user.unitId == unitId && (party == null || u.user.residentType == null || u.user.residentType == party))
            ReminderRecipient(u.user.uid, u.tokens),
      ];

  final overdueUnits = <(Unit, UnitLedger)>[];
  var newlyOverdue = 0;

  for (final unit in units) {
    final unitLedger = computeUnitLedger(
      unitId: unit.id,
      charges: charges,
      payments: payments,
      now: now,
      interestEnabled: settings.interestEnabled,
      monthlyRate: settings.monthlyInterestRate,
    );
    if (!unitLedger.hasDebt) continue;
    if (unitLedger.maxOverdueDays > 0) {
      overdueUnits.add((unit, unitLedger));
      if (unitLedger.maxOverdueDays == 1) newlyOverdue++;
    }

    for (final entry in unitLedger.byParty.entries) {
      final party = entry.key;
      final l = entry.value;
      if (!l.hasDebt) continue;
      final tag = party == null ? '' : '_${party.name}';
      final who = party == null ? '' : ' (${party.label.toLowerCase()} payı)';

      final late = l.maxOverdueDays;
      if (late > 0) {
        if ((late - 1) % 7 == 0) {
          final interest = l.interestDue > 0 ? ' (gecikme faizi ${formatTL(l.interestDue)} dahil)' : '';
          plans.add(ReminderPlan(
            key: 'overdue_${unit.id}${tag}_$today',
            kind: ReminderKind.overdue,
            unitId: unit.id,
            title: late == 1 ? 'Aidat ödeme süresi doldu' : 'Gecikmiş aidat borcu ($late gün)',
            body: 'Daire ${unit.no}$who için ${formatTL(l.totalDue)} borcunuz bulunuyor$interest. '
                'IBAN: ${settings.ibanGrouped}',
            recipients: recipientsFor(unit.id, party),
          ));
        }
        continue;
      }

      final next = l.nextDueDate;
      if (next != null && daysBetween(now, next) == 3) {
        plans.add(ReminderPlan(
          key: 'upcoming_${unit.id}${tag}_$today',
          kind: ReminderKind.upcoming,
          unitId: unit.id,
          title: 'Aidat son ödeme tarihi yaklaşıyor',
          body: 'Daire ${unit.no}$who: ${formatTL(l.totalDue)} — son gün ${fmtDateShort(next)}. '
              'Gecikmede aylık %${(settings.monthlyInterestRate * 100).toStringAsFixed(0)} faiz uygulanır.',
          recipients: recipientsFor(unit.id, party),
        ));
      }
    }
  }

  if (overdueUnits.isNotEmpty && (newlyOverdue > 0 || now.weekday == DateTime.monday)) {
    final total = overdueUnits.fold<int>(0, (s, e) => s + e.$2.totalDue);
    final list = (overdueUnits.map((e) => e.$1.no).toList()..sort()).join(', ');
    plans.add(ReminderPlan(
      key: 'manager_$today',
      kind: ReminderKind.managerSummary,
      unitId: null,
      title: '${overdueUnits.length} dairenin aidatı gecikti',
      body: 'Toplam ${formatTL(total)} gecikmiş alacak. Daireler: $list',
      recipients: [
        for (final u in approved)
          if (u.user.isManager) ReminderRecipient(u.user.uid, u.tokens),
      ],
    ));
  }

  return plans.where((p) => !alreadySent.contains(p.key)).toList();
}
